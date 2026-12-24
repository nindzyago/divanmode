import XCTest
@testable import DivanModeCore

final class ControllerDefinitionTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func jsonFiles(_ folder: String) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
    }

    func testEveryGamepadFileLoads() throws {
        let files = try jsonFiles("Controllers")
        let definitions = ControllerCatalog.read(root.appendingPathComponent("Controllers"))
        XCTAssertFalse(files.isEmpty)
        XCTAssertEqual(definitions.count, files.count)
        XCTAssertEqual(Set(definitions.map(\.id)), Set(files.map { $0.deletingPathExtension().lastPathComponent }))
    }

    func testEveryExampleProfileLoads() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for file in try jsonFiles("Examples/profiles") {
            XCTAssertNotNil(try decoder.decode(Profile.self, from: Data(contentsOf: file)))
        }
    }

    func testPicksTheClosestGamepad() {
        let all = ControllerCatalog.read(root.appendingPathComponent("Controllers"))
        func find(_ name: String, _ category: String) -> String? {
            ControllerCatalog.find(vendorName: name, category: category, in: all)?.id
        }
        XCTAssertEqual(find("DUALSHOCK 4 Wireless Controller", "DualShock 4"), "dualshock-4")
        XCTAssertEqual(find("DualSense Wireless Controller", "DualSense"), "dualsense")
        XCTAssertEqual(find("DualSense Edge Wireless Controller", "DualSense Edge"), "dualsense-edge")
        XCTAssertEqual(find("Renamed by its owner", "Xbox One"), "xbox")
        XCTAssertNil(find("Some Gamepad", "HID"))
    }

    func testOwnFileReplacesTheBundledOne() throws {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: config) }
        let own = ControllerCatalog.userDirectory(configDirectory: config)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        let mine = ControllerDefinition(id: "xbox", name: "My Xbox", family: .xbox, match: .init(names: ["xbox"]))
        try JSONEncoder().encode(mine).write(to: own.appendingPathComponent("xbox.json"))
        try Data("not json".utf8).write(to: own.appendingPathComponent("broken.json"))

        let bundled = root.appendingPathComponent("Controllers")
        let all = ControllerCatalog.load(configDirectory: config, bundled: bundled)
        XCTAssertEqual(all.count, try jsonFiles("Controllers").count)
        XCTAssertEqual(ControllerCatalog.find(vendorName: "Xbox Wireless Controller", category: "", in: all)?.name, "My Xbox")
    }

    func testHandleUsesItsFile() {
        let file = ControllerDefinition(id: "pad", name: "Nice Pad", family: .nintendoPro, match: .init(names: ["pad"]))
        let known = ControllerHandle(vendorName: "ACME PAD", definitions: [file])
        XCTAssertEqual(known.displayName, "Nice Pad")
        XCTAssertEqual(known.controllerType, .nintendoPro)
        let unknown = ControllerHandle(vendorName: "Other", controllerType: .xbox, definitions: [file])
        XCTAssertEqual(unknown.displayName, "Other")
        XCTAssertEqual(unknown.controllerType, .xbox)
    }

    func testTemplateNamesWhatTheGamepadHas() {
        let template = ControllerDefinition.template(
            vendorName: "8BitDo Pro 2", category: "HID", elements: ["Button A", "Direction Pad", "Turbo"], family: .generic)
        XCTAssertEqual(template.id, "8bitdo-pro-2")
        XCTAssertEqual(template.labels ?? [:], ["Button A": "Button A"])
        XCTAssertEqual(template.match.names ?? [], ["8BitDo Pro 2"])
        XCTAssertTrue(template.notes?.contains("Turbo") == true)
        XCTAssertFalse(template.tested)
    }
}
