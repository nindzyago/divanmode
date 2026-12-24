#if os(Windows)
import Foundation
import Logging

/// Windows is not ported yet: everything here is a placeholder. The comments name a likely API
/// for each part; docs/PORTING.md has the details and a suggested order.
public struct WindowsBackend: PlatformBackend {
    public let name = "Windows"

    public init() {}

    /// SDL3, or GameInput / XInput.
    public func makeControllerManager(definitions: [ControllerDefinition]) -> ControllerManaging {
        NotImplementedControllerManager()
    }

    /// SendInput; KEYEVENTF_UNICODE for text.
    public func makeKeyboard() -> KeySimulating & KeyboardOutput { NotImplementedKeyboard() }

    /// SendInput with MOUSEEVENTF_MOVE.
    public func makeMouse() -> MouseSimulating { NotImplementedMouse() }

    /// GetForegroundWindow with SetWinEventHook.
    public func makeFocusedAppMonitor() -> FocusedAppMonitoring { NotImplementedFocusedAppMonitor() }

    public func makePauseMonitor() -> PauseMonitoring { NotImplementedPauseMonitor() }

    /// VK_MEDIA_* and VK_VOLUME_* keys.
    public func perform(_ action: ActionConfig.SystemAction) {
        Logger(label: "com.divanmode.system").warning("\(action.rawValue) is not implemented on \(name) yet")
    }

    public func canSendInput() -> Bool { false }
    public func beginLowLatencyActivity() -> Any? { nil }
    public func endLowLatencyActivity(_ activity: Any) {}
}
#endif
