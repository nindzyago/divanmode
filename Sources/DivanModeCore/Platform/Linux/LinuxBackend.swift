#if os(Linux)
import Foundation
import Logging

/// Linux is not ported yet: everything here is a placeholder. The comments name a likely API
/// for each part; docs/PORTING.md has the details and a suggested order.
public struct LinuxBackend: PlatformBackend {
    public let name = "Linux"

    public init() {}

    /// SDL3 or evdev (/dev/input).
    public func makeControllerManager(definitions: [ControllerDefinition]) -> ControllerManaging {
        NotImplementedControllerManager()
    }

    /// uinput; for text, the compositor's virtual keyboard or XTEST.
    public func makeKeyboard() -> KeySimulating & KeyboardOutput { NotImplementedKeyboard() }

    /// uinput relative motion.
    public func makeMouse() -> MouseSimulating { NotImplementedMouse() }

    /// Hyprland/Sway IPC, KWin or _NET_ACTIVE_WINDOW on X11.
    public func makeFocusedAppMonitor() -> FocusedAppMonitoring { NotImplementedFocusedAppMonitor() }

    public func makePauseMonitor() -> PauseMonitoring { NotImplementedPauseMonitor() }

    /// MPRIS over D-Bus for media, wpctl for volume.
    public func perform(_ action: ActionConfig.SystemAction) {
        Logger(label: "com.divanmode.system").warning("\(action.rawValue) is not implemented on \(name) yet")
    }

    public func canSendInput() -> Bool { false }
    public func beginLowLatencyActivity() -> Any? { nil }
    public func endLowLatencyActivity(_ activity: Any) {}
}
#endif
