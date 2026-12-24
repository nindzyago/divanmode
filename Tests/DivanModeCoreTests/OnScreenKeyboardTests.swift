import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import DivanModeCore

final class MockKeyboardOutput: KeyboardOutput {
    enum Event: Equatable {
        case text(String)
        case key(UInt16)
    }

    var events: [Event] = []

    func typeText(_ text: String) throws {
        events.append(.text(text))
    }

    func tapKey(code: UInt16, flags: CGEventFlags, holdMs: Int?) throws {
        events.append(.key(code))
    }
}

/// The keyboard model: grid, highlight, Shift, languages, echo.
final class OnScreenKeyboardTests: XCTestCase {
    func testStartsOnFirstLetterOfRussianGrid() {
        let keyboard = OnScreenKeyboard()
        XCTAssertEqual(keyboard.selectedKey, .character("й"))
    }

    func testLeftFromFirstKeyWrapsToLastKeyOfRow() {
        var keyboard = OnScreenKeyboard()
        keyboard.move(.left)
        XCTAssertEqual(keyboard.selectedKey, .character("ъ"))
        keyboard.move(.right)
        XCTAssertEqual(keyboard.selectedKey, .character("й"))
    }

    func testUpFromTopRowWrapsToBottomRow() {
        var keyboard = OnScreenKeyboard()
        keyboard.move(.up)   // digits
        XCTAssertEqual(keyboard.selectedKey, .character("1"))
        keyboard.move(.up)   // wraps to the function row
        XCTAssertEqual(keyboard.selectedKey, .shift)
    }

    func testDownLandsOnKeyUnderTheMiddle() {
        var keyboard = OnScreenKeyboard()
        for _ in 0..<6 { keyboard.move(.right) } // г, the middle of the row
        XCTAssertEqual(keyboard.selectedKey, .character("г"))
        keyboard.move(.down)
        keyboard.move(.down)
        keyboard.move(.down) // function row: the wide space bar sits under the middle
        XCTAssertEqual(keyboard.selectedKey, .space)
    }

    func testEveryKeyIsReachableAndMovesAreReversible() {
        for language in KeyboardLanguage.allCases {
            var keyboard = OnScreenKeyboard(language: language)
            for _ in 0..<100 {
                let before = (keyboard.row, keyboard.column)
                keyboard.move(.right)
                keyboard.move(.left)
                XCTAssertTrue(before == (keyboard.row, keyboard.column))
                keyboard.move(.down)
                XCTAssertTrue(keyboard.row < keyboard.rows.count)
                XCTAssertTrue(keyboard.column < keyboard.rows[keyboard.row].count)
                keyboard.move(.right)
            }
        }
    }

    func testActivateTypesLetterAndEchoesIt() {
        var keyboard = OnScreenKeyboard()
        XCTAssertEqual(keyboard.activate(), .text("й"))
        XCTAssertEqual(keyboard.echo, "й")
    }

    func testShiftIsOneShot() {
        var keyboard = OnScreenKeyboard()
        keyboard.toggleShift()
        XCTAssertEqual(keyboard.activate(), .text("Й"))
        XCTAssertFalse(keyboard.shift)
        XCTAssertEqual(keyboard.activate(), .text("й"))
    }

    func testBackspaceTrimsEchoAndIsSafeWhenEmpty() {
        var keyboard = OnScreenKeyboard()
        XCTAssertEqual(keyboard.backspace(), .backspace)
        _ = keyboard.activate()
        _ = keyboard.space()
        XCTAssertEqual(keyboard.echo, "й ")
        _ = keyboard.backspace()
        XCTAssertEqual(keyboard.echo, "й")
    }

    func testEnterClearsEcho() {
        var keyboard = OnScreenKeyboard()
        _ = keyboard.activate()
        XCTAssertEqual(keyboard.enter(), .enter)
        XCTAssertEqual(keyboard.echo, "")
    }

