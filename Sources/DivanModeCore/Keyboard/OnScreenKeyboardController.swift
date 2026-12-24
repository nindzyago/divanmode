#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Logging

/// Where the keyboard's text and keys go. `KeySimulator` posts them to the focused app.
public protocol KeyboardOutput: AnyObject {
    /// Types characters as they are, whatever keyboard layout macOS has selected.
    func typeText(_ text: String) throws
    func tapKey(code: UInt16, flags: CGEventFlags, holdMs: Int?) throws
}

/// Drives the on-screen keyboard from controller input while it is open.
/// - Important: Main thread only, like `MappingEngine`.
public final class OnScreenKeyboardController {
    /// Holding a direction, ⌫ or L1/R1 repeats after this delay, then at `repeatInterval`.
    public static let repeatDelay: TimeInterval = 0.4
    public static let repeatInterval: TimeInterval = 0.09
    /// How far the left stick must lean to move the highlight.
    public static let stickThreshold: Float = 0.5
    /// L2/R2 count as pressed above `triggerPress` and as released below `triggerRelease`.
    public static let triggerPress: Float = 0.5
    public static let triggerRelease: Float = 0.3

    public private(set) var keyboard: OnScreenKeyboard
    public private(set) var isOpen = false
    /// Every change of what the panel shows; nil when the keyboard closes.
    public var onChange: ((OnScreenKeyboard?) -> Void)?
    /// The user switched between Russian and English.
    public var onLanguageChanged: ((KeyboardLanguage) -> Void)?
    /// The keyboard closed itself (○, the ✕ key or the button that opened it).
    public var onClose: (() -> Void)?

    private let output: KeyboardOutput
    private let logger = Logger(label: "com.divanmode.keyboard")

    /// The button that opened the keyboard; pressing it again closes it.
    private var opener: String?
    /// Buttons that are down. Ones already down when the keyboard opened only clear on release.
    private var held: Set<String> = []
    private var stick: (x: Float, y: Float) = (0, 0)
    private var stickDirection: KeyboardDirection?
    private var repeatTimer: Timer?
    /// The element whose action repeats, and the action.
    private var repeating: (element: String, action: () -> Void)?

    public init(output: KeyboardOutput, language: KeyboardLanguage = .russian) {
        self.output = output
        self.keyboard = OnScreenKeyboard(language: language)
    }

    // MARK: - Open and close

    /// - Parameters:
    ///   - opener: the button that asked for the keyboard; pressing it again closes it.
    ///   - held: buttons already down, so their release does not count as a press.
    public func open(opener: String?, held: Set<String> = []) {
        guard !isOpen else { return }
        isOpen = true
        self.opener = opener
        self.held = held
        // Nothing typed last time shows again (it may have been a password).
        keyboard.startOver()
        stick = (0, 0)
        stickDirection = nil
        logger.info("On-screen keyboard opened")
        onChange?(keyboard)
    }

    public func close() {
        guard isOpen else { return }
        isOpen = false
        stopRepeat()
        held.removeAll()
        opener = nil
        logger.info("On-screen keyboard closed")
        onChange?(nil)
    }

    // MARK: - Input

    public func handleInput(elementName: String, value: Float) {
        guard isOpen else { return }

        switch elementName {
        case "Left Thumbstick X Axis":
            stick.x = value
            updateStick()
            return
        case "Left Thumbstick Y Axis":
            stick.y = value
            updateStick()
            return
        default:
            break
        }

        // Triggers are analog: a press crosses the middle, and only coming back below
        // `triggerRelease` ends it, so a squeeze hovering near the middle sends one Return.
        let down: Bool
        if elementName.hasSuffix("Trigger") {
            down = value > (held.contains(elementName) ? Self.triggerRelease : Self.triggerPress)
        } else {
            down = value > 0.1
        }
        if !down {
            held.remove(elementName)
            if repeating?.element == elementName { stopRepeat() }
            return
        }
        guard held.insert(elementName).inserted else { return }
        press(elementName)
    }

