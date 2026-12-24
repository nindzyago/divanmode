import Foundation
import Logging
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Placeholders for a platform that is not ported yet: they compile and do nothing useful.
// A backend swaps them for real implementations one by one. Sending input throws, so the
// log says what is missing instead of silently ignoring the gamepad.

public final class NotImplementedControllerManager: ControllerManaging {
    public let connectedControllers: [ControllerHandle] = []
    public var onControllerConnected: ((ControllerHandle) -> Void)?
    public var onControllerDisconnected: ((ControllerHandle) -> Void)?
    public var onInputChanged: ((ControllerHandle, String, Float) -> Void)?

    public init() {}

    public func startMonitoring() {
        Logger(label: "com.divanmode.controller").warning("Reading gamepads is not implemented on this platform yet, see docs/PORTING.md")
    }
    public func stopMonitoring() {}
}

public final class NotImplementedKeyboard: KeySimulating, KeyboardOutput {
    public init() {}

    public func pressKey(code: UInt16, flags: CGEventFlags) throws { throw missing }
    public func releaseKey(code: UInt16, flags: CGEventFlags) throws { throw missing }
    public func tapKey(code: UInt16, flags: CGEventFlags, holdMs: Int?) throws { throw missing }
    public func modifierChanged(code: UInt16, flags: CGEventFlags) throws { throw missing }
    public func typeText(_ text: String) throws { throw missing }

    private var missing: SimulationError { .notImplemented("Keyboard output") }
}

public final class NotImplementedMouse: MouseSimulating {
    public init() {}

    public func moveMouse(dx: Double, dy: Double) throws { throw missing }
    public func click(button: ActionConfig.MouseClickAction.MouseButton, down: Bool) throws { throw missing }
    public func scroll(dx: Double, dy: Double) throws { throw missing }

    private var missing: SimulationError { .notImplemented("Mouse output") }
}

/// No app is ever reported, so the default profile stays active.
public final class NotImplementedFocusedAppMonitor: FocusedAppMonitoring {
    public let currentApp: AppIdentifier? = nil
    public var onAppChanged: ((AppIdentifier) -> Void)?

    public init() {}

    public func startMonitoring() {}
    public func stopMonitoring() {}
}

/// Never pauses. Enough for a system that does not react to gamepads by itself.
public final class NotImplementedPauseMonitor: PauseMonitoring {
    public var onChange: ((PauseReason?) -> Void)?

    public init() {}

    public func update(config: PauseConfig) {}
    public func start() {}
    public func stop() {}
    public func setHomeButtonHeld(_ held: Bool) {}
}
