import Foundation
import SwiftUI
import GameController
import DivanModeCore
import Combine
import os.log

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

    private var service: JoyMapService?
    private var controllerManager: ControllerManager?
    private var permissionTimer: Timer?
    private var displayTimer: Timer?
    private var inputBuffer: [String: Float] = [:]
    private var inputDirty = false
    private var pendingLastPressed: String?
    private var applyWorkItem: DispatchWorkItem?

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
        installDefaultProfilesIfNeeded()
        loadProfiles()
        startControllerMonitoring()
        startAccessibilityPolling()
        if isEnabled {
            startService()
        }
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

    func setPauseConfig(_ config: PauseConfig) {
        pauseConfig = config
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

        // Create a default profile
        let store = ProfileStore(configDirectory: configDir)
        let defaultProfile = Profile(
            name: "default",
            metadata: ProfileMetadata(author: "DivanMode", description: "Default profile with common desktop navigation mappings"),
            appBundleIDs: ["*"],
            bindings: [
                BindingConfig(input: .single("Button A"), action: .keyPress(.init(keyCode: 36, key: "Return"))),
                BindingConfig(input: .single("Button B"), action: .keyPress(.init(keyCode: 53, key: "Escape"))),
                BindingConfig(input: .single("Button X"), action: .keyPress(.init(keyCode: 49, key: "Space"))),
                BindingConfig(input: .single("Button Y"), action: .keyPress(.init(keyCode: 48, key: "Tab"))),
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
                "Left Trigger": TriggerConfig(mode: .digital, action: .mouseClick(.init(button: .right))),
                "Right Trigger": TriggerConfig(mode: .digital, action: .mouseClick(.init(button: .left))),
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
        let manager = ControllerManager(enableBackgroundMonitoring: false)
        self.controllerManager = manager

        manager.onControllerConnected = { [weak self] handle in
            Task { @MainActor in
                self?.controllers.append(ControllerInfo(
                    id: handle.id,
                    name: handle.vendorName,
                    type: handle.controllerType.rawValue,
                    elementCount: handle.availableElements.count
                ))
            }
        }

        manager.onControllerDisconnected = { [weak self] handle in
            Task { @MainActor in
                guard let self else { return }
                if let index = self.controllers.firstIndex(where: { $0.id == handle.id }) {
                    self.controllers.remove(at: index)
                }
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
                if value > 0.5, !elementName.hasSuffix("Axis") {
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
