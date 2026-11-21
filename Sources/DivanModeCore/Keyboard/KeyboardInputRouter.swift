import Foundation

/// Sends controller input either to the mappings or, while it is open, to the on-screen
/// keyboard. Opening it releases everything the mappings hold, so no key, click or stick
/// movement keeps going underneath. `JoyMapService` owns one.
/// - Important: Main thread only.
public final class KeyboardInputRouter {
    public let keyboard: OnScreenKeyboardController
    private let mappingEngine: MappingEngine
    private let analogHandler: AnalogHandler?

    /// Digital buttons that are down, and the most recent one pressed: the button that
    /// asked for the keyboard, since the toggle comes from its binding.
    private var held: Set<String> = []
    private var lastPressed: String?

    public init(keyboard: OnScreenKeyboardController, mappingEngine: MappingEngine, analogHandler: AnalogHandler?) {
        self.keyboard = keyboard
        self.mappingEngine = mappingEngine
        self.analogHandler = analogHandler
        keyboard.onClose = { [weak self] in self?.releaseMappings() }
    }

    public var isKeyboardOpen: Bool { keyboard.isOpen }

    public func handleInput(elementName: String, value: Float, from controller: ControllerHandle) {
        if !elementName.hasSuffix("Axis") {
            if value > 0.1 {
                if held.insert(elementName).inserted { lastPressed = elementName }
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
        DispatchQueue.main.async { [weak self] in self?.toggle() }
    }

    func toggle() {
        if keyboard.isOpen {
            closeKeyboard()
        } else {
            releaseMappings()
            keyboard.open(opener: lastPressed, held: held)
        }
    }

    /// Pause, disconnect or stop: the keyboard goes away and the mappings start clean.
    public func closeKeyboard() {
        guard keyboard.isOpen else { return }
        keyboard.close()
        releaseMappings()
    }

    private func releaseMappings() {
        analogHandler?.releaseAllHeldInputs()
        mappingEngine.releaseAllHeldKeys()
    }
}
