import Foundation
import SwiftUI
import GameController
import DivanModeCore
import Combine
import os.log
import ServiceManagement
import AppKit

private let logger = Logger(subsystem: "com.divanmode.app", category: "AppViewModel")

/// Main view model that drives the entire app state.
@MainActor
final class AppViewModel: ObservableObject {
    @Published var isEnabled: Bool = true
    @Published var controllers: [ControllerInfo] = []
    @Published var activeProfileName: String? = nil
    @Published var profiles: [ProfileInfo] = []
    @Published var focusedApp: String = "None"
    @Published var accessibilityGranted: Bool = false
    @Published var accessibilityBannerDismissed: Bool = false
    @Published var inputEvents: [InputEvent] = []
    @Published var showInputMonitor: Bool = false
    @Published var loadError: String?
    @Published var pauseReason: String?
    /// Live controller state lives in its own object: publishing it here re-rendered every
    /// view observing the view model on each frame and starved the main thread the mouse uses.
    let live = LiveInput()
    /// Profile and pause settings edited in the Settings window; saved with a short debounce.
    @Published var editableProfile: Profile?
    @Published var pauseConfig = PauseConfig()
    @Published var launchAtLogin = false

    private var service: JoyMapService? {
        didSet {
            // Each new service gets the panel; the old one closed its keyboard when it stopped.
            service?.onKeyboardChange = { [weak self] keyboard in
                self?.keyboardPanel.update(keyboard)
            }
            if service == nil { keyboardPanel.update(nil) }
        }
    }
    private let keyboardPanel = KeyboardPanelController()
    private var controllerManager: ControllerManager?
    private var permissionTimer: Timer?
    private var displayTimer: Timer?
    private var inputBuffer: [String: Float] = [:]
    private var inputDirty = false
    private var pendingLastPressed: String?
    private var applyWorkItem: DispatchWorkItem?
    private static let ownsLidModeKey = "divanModeTurnedOnLidMode"

    struct ControllerInfo: Identifiable {
        let id: UUID
        let name: String
        let type: String
        let elementCount: Int
    }

    struct ProfileInfo: Identifiable {
        let id: UUID
        let name: String
        let appBundleIDs: [String]
        let bindingCount: Int
    }

    struct InputEvent: Identifiable {
        let id = UUID()
        let timestamp: Date
        let elementName: String
        let value: Float
    }

    init() {
        accessibilityGranted = PermissionChecker.isAccessibilityGranted()
        if !accessibilityGranted {
            // One system prompt per launch; it links straight to the Accessibility pane.
            _ = PermissionChecker.checkAccessibility(prompt: true)
        }
        ensureLaunchAtLogin()
        startLidModeMonitoring()
        installDefaultProfilesIfNeeded()
        loadProfiles()
        startControllerMonitoring()
        startAccessibilityPolling()
        if isEnabled {
            startService()
        }
    }

    /// Sample state for previews and offline rendering; starts no services and asks for nothing.
    init(preview profile: Profile?) {
        isEnabled = true
        accessibilityGranted = true
        launchAtLogin = true
        activeProfileName = profile?.name
        editableProfile = profile
        controllers = [ControllerInfo(id: UUID(), name: "DUALSHOCK 4 Wireless Controller", type: "dualShock", elementCount: 49)]
    }

    func toggle() {
        isEnabled.toggle()
        if isEnabled {
            startService()
        } else {
            stopService()
        }
    }

    func startService() {
        do {
            let svc = try JoyMapService()
            try svc.start()
            service = svc
            activeProfileName = svc.status.activeProfileName
            isEnabled = true
        } catch {
            isEnabled = false
            logger.error("Failed to start service: \(error.localizedDescription)")
        }
    }

    func stopService() {
        service?.stop()
        service = nil
        activeProfileName = nil
    }

    func requestAccessibility() {
        _ = PermissionChecker.checkAccessibility(prompt: true)
        // Immediately recheck in case it was already granted
        recheckAccessibility()
    }

