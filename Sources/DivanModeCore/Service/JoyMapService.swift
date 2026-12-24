import Foundation
import Logging

/// Top-level orchestrator that wires all components together and manages lifecycle.
public final class JoyMapService {
    public private(set) var status: ServiceStatus

    private let configManager: ConfigManager
    private let profileStore: ProfileStore
    private let controllerManager: ControllerManaging
    private let focusedAppMonitor: FocusedAppMonitoring
    private let profileResolver: ProfileResolver
    private let mappingEngine: MappingEngine
    private let analogHandler: AnalogHandler
    private let keyboardRouter: KeyboardInputRouter
    private let pauseMonitor: PauseMonitoring
    private let platform: PlatformBackend
    private var napActivity: Any?
    private let logger = Logger(label: "com.divanmode.service")

    private var config: GlobalConfig
    private var autoSwitchEnabled = true

    public init(configDirectory: URL? = nil, platform: PlatformBackend = Platform.current) throws {
        self.platform = platform
        let configDir = configDirectory ?? ConfigManager.defaultConfigDirectory
        self.configManager = ConfigManager(configDirectory: configDir)
        self.profileStore = ProfileStore(configDirectory: configDir)
        self.controllerManager = platform.makeControllerManager(definitions: ControllerCatalog.load(configDirectory: configDir))
        self.focusedAppMonitor = platform.makeFocusedAppMonitor()
        self.pauseMonitor = platform.makePauseMonitor()
        self.profileResolver = ProfileResolver()

        let keySimulator = platform.makeKeyboard()
        let mouseSimulator = platform.makeMouse()
        let actionDispatcher = ActionDispatcher(
            keySimulator: keySimulator,
            mouseSimulator: mouseSimulator,
            performSystemAction: platform.perform
        )
        self.analogHandler = AnalogHandler(
            mouseSimulator: mouseSimulator,
            keySimulator: keySimulator,
            actionDispatcher: actionDispatcher
        )
        self.mappingEngine = MappingEngine(actionDispatcher: actionDispatcher)
        self.mappingEngine.analogHandler = analogHandler

        self.config = try configManager.load()
        self.status = ServiceStatus()
        self.keyboardRouter = KeyboardInputRouter(
            keyboard: OnScreenKeyboardController(
                output: keySimulator,
                language: config.keyboard?.lastLayout ?? .russian
            ),
            mappingEngine: mappingEngine,
            analogHandler: analogHandler
        )
        actionDispatcher.onKeyboardToggle = { [weak self] in
            self?.keyboardRouter.requestToggle()
        }
        keyboardRouter.keyboard.onLanguageChanged = { [weak self] language in
            self?.rememberKeyboardLanguage(language)
        }
        self.mappingEngine.onProfileSwitchRequested = { [weak self] name in
            self?.switchToProfile(named: name, source: "binding")
        }
    }

    public func start(profileOverride: String? = nil, autoSwitch: Bool = true) throws {
        self.autoSwitchEnabled = autoSwitch

        // Check accessibility
        let hasAccess = platform.canSendInput()
        status.accessibilityGranted = hasAccess
        if !hasAccess {
            logger.warning("Accessibility permission not granted. Key simulation will not work until granted.")
            logger.info("Go to System Settings > Privacy & Security > Accessibility")
        }

        // Load profiles
        let profiles: [Profile]
        do {
            profiles = try profileStore.loadAll()
        } catch {
            logger.error("Failed to load profiles: \(error)")
            profiles = []
        }
        profileResolver.updateProfiles(profiles)
        logger.info("Loaded \(profiles.count) profile(s)")

        // Activate initial profile
        let initialProfileName = profileOverride ?? config.profiles.defaultProfile
        if let profile = profiles.first(where: { $0.name == initialProfileName }) {
            activateProfile(profile)
        } else if let fallback = profiles.first(where: { $0.appBundleIDs.contains("*") }) {
            activateProfile(fallback)
        } else {
            logger.warning("No profile found matching '\(initialProfileName)' and no fallback profile")
        }

        // Wire controller events to mapping engine
        controllerManager.onControllerConnected = { [weak self] handle in
            self?.onControllerConnected(handle)
        }
        controllerManager.onControllerDisconnected = { [weak self] handle in
            self?.onControllerDisconnected(handle)
        }
        controllerManager.onInputChanged = { [weak self] handle, elementName, value in
            guard let self else { return }
            if elementName == "Button Home" {
                self.pauseMonitor.setHomeButtonHeld(value > 0.5)
            }
            guard self.status.pauseReason == nil else { return }
            self.keyboardRouter.handleInput(elementName: elementName, value: value, from: handle)
        }

        // Stand aside while macOS navigates with the controller itself
        pauseMonitor.onChange = { [weak self] reason in
            self?.onPauseChanged(reason)
        }
        pauseMonitor.update(config: config.pause ?? PauseConfig())
        pauseMonitor.start()

        // Wire app focus changes for auto-switching
        if autoSwitch {
            focusedAppMonitor.onAppChanged = { [weak self] app in
                self?.onAppChanged(app)
            }
            focusedAppMonitor.startMonitoring()
        }

        // Start controller monitoring
        controllerManager.startMonitoring()

        // A menu bar app with no window on screen is a prime App Nap candidate: macOS then
        // stretches its timers and the stick tick that moves the cursor stalls for a while.
        if napActivity == nil {
            napActivity = platform.beginLowLatencyActivity()
        }

        status.isRunning = true
        status.focusedApp = focusedAppMonitor.currentApp
        logger.info("DivanMode service started")
    }

