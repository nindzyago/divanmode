import Foundation
import Logging

/// Handles analog stick and trigger input processing, routing through StickProcessor/TriggerProcessor
/// and driving mouse movement, scrolling, and virtual key output at a fixed tick rate.
public final class AnalogHandler {

    // MARK: - Types

    private struct StickState {
        var processor: StickProcessor
        var config: StickConfig
        var lastRawX: Float = 0
        var lastRawY: Float = 0
        /// Direction keys currently held for wasd/arrows mode
        var heldKeys: Set<UInt16> = []
    }

    private struct TriggerState {
        var processor: TriggerProcessor
        var config: TriggerConfig
        var wasPressed: Bool = false
    }

    private enum Axis { case x, y }

    // MARK: - Dependencies

    private let mouseSimulator: MouseSimulating
    private let keySimulator: KeySimulating
    private let actionDispatcher: ActionDispatching
    private let logger = Logger(label: "com.divanmode.analog")

    // MARK: - State

    private var sticks: [String: StickState] = [:]
    private var triggers: [String: TriggerState] = [:]
    /// Maps axis element names to their owning stick. E.g. "Left Thumbstick X Axis" → ("Left Thumbstick", .x)
    private var axisToStick: [String: (stickName: String, axis: Axis)] = [:]

    private var mouseDrivers: [String: MouseDriver] = [:]
    private var tickTimer: Timer?
    private var tickInterval: Double = 1.0 / 120.0
    private var globalMouseConfig = MouseConfig()

    /// Touchpad cursor: nil when the profile turns it off.
    private var touchpad: TouchpadConfig?
    /// Latest position of each finger; (0, 0) means that finger is not on the pad.
    private var touchpadRaw: [(x: Float, y: Float)] = [(0, 0), (0, 0)]
    /// Position the last tick worked from: one finger for the cursor, the midpoint of two
    /// for scrolling. nil while nobody touches the pad or right after the finger count changed.
    private var touchpadLast: (x: Double, y: Double)?
    private var touchpadLastFingers = 0
    /// Scroll events carry whole pixels; the fraction waits for the next tick.
    private var touchpadScrollRemainder: (x: Double, y: Double) = (0, 0)

    /// What two fingers on the pad are doing. Decided early and kept until the count changes,
    /// so a scroll never turns into a zoom halfway, as on a MacBook.
    private enum TwoFingerMode { case undecided, scroll, pinch, done }
    private var twoFingerMode = TwoFingerMode.undecided
    private var twoFingerStart: (mid: (x: Double, y: Double), distance: Double, time: CFAbsoluteTime)?
    /// Finger distance at the last pinch step.
    private var pinchStepFrom = 0.0
    private var pinchFired: Set<TouchpadGesture.Kind> = []
    /// From first touch until the pad is empty again, for tap-to-click.
    private var touchSession: (start: CFAbsoluteTime, maxFingers: Int, travel: Double, pressed: Bool)?
    private var touchpadButtonDown = false
    /// The two-finger click action held while the pad stays pressed.
    private var heldTwoFingerClick: ActionConfig?

    /// Spread or pinch this much (in pad widths) before it counts as a pinch, not a scroll.
    static let pinchStartThreshold = 0.08
    /// Distance change per zoom step at pinch sensitivity 1.0.
    static let pinchStep = 0.25
    /// Midpoint movement that settles two fingers into scrolling.
    static let scrollStartThreshold = 0.04
    /// A swipe: the fingers cross this much of the pad sideways within `swipeMaxDuration`.
    static let swipeDistance = 0.6
    static let swipeMaxDuration = 0.35
    /// A tap: shorter than this and moving less than `tapMaxTravel`.
    static let tapMaxDuration = 0.25
    static let tapMaxTravel = 0.06

    /// Points the cursor travels per unit of finger movement at sensitivity 1.0.
    /// The pad reports -1...1, so one full swipe across it is 500 points.
    static let touchpadPointsPerUnit = 250.0
    /// The DualShock pad is about half as tall as it is wide, but both axes report -1...1.
    /// Scaling Y keeps a finger moving the same distance in any direction just as fast.
    static let touchpadAspect = 0.5
    /// A larger jump between ticks is a new touch somewhere else, not a slide.
    static let touchpadJumpThreshold = 0.5
    private static let touchpadPrefixes = ["Touchpad 1 ", "Touchpad 2 "]

    // MARK: - Direction Key Maps