    func recheckAccessibility() {
        accessibilityGranted = PermissionChecker.isAccessibilityGranted()
    }

    private func startAccessibilityPolling() {
        // Always poll — each rebuild can change the codesign identity
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let granted = PermissionChecker.isAccessibilityGranted()
                if granted != self.accessibilityGranted {
                    self.accessibilityGranted = granted
                    // Re-show banner if permission was revoked
                    if !granted { self.accessibilityBannerDismissed = false }
                    // Start mapping right away once the user grants access
                    if granted, self.isEnabled {
                        self.stopService()
                        self.startService()
                    }
                }
                // Assign only on change: every @Published write re-renders all observers
                let status = self.service?.status
                let profile = status?.activeProfileName
                let app = status?.focusedApp?.displayName ?? "None"
                let pause = status?.pauseReason
                if profile != self.activeProfileName { self.activeProfileName = profile }
                if app != self.focusedApp { self.focusedApp = app }
                if pause != self.pauseReason { self.pauseReason = pause }
            }
        }
    }

    func selectProfile(_ name: String) {
        let oldProfileName = activeProfileName
        let wasEnabled = isEnabled
        // Restart service with the new profile
        stopService()
        do {
            let svc = try JoyMapService()
            try svc.start(profileOverride: name, autoSwitch: false)
            service = svc
            activeProfileName = name
            isEnabled = true
        } catch {
            logger.error("Failed to switch profile: \(error.localizedDescription)")
            activeProfileName = oldProfileName
            isEnabled = wasEnabled
        }
    }

    func reloadProfiles() {
        loadProfiles()
    }

    // MARK: - System integration

    private static let userDisabledLoginKey = "userDisabledLaunchAtLogin"

    /// Add DivanMode to Login Items on launch unless the user turned that off in Settings.
    /// Only the copy in /Applications registers, so test builds elsewhere don't.
    private func ensureLaunchAtLogin() {
        let service = SMAppService.mainApp
        let userDisabled = UserDefaults.standard.bool(forKey: Self.userDisabledLoginKey)
        if !userDisabled, service.status != .enabled, Bundle.main.bundlePath.hasPrefix("/Applications/") {
            do { try service.register() }
            catch { logger.error("Login item registration failed: \(error.localizedDescription)") }
        }
        launchAtLogin = service.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            logger.error("Login item change failed: \(error.localizedDescription)")
        }
        UserDefaults.standard.set(!enabled, forKey: Self.userDisabledLoginKey)
        launchAtLogin = service.status == .enabled
    }

    // MARK: - Lid mode (removed)

    /// The "don't sleep with the lid closed" switch was removed: on this Mac (an OpenCore
    /// Legacy Patcher install) keeping the system awake with the lid closed hung WindowServer
    /// and the watchdog panicked the kernel. If an earlier build left `pmset disablesleep` on,
    /// put normal sleep back at launch and at quit.
    func restoreSleepIfOwned() {
        guard UserDefaults.standard.bool(forKey: Self.ownsLidModeKey), LidMode.isOn() else { return }
        LidMode.set(false)
        UserDefaults.standard.set(false, forKey: Self.ownsLidModeKey)
    }

    private func startLidModeMonitoring() {
        restoreSleepIfOwned()
        AppDelegate.willTerminate = { [weak self] in
            MainActor.assumeIsolated { self?.restoreSleepIfOwned() }
        }
    }

    func openAccessibilitySettings() {
        _ = PermissionChecker.checkAccessibility(prompt: true)
        recheckAccessibility()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openConfigFolder() {
        NSWorkspace.shared.open(ConfigManager.defaultConfigDirectory.appendingPathComponent("profiles"))
    }

    /// Write a file describing the connected gamepad and show it in Finder, ready to be
    /// corrected and sent as a pull request (docs/ADDING-A-GAMEPAD.md).
    func createControllerFile() {
        guard let handle = controllerManager?.connectedControllers.first else { return }
        let directory = ControllerCatalog.userDirectory(configDirectory: ConfigManager.defaultConfigDirectory)
        let template = ControllerDefinition.template(
            vendorName: handle.vendorName, category: handle.productCategory,
            elements: handle.availableElements, family: handle.controllerType
        )
        let file = directory.appendingPathComponent("\(template.id).json")
        do {
            // Never overwrite a file somebody has already edited
            if !FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                try encoder.encode(template).write(to: file, options: .atomic)
            }
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } catch {
            logger.error("Failed to write the gamepad file: \(error.localizedDescription)")
        }
    }

    // MARK: - Settings

    func loadSettings() {
        let configDir = ConfigManager.defaultConfigDirectory
        let config = (try? ConfigManager(configDirectory: configDir).load()) ?? GlobalConfig()
        pauseConfig = config.pause ?? PauseConfig()

        let all = (try? ProfileStore(configDirectory: configDir).loadAll()) ?? []
        let wanted = activeProfileName ?? config.profiles.defaultProfile
        editableProfile = all.first { $0.name == wanted }
            ?? all.first { $0.appBundleIDs.contains("*") }
            ?? all.first
    }

    func stickConfig(_ stick: String) -> StickConfig {
        editableProfile?.sticks[stick] ?? StickConfig(mode: .disabled)
    }

    func setStickConfig(_ stick: String, _ config: StickConfig) {
        editableProfile?.sticks[stick] = config
        scheduleApply()
    }

    func touchpadConfig() -> TouchpadConfig {
        editableProfile?.touchpad ?? TouchpadConfig()
    }

    func setTouchpadConfig(_ config: TouchpadConfig) {
        editableProfile?.touchpad = config
        scheduleApply()
    }

    func setPauseConfig(_ config: PauseConfig) {
        pauseConfig = config
        scheduleApply()
    }

    // MARK: - Button assignments

    /// Triggers live in `profile.triggers`, every other button in `profile.bindings`.
    static let triggerElements: Set<String> = ["Left Trigger", "Right Trigger"]

    /// What a controller button does in the edited profile (base layer only).
    func action(for element: String) -> ActionConfig? {
        guard let profile = editableProfile else { return nil }
        if Self.triggerElements.contains(element) {
            guard let trigger = profile.triggers[element], trigger.mode == .digital else { return nil }
            return trigger.action
        }
        let action = profile.bindings.first { $0.layer == nil && $0.input == .single(element) }?.action
        return action == ActionConfig.none ? nil : action
    }

    /// What holding the button does (base layer only). Triggers have no long press.
    func longPressAction(for element: String) -> ActionConfig? {
        editableProfile?.bindings.first { $0.layer == nil && $0.input == .single(element) }?.longPressAction
    }

    /// nil removes the long press; the button then fires on press again, as before.
    func setLongPressAction(_ action: ActionConfig?, for element: String) {
        guard var profile = editableProfile, !Self.triggerElements.contains(element) else { return }
        let index = profile.bindings.firstIndex { $0.layer == nil && $0.input == .single(element) }
        switch (action, index) {
        case let (action?, index?):
            profile.bindings[index].longPressAction = action
        case let (action?, nil):
            profile.bindings.append(BindingConfig(input: .single(element), action: .none, longPressAction: action))
        case let (nil, index?):
            if profile.bindings[index].action == .none {
                profile.bindings.remove(at: index)
            } else {
                profile.bindings[index].longPressAction = nil
            }
        case (nil, nil):
            break
        }
        editableProfile = profile
        scheduleApply()
    }

    /// Assign an action to a button; nil removes the assignment.
    func setAction(_ action: ActionConfig?, for element: String) {
        guard var profile = editableProfile else { return }
        if Self.triggerElements.contains(element) {
            if let action {
                var trigger = profile.triggers[element] ?? TriggerConfig(mode: .digital, threshold: 0.5)
                trigger.mode = .digital
                trigger.action = action
                profile.triggers[element] = trigger
            } else {
                profile.triggers[element] = TriggerConfig(mode: .disabled)
            }
        } else {
            let index = profile.bindings.firstIndex { $0.layer == nil && $0.input == .single(element) }
            switch (action, index) {
            case let (action?, index?): profile.bindings[index].action = action
            case let (action?, nil): profile.bindings.append(BindingConfig(input: .single(element), action: action))
            case let (nil, index?):
                // Keep the binding while it still has a long press
                if profile.bindings[index].longPressAction != nil {
                    profile.bindings[index].action = .none
                } else {
                    profile.bindings.remove(at: index)
                }
            case (nil, nil): break
            }
        }
        editableProfile = profile
        scheduleApply()
    }

    /// Slider drags fire many changes; write files and restart the service once they settle.
    private func scheduleApply() {
        applyWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.applySettings() }
        }
        applyWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }

    private func applySettings() {
        let configDir = ConfigManager.defaultConfigDirectory
        let configManager = ConfigManager(configDirectory: configDir)
        do {
            var config = (try? configManager.load()) ?? GlobalConfig()
            config.pause = pauseConfig
            if var profile = editableProfile {
                profile.metadata?.modifiedAt = Date()
                try ProfileStore(configDirectory: configDir).save(profile)
                config.profiles.defaultProfile = profile.name
            }
            try configManager.save(config)
        } catch {
            logger.error("Failed to save settings: \(error.localizedDescription)")
            loadError = error.localizedDescription
            return
        }
        loadProfiles()
        if isEnabled {
            stopService()
            startService()
        }
    }

    // MARK: - Private

    private func installDefaultProfilesIfNeeded() {
        let configDir = ConfigManager.defaultConfigDirectory
        let profilesDir = configDir.appendingPathComponent("profiles")
        let fm = FileManager.default

        // Only install if the profiles directory doesn't exist or is empty
        if fm.fileExists(atPath: profilesDir.path) {
            let contents = (try? fm.contentsOfDirectory(atPath: profilesDir.path)) ?? []
            if !contents.filter({ $0.hasSuffix(".json") }).isEmpty { return }
        }

        // The TV profile that ships with the app; the one built in code below only stands in
        // when the app runs without its bundle (swift run).
        let store = ProfileStore(configDirectory: configDir)
        if let bundled = Bundle.main.url(forResource: "tv", withExtension: "json") {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            do {
                try store.save(decoder.decode(Profile.self, from: Data(contentsOf: bundled)))
                logger.info("Installed the TV profile")
                return
            } catch {
                logger.error("Bundled TV profile: \(error.localizedDescription)")
            }
        }

        let defaultProfile = Profile(
            name: "default",
            metadata: ProfileMetadata(author: "DivanMode", description: "Default profile with common desktop navigation mappings"),
            appBundleIDs: ["*"],
            bindings: [
                BindingConfig(input: .single("Button A"), action: .keyPress(.init(keyCode: 36, key: "Return"))),
                BindingConfig(input: .single("Button B"), action: .keyPress(.init(keyCode: 53, key: "Escape"))),
                BindingConfig(input: .single("Button X"), action: .keyPress(.init(keyCode: 49, key: "Space"))),
                BindingConfig(input: .single("Button Y"), action: .keyPress(.init(keyCode: 48, key: "Tab"))),
                BindingConfig(input: .single("Left Shoulder"), action: .keyPress(.init(keyCode: 48, modifiers: [.shift], key: "Tab"))),
                BindingConfig(input: .single("Right Shoulder"), action: .keyPress(.init(keyCode: 48, key: "Tab"))),
                BindingConfig(input: .single("Direction Pad Up"), action: .keyPress(.init(keyCode: 126, key: "Up Arrow"))),
                BindingConfig(input: .single("Direction Pad Down"), action: .keyPress(.init(keyCode: 125, key: "Down Arrow"))),
                BindingConfig(input: .single("Direction Pad Left"), action: .keyPress(.init(keyCode: 123, key: "Left Arrow"))),
                BindingConfig(input: .single("Direction Pad Right"), action: .keyPress(.init(keyCode: 124, key: "Right Arrow"))),
            ],
            sticks: [
                "Left Thumbstick": StickConfig(mode: .scroll, scrollSpeed: 5.0),
                "Right Thumbstick": StickConfig(mode: .mouse, deadzone: 0.10, responseCurve: ResponseCurveConfig(type: .quadratic), sensitivity: 1.5),
            ],
            triggers: [
                // Ctrl-Left/Right: the system "Move left/right a space" shortcuts
                "Left Trigger": TriggerConfig(mode: .digital, threshold: 0.5, action: .keyPress(.init(keyCode: 123, modifiers: [.control], key: "Left Arrow"))),
                "Right Trigger": TriggerConfig(mode: .digital, threshold: 0.5, action: .keyPress(.init(keyCode: 124, modifiers: [.control], key: "Right Arrow"))),
            ]
        )
        try? store.save(defaultProfile)
        logger.info("Installed default profile")
    }

    private func loadProfiles() {
        let store = ProfileStore(configDirectory: ConfigManager.defaultConfigDirectory)
        let loaded: [Profile]
        do {
            loaded = try store.loadAll()
        } catch {
            logger.error("Failed to load profiles: \(error)")
            self.loadError = error.localizedDescription
            loaded = []
        }
        profiles = loaded.map { profile in
            ProfileInfo(
                id: profile.id,
                name: profile.name,
                appBundleIDs: profile.appBundleIDs,
                bindingCount: profile.bindings.count
            )
        }
    }

    private func startControllerMonitoring() {
        let manager = ControllerManager(
            enableBackgroundMonitoring: false,
            definitions: ControllerCatalog.load(configDirectory: ConfigManager.defaultConfigDirectory)
        )
        self.controllerManager = manager

        manager.onControllerConnected = { [weak self] handle in
            Task { @MainActor in
                self?.controllers.append(ControllerInfo(
                    id: handle.id,
                    name: handle.displayName,
                    type: handle.controllerType.rawValue,
                    elementCount: handle.availableElements.count
                ))
                ControllerLabels.shared.byElement = handle.definition?.labels ?? [:]
            }
        }

        manager.onControllerDisconnected = { [weak self] handle in
            Task { @MainActor in
                guard let self else { return }
                if let index = self.controllers.firstIndex(where: { $0.id == handle.id }) {
                    self.controllers.remove(at: index)
                }
                ControllerLabels.shared.byElement =
                    self.controllerManager?.connectedControllers.first?.definition?.labels ?? [:]
            }
        }

        manager.onInputChanged = { [weak self] _, elementName, value in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Buffer input; the display timer publishes it only when something changed
                if self.inputBuffer[elementName] != value {
                    self.inputBuffer[elementName] = value
                    self.inputDirty = true
                }
                // Touchpad finger positions also arrive as direction "buttons"; they are not presses
                if value > 0.5, !elementName.hasSuffix("Axis"), elementName == "Touchpad Button" || !elementName.hasPrefix("Touchpad ") {
                    self.pendingLastPressed = elementName
                }

                // Feed input monitor
                guard abs(value) > 0.01, self.showInputMonitor else { return }
                let event = InputEvent(timestamp: Date(), elementName: elementName, value: value)
                self.inputEvents.append(event)
                if self.inputEvents.count > 50 {
                    self.inputEvents.removeFirst(self.inputEvents.count - 50)
                }
            }
        }

        // 30Hz is plenty for the drawing and keeps the main thread free for the mouse tick
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.inputDirty {
                    self.inputDirty = false
                    self.live.states = self.inputBuffer
                }
                if let pressed = self.pendingLastPressed, pressed != self.live.lastPressed {
                    self.live.lastPressed = pressed
                }
            }
        }

        manager.startMonitoring()
    }

    deinit {
        displayTimer?.invalidate()
        permissionTimer?.invalidate()
    }
}

/// Live controller input for the settings window, published at most 30 times a second
/// and only when a value changed.
@MainActor
final class LiveInput: ObservableObject {
    @Published var states: [String: Float] = [:]
    @Published var lastPressed: String?
}
