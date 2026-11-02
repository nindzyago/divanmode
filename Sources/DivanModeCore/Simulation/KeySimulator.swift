import AppKit
import Foundation
import CoreGraphics

/// Protocol for keyboard event simulation, enabling testability.
public protocol KeySimulating {
    func pressKey(code: UInt16, flags: CGEventFlags) throws
    func releaseKey(code: UInt16, flags: CGEventFlags) throws
    func tapKey(code: UInt16, flags: CGEventFlags, holdMs: Int?) throws
    func modifierChanged(code: UInt16, flags: CGEventFlags) throws
}

/// Simulates keyboard events using CGEvent.
public final class KeySimulator: KeySimulating {
    private let eventSource: CGEventSource?

    public init() {
        eventSource = CGEventSource(stateID: .hidSystemState)
    }

    public func pressKey(code: UInt16, flags: CGEventFlags = []) throws {
        guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(code), keyDown: true) else {
            throw SimulationError.eventCreationFailed
        }
        if !flags.isEmpty {
            event.flags = flags
        }
        event.post(tap: .cghidEventTap)
    }

    public func releaseKey(code: UInt16, flags: CGEventFlags = []) throws {
        guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(code), keyDown: false) else {
            throw SimulationError.eventCreationFailed
        }
        if !flags.isEmpty {
            event.flags = flags
        }
        event.post(tap: .cghidEventTap)
    }

    /// Posts a flags-changed event for a modifier key; `flags` is the full modifier state after the change.
    public func modifierChanged(code: UInt16, flags: CGEventFlags) throws {
        guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(code), keyDown: !flags.isEmpty) else {
            throw SimulationError.eventCreationFailed
        }
        event.type = .flagsChanged
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    public func tapKey(code: UInt16, flags: CGEventFlags = [], holdMs: Int? = nil) throws {
        try pressKey(code: code, flags: flags)
        if let holdMs, holdMs > 0 {
            // Blocking call — only use from non-cooperative (thread-based) contexts.
            // MacroRunner handles delays externally via Task.sleep for async contexts.
            Thread.sleep(forTimeInterval: Double(holdMs) / 1000.0)
        }
        try releaseKey(code: code, flags: flags)
    }
}

/// Simulates mouse events using CGEvent.
public protocol MouseSimulating {
    func moveMouse(dx: Double, dy: Double) throws
    func click(button: ActionConfig.MouseClickAction.MouseButton, down: Bool) throws
    func scroll(dx: Double, dy: Double) throws
}

public final class MouseSimulator: MouseSimulating {
    private let eventSource: CGEventSource?
    /// Sub-pixel position from the previous move, so slow stick movement accumulates.
    private var lastKnownPosition: CGPoint?
    private var heldButtons: Set<ActionConfig.MouseClickAction.MouseButton> = []

    public init() {
        eventSource = CGEventSource(stateID: .hidSystemState)
    }

    /// Where the cursor really is, in global top-left coordinates.
    private func getCurrentPosition() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// Start from the remembered sub-pixel position only while the real cursor is still there.
    /// If the trackpad, a screen edge or macOS moved it, continue from where it actually is
    /// instead of jumping back.
    private func basePosition() -> CGPoint {
        let actual = getCurrentPosition()
        guard let last = lastKnownPosition, abs(last.x - actual.x) <= 1.5, abs(last.y - actual.y) <= 1.5 else {
            return actual
        }
        return last
    }

    /// Keep the target on screen so the cursor never "drifts off" past an edge.
    private func clampToDisplays(_ point: CGPoint) -> CGPoint {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &displays, &count)
        let bounds = displays.map { CGDisplayBounds($0) }
        if bounds.contains(where: { $0.contains(point) }) { return point }
        guard let nearest = bounds.min(by: { distance(point, $0) < distance(point, $1) }) else { return point }
        return CGPoint(
            x: min(max(point.x, nearest.minX), nearest.maxX - 1),
            y: min(max(point.y, nearest.minY), nearest.maxY - 1)
        )
    }

    private func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    public func moveMouse(dx: Double, dy: Double) throws {
        let currentPos = basePosition()
        let newPos = clampToDisplays(CGPoint(x: currentPos.x + dx, y: currentPos.y + dy))

        // While a button is held, macOS expects drag events, not plain moves.
        let mouseType: CGEventType
        let mouseButton: CGMouseButton
        if heldButtons.contains(.left) {
            (mouseType, mouseButton) = (.leftMouseDragged, .left)
        } else if heldButtons.contains(.right) {
            (mouseType, mouseButton) = (.rightMouseDragged, .right)
        } else if heldButtons.contains(.middle) {
            (mouseType, mouseButton) = (.otherMouseDragged, .center)
        } else {
            (mouseType, mouseButton) = (.mouseMoved, .left)
        }

        guard let event = CGEvent(
            mouseEventSource: eventSource,
            mouseType: mouseType,
            mouseCursorPosition: newPos,
            mouseButton: mouseButton
        ) else {
            throw SimulationError.eventCreationFailed
        }
        event.post(tap: .cghidEventTap)
        lastKnownPosition = newPos
    }

    public func click(button: ActionConfig.MouseClickAction.MouseButton, down: Bool) throws {
        let pos = basePosition()
        if down { heldButtons.insert(button) } else { heldButtons.remove(button) }

        let mouseType: CGEventType
        let mouseButton: CGMouseButton
        switch button {
        case .left:   (mouseType, mouseButton) = (down ? .leftMouseDown : .leftMouseUp, .left)
        case .right:  (mouseType, mouseButton) = (down ? .rightMouseDown : .rightMouseUp, .right)
        case .middle: (mouseType, mouseButton) = (down ? .otherMouseDown : .otherMouseUp, .center)
        }

        guard let event = CGEvent(
            mouseEventSource: eventSource,
            mouseType: mouseType,
            mouseCursorPosition: pos,
            mouseButton: mouseButton
        ) else {
            throw SimulationError.eventCreationFailed
        }
        event.post(tap: .cghidEventTap)
    }

    public func scroll(dx: Double, dy: Double) throws {
        guard let event = CGEvent(
            scrollWheelEvent2Source: eventSource,
            units: .pixel,
            wheelCount: 2,
            wheel1: Int32(dy),
            wheel2: Int32(dx),
            wheel3: 0
        ) else {
            throw SimulationError.eventCreationFailed
        }
        event.post(tap: .cghidEventTap)
    }
}

public enum SimulationError: Error, CustomStringConvertible {
    case eventCreationFailed
    case accessibilityNotGranted

    public var description: String {
        switch self {
        case .eventCreationFailed:
            return "Failed to create CGEvent"
        case .accessibilityNotGranted:
            return "Accessibility permission not granted. Go to System Settings > Privacy & Security > Accessibility"
        }
    }
}