    func testEchoKeepsOnlyTheLastCharacters() {
        var keyboard = OnScreenKeyboard()
        for _ in 0..<(OnScreenKeyboard.echoLength + 10) { _ = keyboard.activate() }
        XCTAssertEqual(keyboard.echo.count, OnScreenKeyboard.echoLength)
    }

    func testLanguageSwitchKeepsHighlightOnAKey() {
        var keyboard = OnScreenKeyboard()
        for _ in 0..<11 { keyboard.move(.right) } // ъ, the 12th key; English row has 10
        keyboard.toggleLanguage()
        XCTAssertEqual(keyboard.language, .english)
        XCTAssertEqual(keyboard.selectedKey, .character("p"))
        XCTAssertEqual(keyboard.activate(), .text("p"))
    }

    func testSymbolsModeAndBack() {
        var keyboard = OnScreenKeyboard()
        keyboard.toggleSymbols()
        XCTAssertEqual(keyboard.selectedKey, .character("-"))
        keyboard.toggleSymbols()
        XCTAssertEqual(keyboard.selectedKey, .character("й"))
    }

    func testFunctionKeysThroughActivate() {
        var keyboard = OnScreenKeyboard()
        keyboard.move(.down); keyboard.move(.down); keyboard.move(.down) // shift
        XCTAssertEqual(keyboard.selectedKey, .shift)
        XCTAssertNil(keyboard.activate())
        XCTAssertTrue(keyboard.shift)
        keyboard.move(.right); keyboard.move(.right) // language
        XCTAssertNil(keyboard.activate())
        XCTAssertEqual(keyboard.language, .english)
        keyboard.move(.right); keyboard.move(.right) // close
        XCTAssertEqual(keyboard.activate(), .close)
    }
}

/// Controller buttons while the keyboard is open.
final class OnScreenKeyboardControllerTests: XCTestCase {
    var output: MockKeyboardOutput!
    var controller: OnScreenKeyboardController!

    override func setUp() {
        output = MockKeyboardOutput()
        controller = OnScreenKeyboardController(output: output)
        controller.open(opener: "Right Thumbstick Button")
    }

    override func tearDown() {
        controller.close()
    }

    private func tap(_ element: String) {
        controller.handleInput(elementName: element, value: 1)
        controller.handleInput(elementName: element, value: 0)
    }

    func testTypingPrivetHi() {
        // п р и в е т: walk the grid with the D-pad like a person would
        func type(_ letter: String) {
            for row in 0..<controller.keyboard.rows.count {
                for column in 0..<controller.keyboard.rows[row].count
                where controller.keyboard.rows[row][column].key == .character(letter) {
                    while controller.keyboard.row != row { tap("Direction Pad Down") }
                    while controller.keyboard.column != column { tap("Direction Pad Right") }
                    tap("Button A")
                    return
                }
            }
            XCTFail("no key \(letter)")
        }
        "привет".forEach { type(String($0)) }
        tap("Button Y")
        tap("Left Thumbstick Button") // English
        "hi".forEach { type(String($0)) }
        let typed = output.events.compactMap { event -> String? in
            switch event {
            case .text(let text): return text
            case .key(49): return " "
            default: return nil
            }
        }.joined()
        XCTAssertEqual(typed, "привет hi")
        XCTAssertEqual(controller.keyboard.echo, "привет hi")
    }

    func testButtonsSendTheirKeys() {
        tap("Button X")
        tap("Right Trigger")
        tap("Left Shoulder")
        tap("Right Shoulder")
        XCTAssertEqual(output.events, [.key(51), .key(36), .key(123), .key(124)])
    }

    func testTriggerCountsOnlyPastTheMiddle() {
        controller.handleInput(elementName: "Left Trigger", value: 0.3)
        XCTAssertFalse(controller.keyboard.shift)
        controller.handleInput(elementName: "Left Trigger", value: 0.8)
        controller.handleInput(elementName: "Left Trigger", value: 0.9) // still the same press
        XCTAssertTrue(controller.keyboard.shift)
    }

