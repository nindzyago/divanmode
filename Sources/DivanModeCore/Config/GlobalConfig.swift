import Foundation

/// Top-level application configuration.
public struct GlobalConfig: Codable, Equatable {
    public var version: Int
    public var general: GeneralConfig
    public var input: InputConfig
    public var mouse: MouseConfig
    public var profiles: ProfilesConfig
    public var pause: PauseConfig?
    /// On-screen keyboard; absent in older config files.
    public var keyboard: KeyboardConfig?

    public init() {
        self.version = 1
        self.general = GeneralConfig()
        self.input = InputConfig()
        self.mouse = MouseConfig()
        self.profiles = ProfilesConfig()
        self.pause = PauseConfig()
    }
}

/// Remembered between launches by the on-screen keyboard.
public struct KeyboardConfig: Codable, Equatable {
    public var lastLayout: KeyboardLanguage?

    public init(lastLayout: KeyboardLanguage? = nil) {
        self.lastLayout = lastLayout
    }
}

/// When DivanMode stands aside so macOS can handle the controller itself.
public struct PauseConfig: Codable, Equatable {
    /// Apps where mapping is paused while they are frontmost.
    public var excludedBundleIDs: [String]
    public var pauseInLaunchpad: Bool
    public var pauseInAppSwitcher: Bool
    public var pauseInMissionControl: Bool

    public init(
        excludedBundleIDs: [String] = [],
        pauseInLaunchpad: Bool = true,
        pauseInAppSwitcher: Bool = true,
        pauseInMissionControl: Bool = false
    ) {
        self.excludedBundleIDs = excludedBundleIDs
        self.pauseInLaunchpad = pauseInLaunchpad
        self.pauseInAppSwitcher = pauseInAppSwitcher
        self.pauseInMissionControl = pauseInMissionControl
    }
}

public struct GeneralConfig: Codable, Equatable {
    public var logLevel: String
    public var launchAtLogin: Bool
    public var showNotificationsOnProfileSwitch: Bool
    public var showNotificationsOnControllerConnect: Bool

    public init(
        logLevel: String = "info",
        launchAtLogin: Bool = false,
        showNotificationsOnProfileSwitch: Bool = true,
        showNotificationsOnControllerConnect: Bool = true
    ) {
        self.logLevel = logLevel
        self.launchAtLogin = launchAtLogin
        self.showNotificationsOnProfileSwitch = showNotificationsOnProfileSwitch
        self.showNotificationsOnControllerConnect = showNotificationsOnControllerConnect
    }
}

public struct InputConfig: Codable, Equatable {
    public var chordWindowMs: Int
    public var backgroundMonitoring: Bool
    public var pollRateHz: Int

    public init(
        chordWindowMs: Int = 50,
        backgroundMonitoring: Bool = true,
        pollRateHz: Int = 120
    ) {
        self.chordWindowMs = chordWindowMs
        self.backgroundMonitoring = backgroundMonitoring
        self.pollRateHz = pollRateHz
    }
}

public struct MouseConfig: Codable, Equatable {
    public var globalSensitivity: Double
    public var maxSpeed: Double
    public var accelerationEnabled: Bool
    public var naturalScrolling: Bool

    public init(
        globalSensitivity: Double = 1.0,
        maxSpeed: Double = 1500.0,
        accelerationEnabled: Bool = true,
        naturalScrolling: Bool = false
    ) {
        self.globalSensitivity = globalSensitivity
        self.maxSpeed = maxSpeed
        self.accelerationEnabled = accelerationEnabled
        self.naturalScrolling = naturalScrolling
    }
}

public struct ProfilesConfig: Codable, Equatable {
    public var defaultProfile: String

    public init(defaultProfile: String = "default") {
        self.defaultProfile = defaultProfile
    }
}