    private static let wasdKeys: (up: UInt16, down: UInt16, left: UInt16, right: UInt16) = (13, 1, 0, 2) // W, S, A, D
    private static let arrowKeys: (up: UInt16, down: UInt16, left: UInt16, right: UInt16) = (126, 125, 123, 124)
    private static let directionThreshold = 0.5

    // MARK: - Init

    public init(
        mouseSimulator: MouseSimulating,
        keySimulator: KeySimulating,
        actionDispatcher: ActionDispatching
    ) {
        self.mouseSimulator = mouseSimulator
        self.keySimulator = keySimulator
        self.actionDispatcher = actionDispatcher
    }

    // MARK: - Configuration

    /// Rebuild all processors from the active profile. Stops any running drivers first.
    public func configure(profile: Profile, globalConfig: GlobalConfig) {
        stop()

        sticks.removeAll()
        triggers.removeAll()
        axisToStick.removeAll()
        globalMouseConfig = globalConfig.mouse

        let touchpadConfig = profile.touchpad ?? TouchpadConfig()
        touchpad = touchpadConfig.mode == .disabled ? nil : touchpadConfig
        resetTouchpad()

        // Build stick processors and axis mapping
        for (stickName, stickConfig) in profile.sticks {
            guard stickConfig.mode != .disabled else { continue }

            sticks[stickName] = StickState(
                processor: StickProcessor(config: stickConfig),
                config: stickConfig
            )
            axisToStick["\(stickName) X Axis"] = (stickName, .x)
            axisToStick["\(stickName) Y Axis"] = (stickName, .y)
        }

        // Build trigger processors
        for (triggerName, triggerConfig) in profile.triggers {
            guard triggerConfig.mode != .disabled else { continue }

            triggers[triggerName] = TriggerState(
                processor: TriggerProcessor(config: triggerConfig),
                config: triggerConfig
            )
        }

        start(tickRate: globalConfig.input.pollRateHz)
    }

    // MARK: - Input Routing

    /// Attempt to handle an input as an analog stick or trigger.
    /// - Returns: `true` if the element was consumed by the analog pipeline (caller should skip digital binding lookup).
    public func handleInput(elementName: String, value: Float) -> Bool {
        // Check stick axes
        if let mapping = axisToStick[elementName] {
            updateStickAxis(stickName: mapping.stickName, axis: mapping.axis, value: value)
            return true
        }

        // Both touchpad fingers; their direction "buttons" are swallowed too
        if touchpad != nil,
           let finger = Self.touchpadPrefixes.firstIndex(where: { elementName.hasPrefix($0) }) {
            switch elementName.dropFirst(Self.touchpadPrefixes[finger].count) {
            case "X Axis": touchpadRaw[finger].x = value
            case "Y Axis": touchpadRaw[finger].y = value
            default: break
            }
            return true
        }

        if touchpad != nil, elementName == "Touchpad Button" {
            return handleTouchpadButton(pressed: value > 0.5)
        }

        // Check triggers
        if triggers[elementName] != nil {
            updateTrigger(name: elementName, value: value)
            return true
        }

        return false
    }

    // MARK: - Lifecycle

    public func stop() {
        tickTimer?.invalidate()
        tickTimer = nil

        mouseDrivers.removeAll()

        releaseAllHeldInputs()
    }

    /// Release outputs and clear input state after a disconnect, without stopping the tick loop.
    public func releaseAllHeldInputs() {
        let triggerActions = triggers.values.filter { $0.wasPressed }.compactMap { $0.config.action }
        for name in triggers.keys {
            triggers[name]?.wasPressed = false
        }
        for name in sticks.keys {
            sticks[name]?.lastRawX = 0
            sticks[name]?.lastRawY = 0
        }
        if let held = heldTwoFingerClick {
            heldTwoFingerClick = nil
            dispatch(held, pressed: false)
        }
        resetTouchpad()
        releaseAllDirectionKeys()

        for action in triggerActions {
            do { try actionDispatcher.dispatch(action, pressed: false) }
            catch { logger.error("Trigger release failed: \(error)") }
        }
    }

    // MARK: - Private — Axis Updates

    private func updateStickAxis(stickName: String, axis: Axis, value: Float) {
        switch axis {
        case .x: sticks[stickName]?.lastRawX = value
        case .y: sticks[stickName]?.lastRawY = value
        }
    }