    func testCircleAndOpenerClose() {
        var closes = 0
        controller.onClose = { closes += 1 }
        tap("Button B")
        XCTAssertFalse(controller.isOpen)
        controller.open(opener: "Right Thumbstick Button")
        tap("Right Thumbstick Button")
        XCTAssertFalse(controller.isOpen)
        XCTAssertEqual(closes, 2)
    }

    func testButtonHeldAtOpenDoesNotPressOnRelease() {
        controller.close()
        controller.open(opener: "Right Thumbstick Button", held: ["Button A", "Right Thumbstick Button"])
        controller.handleInput(elementName: "Button A", value: 0)
        controller.handleInput(elementName: "Right Thumbstick Button", value: 0)
        XCTAssertTrue(controller.isOpen)
        XCTAssertEqual(output.events, [])
        tap("Button A")
        XCTAssertEqual(output.events, [.text("й")])
    }

    func testLeftStickMovesHighlightWithThreshold() {
        controller.handleInput(elementName: "Left Thumbstick X Axis", value: 0.3)
        XCTAssertEqual(controller.keyboard.column, 0)
        controller.handleInput(elementName: "Left Thumbstick X Axis", value: 0.8)
        XCTAssertEqual(controller.keyboard.column, 1)
        controller.handleInput(elementName: "Left Thumbstick X Axis", value: 0.9) // same lean
        XCTAssertEqual(controller.keyboard.column, 1)
        controller.handleInput(elementName: "Left Thumbstick X Axis", value: 0)
        controller.handleInput(elementName: "Left Thumbstick Y Axis", value: 0.9) // up
        XCTAssertEqual(controller.keyboard.row, 0)
    }

    func testHeldDirectionRepeatsAndStopsOnRelease() {
        controller.handleInput(elementName: "Direction Pad Right", value: 1)
        controller.fireRepeat()
        controller.fireRepeat()
        XCTAssertEqual(controller.keyboard.column, 3)
        controller.handleInput(elementName: "Direction Pad Right", value: 0)
        controller.fireRepeat()
        XCTAssertEqual(controller.keyboard.column, 3)
    }

    func testOtherInputIsIgnored() {
        tap("Right Thumbstick X Axis")
        tap("Touchpad Button")
        tap("Button Menu")
        XCTAssertEqual(output.events, [])
        XCTAssertTrue(controller.isOpen)
    }

    func testClosedKeyboardIgnoresInput() {
        controller.close()
        tap("Button A")
        XCTAssertEqual(output.events, [])
    }

    func testTriggerHoveringNearTheMiddleSendsOneReturn() {
        for value: Float in [0.55, 0.45, 0.52, 0.48, 0.6, 0.4, 0.51] {
            controller.handleInput(elementName: "Right Trigger", value: value)
        }
        XCTAssertEqual(output.events, [.key(36)])
        controller.handleInput(elementName: "Right Trigger", value: 0.1)
        controller.handleInput(elementName: "Right Trigger", value: 0.7)
        XCTAssertEqual(output.events, [.key(36), .key(36)])
    }

    func testReopenStartsWithEmptyEchoAndNoShift() {
        tap("Button A")
        tap("Left Trigger")
        XCTAssertEqual(controller.keyboard.echo, "й")
        controller.close()
        controller.open(opener: nil)
        XCTAssertEqual(controller.keyboard.echo, "")
        XCTAssertFalse(controller.keyboard.shift)
    }

    func testLanguageChangeIsReported() {
        var languages: [KeyboardLanguage] = []
        controller.onLanguageChanged = { languages.append($0) }
        tap("Left Thumbstick Button")
        XCTAssertEqual(languages, [.english])
    }
}

final class RecordingMouseSimulator: MouseSimulating {
    var events: [(ActionConfig.MouseClickAction.MouseButton, Bool)] = []
    func moveMouse(dx: Double, dy: Double) throws {}
    func click(button: ActionConfig.MouseClickAction.MouseButton, down: Bool) throws {
        events.append((button, down))
    }
    func scroll(dx: Double, dy: Double) throws {}
}

