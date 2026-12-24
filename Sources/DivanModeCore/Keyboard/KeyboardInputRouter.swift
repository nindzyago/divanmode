import Foundation

/// Sends controller input either to the mappings or, while it is open, to the on-screen
/// keyboard. Opening it releases everything the mappings hold, so no key, click or stick
/// movement keeps going underneath. `JoyMapService` owns one.
/// - Important: Main thread only.
public final class KeyboardInputRouter {
    public let keyboard: OnScreenKeyboardController
    private let mappingEngine: MappingEngine
    private let analogHandler: AnalogHandler?

    /// Physical buttons that are down. When the keyboard opens with exactly one of them held,
    /// that button asked for it (a press or a long press) and pressing it again closes the
    /// keyboard; with none (a touchpad gesture, a macro, an on-release binding) or several
    /// (a chord) only ○ and the «скрыть» key close it.
    private var held: Set<String> = []
    /// A toggle is waiting for the next pass of the main queue; a pause or stop cancels it.
    private var pendingToggle = false
    /// Buttons held when the keyboard opened: layer activators among them were let go while
    /// typing (or still are), and the engine never saw it.
    private var heldAtOpen: Set<String> = []

    public init(keyboard: OnScreenKeyboardController, mappingEngine: MappingEngine, analogHandler: AnalogHandler?) {
        self.keyboard = keyboard
        self.mappingEngine = mappingEngine
        self.analogHandler = analogHandler
        keyboard.onClose = { [weak self] in self?.releaseMappings() }
    }

    public var isKeyboardOpen: Bool { keyboard.isOpen }

    public func handleInput(elementName: String, value: Float, from controller: ControllerHandle) {
        if Self.isPhysicalButton(elementName) {
            if Self.isDown(elementName, value, wasDown: held.contains(elementName)) {
                held.insert(elementName)
            } else {
                held.remove(elementName)
            }
        }
        if keyboard.isOpen {
            keyboard.handleInput(elementName: elementName, value: value)
        } else {
            mappingEngine.handleInput(elementName: elementName, value: value, from: controller)
        }
    }

    /// The "on-screen keyboard" action. It arrives from inside the mapping engine while it is
    /// still handling the press, so the switch waits for the next pass of the main queue:
    /// releasing the engine's held keys first would leave the button marked as held.
    public func requestToggle() {
        pendingToggle = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingToggle else { return }
            self.pendingToggle = false
            self.toggle()
        }
    }

    func toggle() {
        if keyboard.isOpen {
            closeKeyboard()
        } else {
            releaseMappings()
            heldAtOpen = held
            keyboard.open(opener: held.count == 1 ? held.first : nil, held: held)
        }
    }

    /// The keyboard goes away and the mappings start clean; a toggle still waiting is dropped.
    /// - Parameter forgetHeld: after a pause or disconnect, whose button releases never
    ///   arrived here.
    public func closeKeyboard(forgetHeld: Bool = false) {
        pendingToggle = false
        if forgetHeld { held.removeAll() }
        guard keyboard.isOpen else { return }
        keyboard.close()
        releaseMappings()
    }

    private func releaseMappings() {
        analogHandler?.releaseAllHeldInputs()
        mappingEngine.releaseAllHeldKeys()
        // A layer activator let go while typing: its release never reached the engine.
        // One still held hands its release to the engine as usual.
        mappingEngine.releaseHeldLayers(activatedBy: heldAtOpen.subtracting(held))
        heldAtOpen = []
    }

    /// A light touch on L2/R2 is not a press: triggers count from the middle, with the same
    /// 0.5 / 0.3 hysteresis the keyboard uses.
    static func isDown(_ element: String, _ value: Float, wasDown: Bool) -> Bool {
        guard element.hasSuffix("Trigger") else { return value > 0.1 }
        return value > (wasDown ? OnScreenKeyboardController.triggerRelease : OnScreenKeyboardController.triggerPress)
    }

    /// Sticks and touchpad surfaces are also reported as Up/Down/Left/Right "buttons";
    /// only the D-pad's are real buttons.
    static func isPhysicalButton(_ element: String) -> Bool {
        if element.hasSuffix("Axis") { return false }
        for direction in [" Up", " Down", " Left", " Right"] where element.hasSuffix(direction) {
            return element.hasPrefix("Direction Pad")
        }
        return true
    }
}
