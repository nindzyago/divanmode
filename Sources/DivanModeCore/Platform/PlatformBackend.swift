import Foundation

/// One operating system: builds everything DivanMode needs from it. To port DivanMode, fill in
/// the backend for your system one method at a time; see docs/PORTING.md.
public protocol PlatformBackend {
    var name: String { get }

    /// Finds gamepads and reports their input under the canonical element names
    /// (`ControllerDefinition.knownElements`).
    func makeControllerManager(definitions: [ControllerDefinition]) -> ControllerManaging
    /// Presses keys and types text into the focused app. Key codes are macOS virtual key codes
    /// on every platform, because profiles store them; a port translates them.
    func makeKeyboard() -> KeySimulating & KeyboardOutput
    func makeMouse() -> MouseSimulating
    func makeFocusedAppMonitor() -> FocusedAppMonitoring
    func makePauseMonitor() -> PauseMonitoring
    /// Volume, media keys, window overview and the like. Unsupported actions do nothing.
    func perform(_ action: ActionConfig.SystemAction)

    /// Whether the system lets DivanMode send keys and mouse events right now.
    func canSendInput() -> Bool
    /// Keeps the system from slowing down the timers that move the cursor.
    func beginLowLatencyActivity() -> Any?
    func endLowLatencyActivity(_ activity: Any)
}

public enum Platform {
    public static let current: PlatformBackend = {
        #if os(macOS)
        return MacBackend()
        #elseif os(Windows)
        return WindowsBackend()
        #else
        return LinuxBackend()
        #endif
    }()
}
