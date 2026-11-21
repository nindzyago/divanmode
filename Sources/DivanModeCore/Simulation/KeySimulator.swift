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

    /// Arrow keys on a real keyboard always carry the fn and numeric-pad flags, and the
    /// navigation / F-keys carry fn. System shortcuts are registered with them
    /// (e.g. "Move left a space" is ⌃+fn+←), so a bare ⌃← would not match and just beep.
    static func keyboardFlags(code: UInt16, flags: CGEventFlags) -> CGEventFlags {
        switch code {
        case 123...126:
            return flags.union([.maskSecondaryFn, .maskNumericPad])
        case 115, 116, 117, 119, 121, // Home, Page Up, Forward Delete, End, Page Down
             96...101, 103, 105, 107, 109, 111, 113, 118, 120, 122: // F1–F15
            return flags.union(.maskSecondaryFn)
        default:
            return flags
        }
    }

    public func pressKey(code: UInt16, flags: CGEventFlags = []) throws {
        try postKey(code: code, down: true, flags: flags)
    }

    public func releaseKey(code: UInt16, flags: CGEventFlags = []) throws {
        try postKey(code: code, down: false, flags: flags)
    }

    private func postKey(code: UInt16, down: Bool, flags: CGEventFlags) throws {
        guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(code), keyDown: down) else {
            throw SimulationError.eventCreationFailed
        }
        // Always set the flags, even when empty: otherwise the event inherits the source's
        // modifier state, which can still carry ⌃ from an earlier ⌃← and turn keys into shortcuts.
        event.flags = Self.keyboardFlags(code: code, flags: flags)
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

extension KeySimulator: KeyboardOutput {
    /// Types each character as itself, whatever layout macOS has selected: the key events
    /// carry the text, so Russian letters come out right with an English layout and back.
    public func typeText(_ text: String) throws {
        for character in text {
            let units = Array(String(character).utf16)
            // The physical key that carries this character, for apps that read key codes
            // (browsers' KeyboardEvent.code, terminals); the text itself wins everywhere else.
            let physical = KeyboardKeyCodes.physicalKey(for: character)
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: physical?.code ?? 0, keyDown: down) else {
                    throw SimulationError.eventCreationFailed
                }
                event.flags = physical?.shift == true ? .maskShift : []
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event.post(tap: .cghidEventTap)
            }
        }
    }
}

/// Simulates mouse events using CGEvent.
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

public final class MouseSimulator: MouseSimulating {
    private let eventSource: CGEventSource?
    /// Sub-pixel position from the previous move, so slow stick movement accumulates.
    private var lastKnownPosition: CGPoint?
    /// Points posted in the last few ticks; see `basePosition()`.
    private var recentPositions: [CGPoint] = []
    private var heldButtons: Set<ActionConfig.MouseClickAction.MouseButton> = []
    private var cachedDisplays: [CGRect] = []
    private var lastDisplaysCheckTime: CFAbsoluteTime = 0

    public init() {
        eventSource = CGEventSource(stateID: .hidSystemState)
    }

    /// Where the cursor really is, in global top-left coordinates.
    private func getCurrentPosition() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// Continue from our own sub-pixel position unless the trackpad, a screen edge or
    /// macOS moved the cursor somewhere we never put it.
    ///
    /// The window server applies posted moves asynchronously, so under load the cursor it
    /// reports can still be one or several ticks behind (10+ pt apart at full stick speed).
    /// Comparing only with the last posted point mistook that lag for an outside move,
    /// restarted from the stale spot and re-sent the same step: the cursor stalled.
    /// So the reported cursor counts as ours while it sits on any recently posted point.
    private func basePosition() -> CGPoint {
        let actual = getCurrentPosition()
        guard let last = lastKnownPosition else { return actual }
        let ours = recentPositions.contains { abs($0.x - actual.x) <= 2 && abs($0.y - actual.y) <= 2 }
        if ours { return last }
        lastKnownPosition = nil
        recentPositions.removeAll()
        return actual
    }

    private func remember(_ point: CGPoint) {
        lastKnownPosition = point
        recentPositions.append(point)
        if recentPositions.count > 12 { recentPositions.removeFirst() }
    }

    /// Keep the target on screen so the cursor never "drifts off" past an edge.
    private func clampToDisplays(_ point: CGPoint) -> CGPoint {
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastDisplaysCheckTime > 2.0 || cachedDisplays.isEmpty {
            lastDisplaysCheckTime = now
            var count: UInt32 = 0
            CGGetActiveDisplayList(0, nil, &count)
            var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
            CGGetActiveDisplayList(count, &displays, &count)
            cachedDisplays = displays.map { CGDisplayBounds($0) }
        }

        let bounds = cachedDisplays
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
        event.flags = HeldModifiers.flags
        event.post(tap: .cghidEventTap)
        remember(newPos)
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
        event.flags = HeldModifiers.flags
        event.post(tap: .cghidEventTap)
    }

    /// macOS only treats clicks as a double click when each event carries its click number.
    public func multiClick(button: ActionConfig.MouseClickAction.MouseButton, count: Int) throws {
        let pos = basePosition()
        let (downType, upType, mouseButton): (CGEventType, CGEventType, CGMouseButton)
        switch button {
        case .left:   (downType, upType, mouseButton) = (.leftMouseDown, .leftMouseUp, .left)
        case .right:  (downType, upType, mouseButton) = (.rightMouseDown, .rightMouseUp, .right)
        case .middle: (downType, upType, mouseButton) = (.otherMouseDown, .otherMouseUp, .center)
        }
        for clickNumber in 1...max(count, 1) {
            for type in [downType, upType] {
                guard let event = CGEvent(mouseEventSource: eventSource, mouseType: type,
                                          mouseCursorPosition: pos, mouseButton: mouseButton) else {
                    throw SimulationError.eventCreationFailed
                }
                event.setIntegerValueField(.mouseEventClickState, value: Int64(clickNumber))
                event.flags = HeldModifiers.flags
                event.post(tap: .cghidEventTap)
            }
        }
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
        event.flags = HeldModifiers.flags
        event.post(tap: .cghidEventTap)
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
