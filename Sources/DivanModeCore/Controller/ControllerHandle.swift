import Foundation
#if canImport(GameController)
import GameController
#endif

/// One connected gamepad. On macOS it wraps a GCController, which can be recreated on
/// reconnect; this provides stable tracking.
public final class ControllerHandle: Identifiable, Hashable {
    public let id: UUID
    public let vendorName: String
    public let productCategory: String
    public let controllerType: ControllerType

    /// The file from Controllers/ that describes this gamepad, if there is one.
    public let definition: ControllerDefinition?
    public private(set) var availableElements: [String]

    /// What the app shows: the name from the gamepad's file, or what the gamepad calls itself.
    public var displayName: String { definition?.name ?? vendorName }

    /// For platforms without the GameController framework, and for tests.
    public init(vendorName: String, productCategory: String = "", controllerType: ControllerType = .generic,
                availableElements: [String] = [], definitions: [ControllerDefinition] = []) {
        self.id = UUID()
        self.vendorName = vendorName
        self.productCategory = productCategory
        self.definition = ControllerCatalog.find(vendorName: vendorName, category: productCategory, in: definitions)
        self.controllerType = definition?.family ?? controllerType
        self.availableElements = availableElements
    }

    #if canImport(GameController)
    public private(set) weak var controller: GCController?

    public init(controller: GCController, definitions: [ControllerDefinition] = []) {
        self.id = UUID()
        self.vendorName = controller.vendorName ?? "Unknown"
        self.productCategory = controller.productCategory
        self.controller = controller
        self.definition = ControllerCatalog.find(vendorName: vendorName, category: productCategory, in: definitions)

        // The gamepad's file decides; without one, ask the framework
        if let family = definition?.family {
            self.controllerType = family
        } else if controller.extendedGamepad is GCXboxGamepad {
            self.controllerType = .xbox
        } else if controller.extendedGamepad is GCDualSenseGamepad {
            self.controllerType = .dualSense
        } else if controller.extendedGamepad is GCDualShockGamepad {
            self.controllerType = .dualShock
        } else {
            self.controllerType = .generic
        }

        // Discover all available input elements dynamically
        // Use .elements (dictionary [String: GCControllerElement]), not .allElements (Set)
        self.availableElements = Array(controller.physicalInputProfile.elements.keys).sorted()
    }

    /// Rebind to a new GCController instance (e.g., after reconnect).
    public func rebind(to controller: GCController) {
        self.controller = controller
        self.availableElements = Array(controller.physicalInputProfile.elements.keys).sorted()
    }
    #endif

    // MARK: - Hashable

    public static func == (lhs: ControllerHandle, rhs: ControllerHandle) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