    public func stop() {
        keyboardRouter.closeKeyboard(forgetHeld: true)
        pauseMonitor.stop()
        analogHandler.stop()
        mappingEngine.releaseAllHeldKeys()
        controllerManager.stopMonitoring()
        focusedAppMonitor.stopMonitoring()
        if let napActivity { platform.endLowLatencyActivity(napActivity) }
        napActivity = nil
        status.isRunning = false
        logger.info("DivanMode service stopped")
    }

    // MARK: - On-screen keyboard

    /// What the keyboard panel should show; nil when it is closed. Main thread.
    public var onKeyboardChange: ((OnScreenKeyboard?) -> Void)? {
        get { keyboardRouter.keyboard.onChange }
        set { keyboardRouter.keyboard.onChange = newValue }
    }

    public var isKeyboardOpen: Bool { keyboardRouter.isKeyboardOpen }

    private func rememberKeyboardLanguage(_ language: KeyboardLanguage) {
        config.keyboard = KeyboardConfig(lastLayout: language)
        do {
            try configManager.save(config)
        } catch {
            logger.error("Failed to remember keyboard language: \(error)")
        }
    }

    // MARK: - Profile Activation

    private func activateProfile(_ profile: Profile) {
        mappingEngine.setProfile(profile)
        analogHandler.configure(profile: profile, globalConfig: config)
        status.activeProfileName = profile.name
    }

    private func switchToProfile(named name: String, source: String) {
        let profiles: [Profile]
        do {
            profiles = try profileStore.loadAll()
        } catch {
            logger.error("Failed to reload profiles for \(source) switch: \(error)")
            return
        }

        guard let profile = profiles.first(where: { $0.name == name }) else {
            logger.warning("Requested \(source) profile '\(name)' does not exist")
            return
        }

        profileResolver.updateProfiles(profiles)
        autoSwitchEnabled = false
        activateProfile(profile)
        logger.info("Switched to profile: \(profile.name) via \(source)")
    }

    // MARK: - Callbacks

    private func onControllerConnected(_ handle: ControllerHandle) {
        status.connectedControllers.append(
            ServiceStatus.ControllerSummary(
                id: handle.id,
                name: handle.vendorName,
                type: handle.controllerType,
                elementCount: handle.availableElements.count
            )
        )
        logger.info("Controller connected: \(handle.vendorName)")

        // Re-resolve profile with new controller, or ensure current profile is configured
        if let app = focusedAppMonitor.currentApp,
           let profile = profileResolver.resolve(forApp: app, controller: handle) {
            activateProfile(profile)
        } else if let activeName = status.activeProfileName,
                  let profile = try? profileStore.load(name: activeName) {
            activateProfile(profile)
        }
    }

    private func onControllerDisconnected(_ handle: ControllerHandle) {
        if let index = status.connectedControllers.firstIndex(where: { $0.id == handle.id }) {
            status.connectedControllers.remove(at: index)
        }
        keyboardRouter.closeKeyboard(forgetHeld: true)
        analogHandler.releaseAllHeldInputs()
        mappingEngine.releaseAllHeldKeys()
        logger.info("Controller disconnected: \(handle.vendorName)")
    }

    private func onPauseChanged(_ reason: PauseReason?) {
        status.pauseReason = reason?.description
        if reason != nil {
            keyboardRouter.closeKeyboard(forgetHeld: true)
            analogHandler.releaseAllHeldInputs()
            mappingEngine.releaseAllHeldKeys()
        }
    }

    private func onAppChanged(_ app: AppIdentifier) {
        status.focusedApp = app
        guard autoSwitchEnabled else { return }

        guard let controller = controllerManager.connectedControllers.first else { return }

        if let profile = profileResolver.resolve(forApp: app, controller: controller) {
            if profile.name != status.activeProfileName {
                activateProfile(profile)
                logger.info("Auto-switched to profile: \(profile.name) for \(app)")
            }
        }
    }
}
