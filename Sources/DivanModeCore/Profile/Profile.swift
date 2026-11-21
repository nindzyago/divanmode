import Foundation

/// A complete mapping profile that defines how gamepad inputs map to actions.
public struct Profile: Codable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var version: Int
    public var metadata: ProfileMetadata?
    public var appBundleIDs: [String]
    public var controllerTypes: [ControllerType]?
    public var bindings: [BindingConfig]
    public var layers: [LayerConfig]
    public var sticks: [String: StickConfig]
    public var triggers: [String: TriggerConfig]
    /// Cursor control from the DualShock/DualSense touchpad. nil means the defaults.
    public var touchpad: TouchpadConfig?
    public var turboButton: String?
    public var turboRateMs: Int?

    public init(
        id: UUID = UUID(),
        name: String,
        version: Int = 1,
        metadata: ProfileMetadata? = nil,
        appBundleIDs: [String] = ["*"],
        controllerTypes: [ControllerType]? = nil,
        bindings: [BindingConfig] = [],
        layers: [LayerConfig] = [],
        sticks: [String: StickConfig] = [:],
        triggers: [String: TriggerConfig] = [:],
        touchpad: TouchpadConfig? = nil,
        turboButton: String? = nil,
        turboRateMs: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.metadata = metadata
        self.appBundleIDs = appBundleIDs
        self.controllerTypes = controllerTypes
        self.bindings = bindings
        self.layers = layers
        self.sticks = sticks
        self.triggers = triggers
        self.touchpad = touchpad
        self.turboButton = turboButton
        self.turboRateMs = turboRateMs
    }
}

public struct ProfileMetadata: Codable, Equatable {
    public var author: String?
    public var description: String?
    public var createdAt: Date?
    public var modifiedAt: Date?