/// Mappings versus keyboard: who gets the controller, and nothing stays held.
final class KeyboardInputRouterTests: XCTestCase {
    var keys: MockKeySimulator!
    var mouse: RecordingMouseSimulator!
    var output: MockKeyboardOutput!
    var router: KeyboardInputRouter!
    let handle = ControllerHandle(vendorName: "Test Controller", controllerType: .generic)

    override func setUp() {
        keys = MockKeySimulator()
        mouse = RecordingMouseSimulator()
        output = MockKeyboardOutput()
        let dispatcher = ActionDispatcher(keySimulator: keys, mouseSimulator: mouse)
        let engine = MappingEngine(actionDispatcher: dispatcher)
        engine.setProfile(Profile(name: "test", bindings: [
            BindingConfig(input: .single("Button A"), action: .mouseClick(.init(button: .left))),
            BindingConfig(input: .single("Right Thumbstick Button"), action: .system(.onScreenKeyboard)),
        ]))
        router = KeyboardInputRouter(
            keyboard: OnScreenKeyboardController(output: output),
            mappingEngine: engine,
            analogHandler: nil
        )
        dispatcher.onKeyboardToggle = { [weak router] in router?.requestToggle() }
    }

    override func tearDown() {
        router.closeKeyboard()
    }

    private func send(_ element: String, _ value: Float) {
        router.handleInput(elementName: element, value: value, from: handle)
    }

    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }

    func testOpenCaptureCloseAndReopenWithTheSameButton() {
        send("Right Thumbstick Button", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)

        // While open, ✕ types instead of clicking
        send("Button A", 1); send("Button A", 0)
        XCTAssertEqual(mouse.events.count, 0)
        XCTAssertEqual(output.events, [.text("й")])

        // The same button closes it
        send("Right Thumbstick Button", 1)
        XCTAssertFalse(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)

        // ✕ clicks again
        send("Button A", 1); send("Button A", 0)
        XCTAssertEqual(mouse.events.count, 2)

        // ...and the button opens it again: the mappings did not keep it marked as held
        send("Right Thumbstick Button", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
    }

    func testOpeningReleasesAHeldClick() {
        send("Button A", 1)
        XCTAssertEqual(mouse.events.count, 1) // left button down
        router.toggle()
        XCTAssertTrue(router.isKeyboardOpen)
        XCTAssertEqual(mouse.events.count, 2) // and up again
        send("Button A", 0) // the release belongs to the press before the keyboard
        XCTAssertEqual(output.events, [])
    }

    func testClosingFromKeyboardHandsBackToMappings() {
        router.toggle()
        send("Button B", 1)
        XCTAssertFalse(router.isKeyboardOpen)
        send("Button B", 0)
        send("Button A", 1)
        XCTAssertEqual(mouse.events.count, 1)
    }

    /// Sticks are also reported as Up/Down/Left/Right "buttons"; a nudge between the R3 press
    /// and the toggle must not become the button that closes the keyboard.
    func testStickNudgeDoesNotBecomeTheOpener() {
        send("Right Thumbstick Button", 1)
        send("Right Thumbstick Up", 0.6)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)
        send("Right Thumbstick Up", 0)
        send("Right Thumbstick Up", 0.6)
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 1)
        XCTAssertFalse(router.isKeyboardOpen)
    }

    /// A chord opener: neither button closes it alone; R1 still moves the cursor.
    func testChordOpenerLeavesItsButtonsAlone() {
        let dispatcher = ActionDispatcher(keySimulator: keys, mouseSimulator: mouse)
        let engine = MappingEngine(actionDispatcher: dispatcher)
        engine.setProfile(Profile(name: "chord", bindings: [
            BindingConfig(input: .chord(["Left Shoulder", "Right Shoulder"]), action: .system(.onScreenKeyboard)),
        ]))
        router = KeyboardInputRouter(keyboard: OnScreenKeyboardController(output: output), mappingEngine: engine, analogHandler: nil)
        dispatcher.onKeyboardToggle = { [weak router] in router?.requestToggle() }

        send("Left Shoulder", 1)
        send("Right Shoulder", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Left Shoulder", 0)
        send("Right Shoulder", 0)
        send("Right Shoulder", 1); send("Right Shoulder", 0)
        XCTAssertTrue(router.isKeyboardOpen)
        XCTAssertEqual(output.events, [.key(124)])
        send("Button B", 1)
        XCTAssertFalse(router.isKeyboardOpen)
    }

    /// Hold L1 (a layer), open the keyboard from the layer, let go of L1 while typing:
    /// after closing, ✕ is a click again, not the layer's key.
    func testHeldLayerIsReleasedWithTheKeyboard() {
        let dispatcher = ActionDispatcher(keySimulator: keys, mouseSimulator: mouse)
        let engine = MappingEngine(actionDispatcher: dispatcher)
        engine.setProfile(Profile(
            name: "layered",
            bindings: [BindingConfig(input: .single("Button A"), action: .mouseClick(.init(button: .left)))],
            layers: [LayerConfig(name: "fn", activator: .single("Left Shoulder"), bindings: [
                BindingConfig(input: .single("Button A"), action: .keyPress(.init(keyCode: 7, key: "X"))),
                BindingConfig(input: .single("Right Thumbstick Button"), action: .system(.onScreenKeyboard)),
            ])]
        ))
        router = KeyboardInputRouter(keyboard: OnScreenKeyboardController(output: output), mappingEngine: engine, analogHandler: nil)
        dispatcher.onKeyboardToggle = { [weak router] in router?.requestToggle() }

        send("Left Shoulder", 1)
        send("Right Thumbstick Button", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)
        send("Left Shoulder", 0)
        send("Button B", 1); send("Button B", 0)
        XCTAssertFalse(router.isKeyboardOpen)
        send("Button A", 1)
        XCTAssertEqual(mouse.events.count, 1)
        XCTAssertFalse(keys.events.contains(.press(7, 0)))
    }

    /// A layer switched on by a layer-toggle action is not held by anyone: it stays on.
    func testToggledLayerSurvivesTheKeyboard() {
        let dispatcher = ActionDispatcher(keySimulator: keys, mouseSimulator: mouse)
        let engine = MappingEngine(actionDispatcher: dispatcher)
        engine.setProfile(Profile(
            name: "toggled",
            bindings: [
                BindingConfig(input: .single("Button A"), action: .mouseClick(.init(button: .left))),
                BindingConfig(input: .single("Button Y"), action: .layerToggle("fn")),
                BindingConfig(input: .single("Right Thumbstick Button"), action: .system(.onScreenKeyboard)),
            ],
            layers: [LayerConfig(name: "fn", activator: .single("Left Shoulder"), bindings: [
                BindingConfig(input: .single("Button A"), action: .keyPress(.init(keyCode: 7, key: "X"))),
            ])]
        ))
        router = KeyboardInputRouter(keyboard: OnScreenKeyboardController(output: output), mappingEngine: engine, analogHandler: nil)
        dispatcher.onKeyboardToggle = { [weak router] in router?.requestToggle() }

        send("Button Y", 1); send("Button Y", 0)
        send("Right Thumbstick Button", 1)
        settle()
        send("Right Thumbstick Button", 0)
        send("Button B", 1); send("Button B", 0)
        XCTAssertFalse(router.isKeyboardOpen)
        send("Button A", 1)
        XCTAssertTrue(keys.events.contains(.press(7, 0)))
        XCTAssertEqual(mouse.events.count, 0)
    }

    /// A finger resting lightly on L2 does not count as a second held button.
    func testLightTriggerTouchDoesNotHideTheOpener() {
        send("Left Trigger", 0.15)
        send("Right Thumbstick Button", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)
        send("Right Thumbstick Button", 1)
        XCTAssertFalse(router.isKeyboardOpen)
    }

    /// R3 and Home in the same pass: the pause wins, the keyboard does not open.
    func testPauseCancelsAWaitingToggle() {
        send("Right Thumbstick Button", 1)
        router.closeKeyboard(forgetHeld: true)
        settle()
        XCTAssertFalse(router.isKeyboardOpen)
    }

    func testButtonReleasedDuringPauseIsForgotten() {
        send("Button X", 1)                 // held when the pause starts
        router.closeKeyboard(forgetHeld: true)
        // its release is swallowed by the pause; then R3 opens the keyboard
        send("Right Thumbstick Button", 1)
        settle()
        XCTAssertTrue(router.isKeyboardOpen)
        send("Right Thumbstick Button", 0)
        send("Right Thumbstick Button", 1)  // R3 alone was held: it closes
        XCTAssertFalse(router.isKeyboardOpen)
    }

    func testPhysicalButtons() {
        XCTAssertTrue(KeyboardInputRouter.isPhysicalButton("Direction Pad Up"))
        XCTAssertTrue(KeyboardInputRouter.isPhysicalButton("Right Thumbstick Button"))
        XCTAssertTrue(KeyboardInputRouter.isPhysicalButton("Left Trigger"))
        XCTAssertFalse(KeyboardInputRouter.isPhysicalButton("Right Thumbstick Up"))
        XCTAssertFalse(KeyboardInputRouter.isPhysicalButton("Left Thumbstick X Axis"))
    }
}

