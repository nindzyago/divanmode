import Foundation
import Logging

/// One gamepad model described by a JSON file in Controllers/. Anyone can add their gamepad
/// this way, without touching the code; docs/ADDING-A-GAMEPAD.md explains the format.
public struct ControllerDefinition: Codable, Equatable {
    /// Same as the file name without ".json".
    public var id: String
    /// Shown in the app.
    public var name: String
    public var family: ControllerType
    /// GitHub login of whoever wrote the file.
    public var author: String?
    /// True once somebody has checked the file with the real gamepad.
    public var tested: Bool
    public var notes: String?
    public var match: Match
    /// What is printed on the buttons, by element name. Missing ones use the PlayStation names.
    public var labels: [String: String]?
    /// Element name the system reports → the name DivanMode should use, for a gamepad whose
    /// buttons arrive swapped or under unusual names.
    public var rename: [String: String]?

    public struct Match: Codable, Equatable {
        /// Parts of the name the gamepad reports, in any letter case.
        public var names: [String]?
        /// Product categories the system reports, in any letter case.
        public var categories: [String]?

        public init(names: [String]? = nil, categories: [String]? = nil) {
            self.names = names
            self.categories = categories
        }
    }

    public init(id: String, name: String, family: ControllerType, author: String? = nil, tested: Bool = false,
                notes: String? = nil, match: Match, labels: [String: String]? = nil, rename: [String: String]? = nil) {
        self.id = id
        self.name = name
        self.family = family
        self.author = author
        self.tested = tested
        self.notes = notes
        self.match = match
        self.labels = labels
        self.rename = rename
    }

    /// Buttons that can carry a label.
    public static let knownButtons = [
        "Button A", "Button B", "Button X", "Button Y",
        "Left Shoulder", "Right Shoulder", "Left Trigger", "Right Trigger",
        "Left Thumbstick Button", "Right Thumbstick Button",
        "Button Menu", "Button Options", "Button Home", "Button Share", "Touchpad Button",
        "Paddle 1", "Paddle 2", "Paddle 3", "Paddle 4",
    ]
    /// Every element name profiles use. Sticks, the D-pad and touch surfaces also arrive with
    /// " X Axis", " Y Axis", " Up", " Down", " Left" and " Right" added.
    public static let knownElements = knownButtons + [
        "Direction Pad", "Left Thumbstick", "Right Thumbstick", "Touchpad 1", "Touchpad 2",
    ]

    /// How well the gamepad fits: the length of the longest matching name, so "DualSense Edge"
    /// beats "DualSense"; 0 when only the category fits; nil when nothing does.
    func score(vendorName: String, category: String) -> Int? {
        let vendor = vendorName.lowercased()
        let names = (match.names ?? []).filter { !$0.isEmpty && vendor.contains($0.lowercased()) }
        if let longest = names.map(\.count).max() { return longest }
        let category = category.lowercased()
        return (match.categories ?? []).contains { $0.lowercased() == category } ? 0 : nil
    }

    /// A starting point for a new file, from what the connected gamepad reports.
    public static func template(vendorName: String, category: String, elements: [String],
                                family: ControllerType) -> ControllerDefinition {
        let words = vendorName.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        let unknown = elements.filter { !knownElements.contains($0) }.sorted()
        return ControllerDefinition(
            id: words.isEmpty ? "my-gamepad" : words.joined(separator: "-"),
            name: vendorName,
            family: family,
            author: "your-github-login",
            notes: "Product category: \(category)."
                + (unknown.isEmpty ? "" : " Unknown elements: \(unknown.joined(separator: ", "))."),
            match: Match(names: [vendorName]),
            labels: Dictionary(uniqueKeysWithValues: knownButtons.filter(elements.contains).map { ($0, $0) })
        )
    }
}

/// The gamepad files that ship with the app plus the user's own.
public enum ControllerCatalog {
    private static let logger = Logger(label: "com.divanmode.controller")

    public static func userDirectory(configDirectory: URL) -> URL {
        configDirectory.appendingPathComponent("controllers")
    }

    /// A file in ~/.config/divanmode/controllers replaces the bundled one with the same id.
    public static func load(configDirectory: URL,
                            bundled: URL? = Bundle.main.resourceURL?.appendingPathComponent("Controllers")) -> [ControllerDefinition] {
        let own = read(userDirectory(configDirectory: configDirectory))
        let ownIDs = Set(own.map(\.id))
        return own + (bundled.map(read) ?? []).filter { !ownIDs.contains($0.id) }
    }

    public static func read(_ directory: URL) -> [ControllerDefinition] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { file in
                do { return try JSONDecoder().decode(ControllerDefinition.self, from: Data(contentsOf: file)) }
                catch {
                    logger.warning("Skipping gamepad file \(file.lastPathComponent): \(error)")
                    return nil
                }
            }
    }

    /// The best fit; the user's own files come first and win a tie.
    public static func find(vendorName: String, category: String, in definitions: [ControllerDefinition]) -> ControllerDefinition? {
        var best: (definition: ControllerDefinition, score: Int)?
        for definition in definitions {
            guard let score = definition.score(vendorName: vendorName, category: category) else { continue }
            if best == nil || score > best!.score { best = (definition, score) }
        }
        return best?.definition
    }
}
