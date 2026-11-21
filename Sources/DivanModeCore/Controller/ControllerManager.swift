import Foundation
import GameController
import Logging

/// Protocol for controller management, enabling testability.
public protocol ControllerManaging: AnyObject {
    var connectedControllers: [ControllerHandle] { get }
    var onControllerConnected: ((ControllerHandle) -> Void)? { get set }
    var onControllerDisconnected: ((ControllerHandle) -> Void)? { get set }
    var onInputChanged: ((ControllerHandle, String, Float) -> Void)? { get set }
    func startMonitoring()
    func stopMonitoring()
}

/// GameController allows only one `valueChangedHandler` per gamepad, so a second
/// ControllerManager (service, input monitor, test window) used to silently steal input
/// from the first. Every manager registers here and one installed handler fans out to all.
private enum GamepadInputFanout {
    typealias Handler = (GCExtendedGamepad, GCControllerElement) -> Void

    private static var handlers: [ObjectIdentifier: [UUID: Handler]] = [:]

    static func add(_ handler: @escaping Handler, token: UUID, for gamepad: GCExtendedGamepad) {
        handlers[ObjectIdentifier(gamepad), default: [:]][token] = handler
        gamepad.valueChangedHandler = { gamepad, element in
            guard let current = handlers[ObjectIdentifier(gamepad)] else { return }
            for handler in current.values { handler(gamepad, element) }
        }
        // Finger movement on the touchpad never reaches the gamepad's handler (only its
        // click does), so listen to the touch surfaces themselves.
        for touchpad in touchSurfaces(of: gamepad) {
            touchpad.valueChangedHandler = { [weak gamepad] touchpad, _, _ in
                guard let gamepad, let current = handlers[ObjectIdentifier(gamepad)] else { return }
                for handler in current.values { handler(gamepad, touchpad) }
            }
        }
    }

    private static func touchSurfaces(of gamepad: GCExtendedGamepad) -> [GCControllerDirectionPad] {
        if let dualSense = gamepad as? GCDualSenseGamepad {
            return [dualSense.touchpadPrimary, dualSense.touchpadSecondary]
        }
        if let dualShock = gamepad as? GCDualShockGamepad {
            return [dualShock.touchpadPrimary, dualShock.touchpadSecondary]
        }
        return []
    }

    static func remove(token: UUID) {
        for key in handlers.keys { handlers[key]?[token] = nil }
    }

    static func remove(token: UUID, for gamepad: GCExtendedGamepad) {
        handlers[ObjectIdentifier(gamepad)]?[token] = nil
    }
}

/// Manages game controller lifecycle and input events using Apple's GameController framework.
public final class ControllerManager: ControllerManaging {
    public private(set) var connectedControllers: [ControllerHandle] = []
    public var onControllerConnected: ((ControllerHandle) -> Void)?
    public var onControllerDisconnected: ((ControllerHandle) -> Void)?
    /// Called when any input changes. Parameters: controller handle, element name, value (0-1 for buttons/triggers, -1 to 1 for axes).
    public var onInputChanged: ((ControllerHandle, String, Float) -> Void)?

    private let logger = Logger(label: "com.divanmode.controller")
    private var connectObserver: Any?
    private var disconnectObserver: Any?
    private let enableBackgroundMonitoring: Bool
    private let fanoutToken = UUID()

    public init(enableBackgroundMonitoring: Bool = true) {
        self.enableBackgroundMonitoring = enableBackgroundMonitoring
    }

    deinit {
        GamepadInputFanout.remove(token: fanoutToken)
    }

    public func startMonitoring() {
        guard connectObserver == nil, disconnectObserver == nil else {
            logger.debug("Controller monitoring already active")
            return
        }

        connectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let controller = notification.object as? GCController else { return }
            self?.controllerConnected(controller)
        }

        disconnectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let controller = notification.object as? GCController else { return }
            self?.controllerDisconnected(controller)
        }

        FullReportEnabler.start()

        // Handle controllers already connected at launch
        for controller in GCController.controllers() {
            controllerConnected(controller)
        }

        logger.info("Controller monitoring started (\(GCController.controllers().count) connected)")
    }

    public func stopMonitoring() {
        if let observer = connectObserver {
            NotificationCenter.default.removeObserver(observer)
            connectObserver = nil
        }
        if let observer = disconnectObserver {
            NotificationCenter.default.removeObserver(observer)
            disconnectObserver = nil
        }
        connectedControllers.removeAll()
        GamepadInputFanout.remove(token: fanoutToken)
        logger.info("Controller monitoring stopped")
    }

    // MARK: - Private

    private func controllerConnected(_ controller: GCController) {
        guard !connectedControllers.contains(where: { $0.controller === controller }) else {
            logger.debug("Ignoring duplicate controller connect event")
            return
        }

        // Enable background event monitoring immediately
        GCController.shouldMonitorBackgroundEvents = true

        let handle = ControllerHandle(controller: controller)
        connectedControllers.append(handle)
        configureInputHandlers(for: handle)

        logger.info("Controller connected: \(handle.vendorName) (\(handle.controllerType.rawValue), \(handle.availableElements.count) elements)")
        onControllerConnected?(handle)
    }

    private func controllerDisconnected(_ controller: GCController) {
        guard let index = connectedControllers.firstIndex(where: { $0.controller === controller }) else {
            return
        }

        let handle = connectedControllers.remove(at: index)
        if let gamepad = controller.extendedGamepad {
            GamepadInputFanout.remove(token: fanoutToken, for: gamepad)
        }
        logger.info("Controller disconnected: \(handle.vendorName)")
        onControllerDisconnected?(handle)
    }

    private func configureInputHandlers(for handle: ControllerHandle) {
        guard let gamepad = handle.controller?.extendedGamepad else {
            logger.warning("Controller \(handle.vendorName) has no extended gamepad profile")
            return
        }

        // Build reverse lookup dictionary once — O(n) setup, O(1) per input event
        var elementNameTable: [ObjectIdentifier: String] = [:]
        if let profile = handle.controller?.physicalInputProfile {
            for (name, element) in profile.elements {
                elementNameTable[ObjectIdentifier(element)] = name
            }
        }

        // Master handler: fires on ANY input change
        GamepadInputFanout.add({ [weak self, weak handle] (gamepad, element) in
            guard let self, let handle else { return }

            guard let name = elementNameTable[ObjectIdentifier(element)] else { return }

            let value: Float
            if let button = element as? GCControllerButtonInput {
                value = button.value
            } else if let axis = element as? GCControllerAxisInput {
                value = axis.value
            } else if let dpad = element as? GCDeviceDirectionPad {
                self.reportDpadInput(handle: handle, name: name, dpad: dpad)
                return
            } else {
                value = 0
            }
            self.onInputChanged?(handle, name, value)
        }, token: fanoutToken, for: gamepad)
    }

    private func reportDpadInput(handle: ControllerHandle, name: String, dpad: GCDeviceDirectionPad) {
        // Report directional buttons (for digital bindings)
        onInputChanged?(handle, "\(name) Up", dpad.up.value)
        onInputChanged?(handle, "\(name) Down", dpad.down.value)
        onInputChanged?(handle, "\(name) Left", dpad.left.value)
        onInputChanged?(handle, "\(name) Right", dpad.right.value)

        // Report raw axes (for analog stick processing)
        onInputChanged?(handle, "\(name) X Axis", dpad.xAxis.value)
        onInputChanged?(handle, "\(name) Y Axis", dpad.yAxis.value)
    }
}