    private func updateTrigger(name: String, value: Float) {
        guard var state = triggers[name] else { return }

        let result = state.processor.process(rawValue: value)
        let wasPressed = state.wasPressed
        state.wasPressed = result.isPressed
        // Dispatch can synchronously switch profiles. Store state before calling out.
        triggers[name] = state

        // Detect threshold crossing
        if result.isPressed && !wasPressed {
            if let action = state.config.action {
                do { try actionDispatcher.dispatch(action, pressed: true) }
                catch { logger.error("Trigger dispatch failed: \(error)") }
            }
        } else if !result.isPressed && wasPressed {
            if let action = state.config.action {
                do { try actionDispatcher.dispatch(action, pressed: false) }
                catch { logger.error("Trigger release failed: \(error)") }
            }
        }
    }

    // MARK: - Private — Tick Loop

    private func start(tickRate: Int) {
        tickInterval = 1.0 / Double(max(tickRate, 1))

        // Create MouseDrivers for mouse-mode sticks
        for (stickName, stickState) in sticks where stickState.config.mode == .mouse {
            let driver = MouseDriver(mouseSimulator: mouseSimulator)
            // Sensitivity is already applied by StickProcessor; the driver stays at 1.0.
            driver.maxSpeed = globalMouseConfig.maxSpeed * globalMouseConfig.globalSensitivity
            driver.configure(tickRate: tickRate)
            mouseDrivers[stickName] = driver
        }

        // Single unified tick timer for ALL active sticks (mouse, scroll, wasd, arrows)
        if !sticks.isEmpty || touchpad != nil {
            let timer = Timer(timeInterval: tickInterval, repeats: true) { [weak self] _ in
                self?.tick()
            }
            timer.tolerance = 0
            RunLoop.main.add(timer, forMode: .common)
            tickTimer = timer
        }
    }

    private func tick() {
        tickTouchpad()

        for (stickName, stickState) in sticks {
            let processed = stickState.processor.process(rawX: stickState.lastRawX, rawY: stickState.lastRawY)

            switch stickState.config.mode {
            case .mouse:
                mouseDrivers[stickName]?.updateInput(x: processed.x, y: processed.y)
                mouseDrivers[stickName]?.tick()

            case .scroll:
                guard abs(processed.x) > 0.001 || abs(processed.y) > 0.001 else { continue }
                let direction = stickState.config.invertScroll == true ? -1.0 : 1.0
                let speed = (stickState.config.scrollSpeed ?? 5.0) * direction
                let dx = processed.x * speed
                let dy = -processed.y * speed  // Invert Y for natural scroll direction
                do { try mouseSimulator.scroll(dx: dx, dy: dy) }
                catch { logger.error("Scroll failed: \(error)") }

            case .wasd:
                updateDirectionKeys(stickName: stickName, x: processed.x, y: processed.y, keys: Self.wasdKeys)

            case .arrows:
                updateDirectionKeys(stickName: stickName, x: processed.x, y: processed.y, keys: Self.arrowKeys)

            case .disabled:
                break
            }
        }
    }

    private func resetTouchpad() {
        touchpadRaw = [(0, 0), (0, 0)]
        touchpadLast = nil
        touchpadLastFingers = 0
        touchpadScrollRemainder = (0, 0)
        twoFingerMode = .undecided
        twoFingerStart = nil
        pinchFired = []
        touchSession = nil
        touchpadButtonDown = false
    }

    /// Finger positions in pad widths: Y is scaled so distances and angles are true to the pad.
    private var fingersOnPad: [(x: Double, y: Double)] {
        touchpadRaw
            .filter { abs($0.x) > 0.0001 || abs($0.y) > 0.0001 }  // a lifted finger reports (0, 0)
            .map { (x: Double($0.x), y: Double($0.y) * Self.touchpadAspect) }
    }

    private var twoFingerGesturesOn: Bool {
        guard let touchpad else { return false }
        return touchpad.twoFingerScroll != false
            || [.pinchIn, .pinchOut, .swipeLeft, .swipeRight].contains { touchpad.gesture($0).enabled }
    }