/// The profile and config formats only grow.
final class OnScreenKeyboardCodingTests: XCTestCase {
    func testActionRoundTrip() throws {
        let action = ActionConfig.system(.onScreenKeyboard)
        let data = try JSONEncoder().encode(action)
        XCTAssertEqual(String(data: data, encoding: .utf8)?.contains("onScreenKeyboard"), true)
        XCTAssertEqual(try JSONDecoder().decode(ActionConfig.self, from: data), action)
    }

    func testOldConfigWithoutKeyboardStillLoads() throws {
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(GlobalConfig())) as! [String: Any]
        old.removeValue(forKey: "keyboard")
        let config = try JSONDecoder().decode(GlobalConfig.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(config.keyboard)
    }

    func testKeyboardConfigRoundTrip() throws {
        var config = GlobalConfig()
        config.keyboard = KeyboardConfig(lastLayout: .english)
        let decoded = try JSONDecoder().decode(GlobalConfig.self, from: JSONEncoder().encode(config))
        XCTAssertEqual(decoded.keyboard?.lastLayout, .english)
    }
}

final class KeyboardKeyCodesTests: XCTestCase {
    func testLettersMapToTheirPhysicalKeys() {
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "q")?.code, 12)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "й")?.code, 12)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "ё")?.code, 50)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "ю")?.code, 47)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "1")?.code, 18)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "1")?.shift, false)
    }

    func testCapitalsCarryShift() {
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "Й")?.code, 12)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "Й")?.shift, true)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "A")?.shift, true)
    }

    func testCharactersWithoutAKeyStillType() {
        XCTAssertNil(KeyboardKeyCodes.physicalKey(for: "₽"))
    }

    func testShiftedPunctuationUsesItsUSKey() {
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "?")?.code, 44)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "?")?.shift, true)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "!")?.code, 18)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "\"")?.code, 39)
        XCTAssertEqual(KeyboardKeyCodes.physicalKey(for: "|")?.code, 42)
    }

    func testEveryGridCharacterIsHandled() {
        for language in KeyboardLanguage.allCases {
            for symbols in [false, true] {
                for row in KeyboardLayouts.rows(language: language, symbols: symbols) {
                    for cell in row {
                        if case .character(let text) = cell.key, text != "₽" {
                            XCTAssertNotNil(KeyboardKeyCodes.physicalKey(for: Character(text)), text)
                        }
                    }
                }
            }
        }
    }
}
