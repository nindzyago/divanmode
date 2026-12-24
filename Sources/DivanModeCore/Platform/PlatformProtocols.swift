import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// What DivanMode needs from an operating system. Everything outside Platform/ talks only to
// these protocols, so a port implements them and leaves the mapping code alone.

/// Protocol for controller management, enabling testability.
public protocol ControllerManaging: AnyObject {
    var connectedControllers: [ControllerHandle] { get }
    var onControllerConnected: ((ControllerHandle) -> Void)? { get set }
    var onControllerDisconnected: ((ControllerHandle) -> Void)? { get set }
    var onInputChanged: ((ControllerHandle, String, Float) -> Void)? { get set }
    func startMonitoring()
    func stopMonitoring()
}

/// Protocol for keyboard event simulation, enabling testability.
public protocol KeySimulating {
    func pressKey(code: UInt16, flags: CGEventFlags) throws
    func releaseKey(code: UInt16, flags: CGEventFlags) throws
    func tapKey(code: UInt16, flags: CGEventFlags, holdMs: Int?) throws
    func modifierChanged(code: UInt16, flags: CGEventFlags) throws
}

/// Protocol for mouse event simulation, enabling testability.
public protocol MouseSimulating {
    func moveMouse(dx: Double, dy: Double) throws
    func click(button: ActionConfig.MouseClickAction.MouseButton, down: Bool) throws
    func scroll(dx: Double, dy: Double) throws
    /// A complete double (or triple) click at the cursor, sent on a single press.
    func multiClick(button: ActionConfig.MouseClickAction.MouseButton, count: Int) throws
}

public extension MouseSimulating {
    func multiClick(button: ActionConfig.MouseClickAction.MouseButton, count: Int) throws {
        for _ in 0..<count {
            try click(button: button, down: true)
            try click(button: button, down: false)
        }
    }
}

/// Modifiers DivanMode itself holds down for a bare-modifier binding ("Hold ⌘").
///
/// Mouse events get exactly these flags. Left to inherit them from the event source, they
/// pick up modifier state left behind by posted shortcuts: after ⌃← or ⌃→ (switch desktops)
/// the source could still report ⌃, and macOS turns a ⌃-click into a right click.
public enum HeldModifiers {
    public static var flags: CGEventFlags = []
}

/// Protocol for monitoring the frontmost application.
public protocol FocusedAppMonitoring: AnyObject {
    var currentApp: AppIdentifier? { get }
    var onAppChanged: ((AppIdentifier) -> Void)? { get set }
    func startMonitoring()
    func stopMonitoring()
}

/// Tells when the system (or an excluded app) handles the controller itself and mapping must stop.
public protocol PauseMonitoring: AnyObject {
    var onChange: ((PauseReason?) -> Void)? { get set }
    func update(config: PauseConfig)
    func start()
    func stop()
    func setHomeButtonHeld(_ held: Bool)
}

public enum PauseReason: Equatable, CustomStringConvertible {
    case excludedApp(String)
    case launchpad
    case appSwitcher
    case homeButton
    case missionControl

    public var description: String {
        switch self {
        case .excludedApp(let bundleID): return "app \(bundleID)"
        case .launchpad: return "Launchpad"
        case .appSwitcher: return "App Switcher"
        case .homeButton: return "PS button"
        case .missionControl: return "Mission Control"
        }
    }
}

public enum SimulationError: Error, CustomStringConvertible {
    case eventCreationFailed
    case accessibilityNotGranted
    /// This platform has no implementation yet, see docs/PORTING.md.
    case notImplemented(String)

    public var description: String {
        switch self {
        case .eventCreationFailed:
            return "Failed to create CGEvent"
        case .accessibilityNotGranted:
            return "Accessibility permission not granted. Go to System Settings > Privacy & Security > Accessibility"
        case .notImplemented(let what):
            return "\(what) is not implemented on this platform yet, see docs/PORTING.md"
        }
    }
}