    /// Pressing the pad with two fingers on it does the two-finger click (right click by default).
    /// Returns true when it handled the button, false to leave it to the normal binding.
    private func handleTouchpadButton(pressed: Bool) -> Bool {
        guard pressed != touchpadButtonDown else { return heldTwoFingerClick != nil }
        touchpadButtonDown = pressed
        if pressed {
            touchSession?.pressed = true
            guard let touchpad, fingersOnPad.count >= 2 else { return false }
            let gesture = touchpad.gesture(.twoFingerClick)
            guard gesture.enabled, let action = gesture.action else { return false }
            heldTwoFingerClick = action
            dispatch(action, pressed: true)
            return true
        }
        guard let held = heldTwoFingerClick else { return false }
        heldTwoFingerClick = nil
        dispatch(held, pressed: false)
        return true
    }

    /// Like a laptop trackpad: one finger moves the cursor by how far it slid since the last
    /// tick; two fingers scroll, pinch or swipe.
    private func tickTouchpad() {
        guard let touchpad else { return }
        let now = CFAbsoluteTimeGetCurrent()
        let fingers = fingersOnPad
        let count = fingers.count >= 2 && twoFingerGesturesOn ? 2 : min(fingers.count, 1)

        guard count > 0 else {
            endTouchSession(now: now, config: touchpad)
            touchpadLast = nil
            touchpadLastFingers = 0
            return
        }
        if touchSession == nil { touchSession = (now, 0, 0, touchpadButtonDown) }
        if let seen = touchSession?.maxFingers, fingers.count > seen { touchSession?.maxFingers = fingers.count }

        let current = count == 2
            ? (x: (fingers[0].x + fingers[1].x) / 2, y: (fingers[0].y + fingers[1].y) / 2)
            : fingers[0]
        let distance = count == 2 ? hypot(fingers[0].x - fingers[1].x, fingers[0].y - fingers[1].y) : 0
        // A finger landed or lifted: start over from here, or the cursor would jump
        // between one finger and the midpoint of two.
        let last = touchpadLastFingers == count ? touchpadLast : nil
        touchpadLast = current
        touchpadLastFingers = count
        guard let last else {
            touchpadScrollRemainder = (0, 0)
            if count == 2 {
                twoFingerMode = .undecided
                twoFingerStart = (current, distance, now)
                pinchStepFrom = distance
                pinchFired = []
            }
            return
        }

        let deltaX = current.x - last.x
        let deltaY = current.y - last.y
        // A lift and a new touch between two reports: start over instead of jumping
        guard abs(deltaX) < Self.touchpadJumpThreshold, abs(deltaY) < Self.touchpadJumpThreshold else { return }
        touchSession?.travel += hypot(deltaX, deltaY)

        if count == 2 {
            tickTwoFingers(mid: current, distance: distance, delta: (deltaX, deltaY), now: now, config: touchpad)
            return
        }
        guard abs(deltaX) > 0.0001 || abs(deltaY) > 0.0001 else { return }
        let scale = Self.touchpadPointsPerUnit * touchpad.sensitivity * globalMouseConfig.globalSensitivity
        do { try mouseSimulator.moveMouse(dx: deltaX * scale, dy: -deltaY * scale) }
        catch { logger.error("Touchpad move failed: \(error)") }
    }

    private func tickTwoFingers(mid: (x: Double, y: Double), distance: Double, delta: (x: Double, y: Double),
                                now: CFAbsoluteTime, config: TouchpadConfig) {
        guard let start = twoFingerStart else { return }
        let spread = distance - start.distance
        let moved = (x: mid.x - start.mid.x, y: mid.y - start.mid.y)

        if twoFingerMode == .undecided {
            let pinchKind: TouchpadGesture.Kind = spread > 0 ? .pinchOut : .pinchIn
            if config.gesture(pinchKind).enabled,
               abs(spread) > Self.pinchStartThreshold,
               abs(spread) > hypot(moved.x, moved.y) * 1.5 {
                twoFingerMode = .pinch
            } else if hypot(moved.x, moved.y) > Self.scrollStartThreshold {
                twoFingerMode = .scroll
            } else {
                return
            }
        }

        switch twoFingerMode {
        case .pinch:
            touchSession?.travel += Self.tapMaxTravel  // never a tap
            let step = Self.pinchStep / max(config.pinchSensitivity ?? 1.0, 0.1)
            while distance - pinchStepFrom >= step {
                pinchStepFrom += step
                firePinch(.pinchOut, config: config)
            }
            while pinchStepFrom - distance >= step {
                pinchStepFrom -= step
                firePinch(.pinchIn, config: config)
            }

        case .scroll:
            if now - start.time <= Self.swipeMaxDuration,
               abs(moved.x) > Self.swipeDistance, abs(moved.x) > abs(moved.y) * 2 {
                let kind: TouchpadGesture.Kind = moved.x > 0 ? .swipeRight : .swipeLeft
                if fire(kind, config: config) {
                    twoFingerMode = .done
                    return
                }
            }
            if config.twoFingerScroll != false {
                scrollTouchpad(dx: delta.x, dy: delta.y, config: config)
            }

        case .undecided, .done:
            break
        }
    }