    public init(author: String? = nil, description: String? = nil) {
        self.author = author
        self.description = description
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

public enum ControllerType: String, Codable, Equatable {
    case xbox, dualSense, dualShock, nintendoPro, generic
}

public struct LayerConfig: Codable, Equatable {
    public var name: String
    public var activator: InputSpec
    public var bindings: [BindingConfig]

    public init(name: String, activator: InputSpec, bindings: [BindingConfig]) {
        self.name = name
        self.activator = activator
        self.bindings = bindings
    }
}

public struct StickConfig: Codable, Equatable {
    public var mode: StickMode
    public var deadzone: Double
    public var outerDeadzone: Double
    public var responseCurve: ResponseCurveConfig
    public var sensitivity: Double
    public var scrollSpeed: Double?
    /// Scroll mode: flip the direction, so pushing the stick up moves the content up.
    public var invertScroll: Bool?

    public enum StickMode: String, Codable, Equatable {
        case mouse, scroll, wasd, arrows, disabled
    }

    public init(
        mode: StickMode = .mouse,
        deadzone: Double = 0.15,
        outerDeadzone: Double = 0.95,
        responseCurve: ResponseCurveConfig = ResponseCurveConfig(),
        sensitivity: Double = 1.0,
        scrollSpeed: Double? = nil,
        invertScroll: Bool? = nil
    ) {
        self.mode = mode
        self.deadzone = deadzone
        self.outerDeadzone = outerDeadzone
        self.responseCurve = responseCurve
        self.sensitivity = sensitivity
        self.scrollSpeed = scrollSpeed
        self.invertScroll = invertScroll
    }
}

/// The touchpad moves the cursor like a laptop trackpad: by how far the finger slides,
/// not by where it rests. Meant for fine aiming, so it is slower than the stick by default.
public struct TouchpadConfig: Codable, Equatable {
    public var mode: TouchpadMode
    /// Cursor speed; 1.0 moves the cursor 500 points for one full swipe across the pad.
    public var sensitivity: Double
    /// Two fingers scroll instead of moving the cursor. nil means on.
    public var twoFingerScroll: Bool?
    /// Two-finger scroll speed; 1.0 scrolls 500 pixels for one full swipe across the pad.
    public var scrollSpeed: Double?
    /// Flip the scroll direction. Off: the content follows the fingers, as on a MacBook.
    public var invertScroll: Bool?
    /// Two-finger gestures; nil means the gesture's default from `TouchpadGesture.Kind`.
    public var gestures: [String: TouchpadGesture]?
    /// How readily spreading or pinching counts; higher fires zoom steps more often. nil means 1.0.
    public var pinchSensitivity: Double?
    /// A quick touch without pressing clicks; with two fingers it does the two-finger click.
    public var tapToClick: Bool?

    public enum TouchpadMode: String, Codable, Equatable {
        case mouse, disabled
    }

    public static let defaultScrollSpeed = 2.0

    public init(
        mode: TouchpadMode = .mouse,
        sensitivity: Double = 0.8,
        twoFingerScroll: Bool? = nil,
        scrollSpeed: Double? = nil,
        invertScroll: Bool? = nil,
        gestures: [String: TouchpadGesture]? = nil,
        pinchSensitivity: Double? = nil,
        tapToClick: Bool? = nil
    ) {
        self.mode = mode
        self.sensitivity = sensitivity
        self.twoFingerScroll = twoFingerScroll
        self.scrollSpeed = scrollSpeed
        self.invertScroll = invertScroll
        self.gestures = gestures
        self.pinchSensitivity = pinchSensitivity
        self.tapToClick = tapToClick
    }

    /// The gesture as configured, or its default.
    public func gesture(_ kind: TouchpadGesture.Kind) -> TouchpadGesture {
        gestures?[kind.rawValue] ?? kind.defaultGesture
    }

    public mutating func setGesture(_ gesture: TouchpadGesture, for kind: TouchpadGesture.Kind) {
        var all = gestures ?? [:]
        all[kind.rawValue] = gesture
        gestures = all
    }
}

/// What a two-finger touchpad gesture does.
public struct TouchpadGesture: Codable, Equatable {
    public var enabled: Bool
    public var action: ActionConfig?
    /// Pinch only: fire again for every further step of the movement (zoom),
    /// instead of once per gesture (Mission Control).
    public var repeats: Bool?

    public init(enabled: Bool, action: ActionConfig?, repeats: Bool? = nil) {
        self.enabled = enabled
        self.action = action
        self.repeats = repeats
    }

    public enum Kind: String, CaseIterable, Codable {
        case pinchOut, pinchIn, swipeLeft, swipeRight, twoFingerClick

        public var defaultGesture: TouchpadGesture {
            switch self {
            case .pinchOut:
                return TouchpadGesture(enabled: true, action: .keyPress(.init(keyCode: 24, modifiers: [.command], key: "=")), repeats: true)
            case .pinchIn:
                return TouchpadGesture(enabled: true, action: .keyPress(.init(keyCode: 27, modifiers: [.command], key: "-")), repeats: true)
            // As in Safari on a MacBook: fingers to the right go back, to the left go forward.
            case .swipeLeft:
                return TouchpadGesture(enabled: false, action: .keyPress(.init(keyCode: 30, modifiers: [.command], key: "]")))
            case .swipeRight:
                return TouchpadGesture(enabled: false, action: .keyPress(.init(keyCode: 33, modifiers: [.command], key: "[")))
            case .twoFingerClick:
                return TouchpadGesture(enabled: true, action: .mouseClick(.init(button: .right)))
            }
        }
    }
}

public struct TriggerConfig: Codable, Equatable {
    public var mode: TriggerMode
    public var threshold: Double
    public var action: ActionConfig?

    public enum TriggerMode: String, Codable, Equatable {
        case digital, analog, mouseScroll, disabled
    }

    public init(
        mode: TriggerMode = .digital,
        threshold: Double = 0.3,
        action: ActionConfig? = nil
    ) {
        self.mode = mode
        self.threshold = threshold
        self.action = action
    }
}

public struct ResponseCurveConfig: Codable, Equatable {
    public var type: ResponseCurveType
    public var customPoints: [[Double]]?

    public enum ResponseCurveType: String, Codable, Equatable {
        case linear, quadratic, cubic, sCurve, custom
    }

    public init(type: ResponseCurveType = .linear, customPoints: [[Double]]? = nil) {
        self.type = type
        self.customPoints = customPoints
    }
}
