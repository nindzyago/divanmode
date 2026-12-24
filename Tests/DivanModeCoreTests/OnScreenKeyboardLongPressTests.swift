import XCTest
@testable import DivanModeCore

/// The keyboard on a long press of the touchpad (the TV profile's setup).
final class OnScreenKeyboardLongPressTests: XCTestCase {
    func testTouchpadLongPressOpensAndAPressCloses() {
        let keys = MockKeySimulator()
        let mouse = RecordingMouseSimulator()
        let output = MockKeyboardOutput()
        let dispatcher = ActionDispatcher(keySimulator: keys, mouseSimulator: mouse)
        let engine = MappingEngine(actionDispatcher: dispatcher)
        engine.setProfile(Profile(name: "tv", bindings: [
            BindingConfig(input: .single("Touchpad Button"), action: .mouseClick(.init(button: .left)),
                          longPressAction: .system(.onScreenKeyboard)),
        ]))
        let router = KeyboardInputRouter(keyboard: OnScreenKeyboardController(output: output), mappingEngine: engine, analogHandler: nil)
        dispatcher.onKeyboardToggle = { [weak router] in router?.requestToggle() }
        let handle = ControllerHandle(vendorName: "Test Controller", controllerType: .generic)
        func send(_ element: String, _ value: Float) { router.handleInput(elementName: element, value: value, from: handle) }
        func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

        // A short press still clicks
        send("Touchpad Button", 1); wait(0.1); send("Touchpad Button", 0)
        XCTAssertEqual(mouse.events.count, 2)
        XCTAssertFalse(router.isKeyboardOpen)

        // Holding it opens the keyboard, without a click
        send("Touchpad Button", 1)
        wait(Double(MappingEngine.longPressMs) / 1000 + 0.15)
        XCTAssertTrue(router.isKeyboardOpen)
        send("Touchpad Button", 0)
        XCTAssertEqual(mouse.events.count, 2)

        // A press on the touchpad closes it; the release does not click
        send("Touchpad Button", 1)
        XCTAssertFalse(router.isKeyboardOpen)
        send("Touchpad Button", 0)
        XCTAssertEqual(mouse.events.count, 2)
        XCTAssertEqual(output.events, [])
        router.closeKeyboard()
    }
}