    private func firePinch(_ kind: TouchpadGesture.Kind, config: TouchpadConfig) {
        let gesture = config.gesture(kind)
        guard gesture.repeats == true || !pinchFired.contains(kind) else { return }
        if fire(kind, config: config) { pinchFired.insert(kind) }
    }

    /// Press and release the gesture's action. Returns false when the gesture is off.
    @discardableResult
    private func fire(_ kind: TouchpadGesture.Kind, config: TouchpadConfig) -> Bool {
        let gesture = config.gesture(kind)
        guard gesture.enabled, let action = gesture.action else { return false }
        dispatch(action, pressed: true)
        dispatch(action, pressed: false)
        return true
    }

    private func endTouchSession(now: CFAbsoluteTime, config: TouchpadConfig) {
        guard let session = touchSession else { return }
        touchSession = nil
        guard config.tapToClick == true, !session.pressed,
              now - session.start <= Self.tapMaxDuration, session.travel <= Self.tapMaxTravel else { return }
        if session.maxFingers >= 2 {
            fire(.twoFingerClick, config: config)
        } else {
            dispatch(.mouseClick(.init(button: .left)), pressed: true)
            dispatch(.mouseClick(.init(button: .left)), pressed: false)
        }
    }

    private func dispatch(_ action: ActionConfig, pressed: Bool) {
        do { try actionDispatcher.dispatch(action, pressed: pressed) }
        catch { logger.error("Touchpad action failed: \(error)") }
    }

    /// Fingers moving up move the content up, as on a MacBook (unless inverted).
    private func scrollTouchpad(dx: Double, dy: Double, config: TouchpadConfig) {
        let direction = config.invertScroll == true ? -1.0 : 1.0
        let scale = Self.touchpadPointsPerUnit * (config.scrollSpeed ?? TouchpadConfig.defaultScrollSpeed) * direction
        let wantX = -dx * scale + touchpadScrollRemainder.x
        let wantY = dy * scale + touchpadScrollRemainder.y
        let sendX = wantX.rounded(.towardZero)
        let sendY = wantY.rounded(.towardZero)
        touchpadScrollRemainder = (wantX - sendX, wantY - sendY)
        guard sendX != 0 || sendY != 0 else { return }
        do { try mouseSimulator.scroll(dx: sendX, dy: sendY) }
        catch { logger.error("Touchpad scroll failed: \(error)") }
    }

    // MARK: - Private — Direction Key Management

    private func updateDirectionKeys(stickName: String, x: Double, y: Double, keys: (up: UInt16, down: UInt16, left: UInt16, right: UInt16)) {
        let threshold = Self.directionThreshold

        let wantUp    = y > threshold
        let wantDown  = y < -threshold
        let wantLeft  = x < -threshold
        let wantRight = x > threshold

        let currentlyHeld = sticks[stickName]?.heldKeys ?? []

        let desiredKeys: Set<UInt16> = {
            var set = Set<UInt16>()
            if wantUp    { set.insert(keys.up) }
            if wantDown  { set.insert(keys.down) }
            if wantLeft  { set.insert(keys.left) }
            if wantRight { set.insert(keys.right) }
            return set
        }()

        // Release keys no longer desired
        for code in currentlyHeld.subtracting(desiredKeys) {
            do { try keySimulator.releaseKey(code: code, flags: []) }
            catch { logger.error("Key release failed: \(error)") }
        }

        // Press newly desired keys
        for code in desiredKeys.subtracting(currentlyHeld) {
            do { try keySimulator.pressKey(code: code, flags: []) }
            catch { logger.error("Key press failed: \(error)") }
        }

        sticks[stickName]?.heldKeys = desiredKeys
    }

    private func releaseAllDirectionKeys() {
        for (stickName, stickState) in sticks {
            for code in stickState.heldKeys {
                do { try keySimulator.releaseKey(code: code, flags: []) }
                catch { logger.error("Key release failed: \(error)") }
            }
            sticks[stickName]?.heldKeys = []
        }
    }
}