    private func press(_ element: String) {
        if element == opener {
            closeFromKeyboard()
            return
        }
        switch element {
        case "Direction Pad Up": repeatable(element) { [weak self] in self?.move(.up) }
        case "Direction Pad Down": repeatable(element) { [weak self] in self?.move(.down) }
        case "Direction Pad Left": repeatable(element) { [weak self] in self?.move(.left) }
        case "Direction Pad Right": repeatable(element) { [weak self] in self?.move(.right) }
        case "Button A":
            let command = keyboard.activate()
            changed()
            if let command { perform(command) }
        case "Button X": repeatable(element) { [weak self] in self?.edit { $0.backspace() } }
        case "Button Y": edit { $0.space() }
        case "Button B": closeFromKeyboard()
        case "Left Shoulder": repeatable(element) { [weak self] in self?.perform(.cursorLeft) }
        case "Right Shoulder": repeatable(element) { [weak self] in self?.perform(.cursorRight) }
        case "Left Trigger":
            keyboard.toggleShift()
            changed()
        case "Right Trigger": edit { $0.enter() }
        case "Left Thumbstick Button":
            switchLanguage()
        default:
            break // the right stick, touchpad and the rest do nothing while typing
        }
    }

    private func move(_ direction: KeyboardDirection) {
        keyboard.move(direction)
        changed()
    }

    private func edit(_ change: (inout OnScreenKeyboard) -> KeyboardCommand) {
        let command = change(&keyboard)
        changed()
        perform(command)
    }

    private func switchLanguage() {
        keyboard.toggleLanguage()
        changed()
        onLanguageChanged?(keyboard.language)
    }

    private func changed() {
        onChange?(keyboard)
    }

    private func closeFromKeyboard() {
        close()
        onClose?()
    }

    // MARK: - Left stick

    /// The stick moves the highlight like the D-pad: the axis leaning furthest past the
    /// threshold wins, and holding it repeats. GameController reports up as positive Y.
    private func updateStick() {
        let x = stick.x, y = stick.y
        var direction: KeyboardDirection?
        if max(abs(x), abs(y)) >= Self.stickThreshold {
            direction = abs(x) >= abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .up : .down)
        }
        guard direction != stickDirection else { return }
        stickDirection = direction
        if repeating?.element == "Left Thumbstick" { stopRepeat() }
        if let direction {
            repeatable("Left Thumbstick") { [weak self] in self?.move(direction) }
        }
    }

    // MARK: - Auto-repeat

    private func repeatable(_ element: String, _ action: @escaping () -> Void) {
        stopRepeat()
        action()
        repeating = (element, action)
        let timer = Timer(timeInterval: Self.repeatDelay, repeats: false) { [weak self] _ in
            self?.startFastRepeat()
        }
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    private func startFastRepeat() {
        guard repeating != nil else { return }
        fireRepeat()
        let timer = Timer(timeInterval: Self.repeatInterval, repeats: true) { [weak self] _ in
            self?.fireRepeat()
        }
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    /// One repeat of the held action. Internal so tests can step it without waiting.
    func fireRepeat() {
        repeating?.action()
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
        repeating = nil
    }

    // MARK: - Output

    private static let keyCodes: [KeyboardCommand: UInt16] = [
        .space: 49, .backspace: 51, .enter: 36, .cursorLeft: 123, .cursorRight: 124,
    ]

    private func perform(_ command: KeyboardCommand) {
        do {
            switch command {
            case .text(let text):
                try output.typeText(text)
            case .close:
                closeFromKeyboard()
            default:
                if let code = Self.keyCodes[command] {
                    try output.tapKey(code: code, flags: [], holdMs: nil)
                }
            }
        } catch {
            logger.error("On-screen keyboard could not send \(command): \(error)")
        }
    }
}

