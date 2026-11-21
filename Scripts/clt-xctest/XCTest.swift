// A minimal stand-in for XCTest, for Macs with only the Command Line Tools (no XCTest there).
// Covers what Tests/ uses; Scripts/test-clt.sh builds it as a module named XCTest.
@_exported import Foundation

public enum XCTRun {
    public static var failures = 0
    public static var current = ""

    public static func fail(_ message: String, _ file: StaticString, _ line: UInt) {
        failures += 1
        print("  ✗ \(current) \(file):\(line): \(message)")
    }
}

open class XCTestCase {
    public required init() {}
    open func setUp() {}
    open func tearDown() {}

    public func expectation(description: String) -> XCTestExpectation {
        XCTestExpectation(description: description)
    }

    public func wait(for expectations: [XCTestExpectation], timeout: TimeInterval,
                     file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while expectations.contains(where: { !$0.isFulfilled }) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        for e in expectations where !e.isFulfilled {
            XCTRun.fail("expectation not fulfilled: \(e.description)", file, line)
        }
    }

    public func waitForExpectations(timeout: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        wait(for: XCTestExpectation.pending, timeout: timeout, file: file, line: line)
        XCTestExpectation.pending.removeAll()
    }
}

public final class XCTestExpectation {
    static var pending: [XCTestExpectation] = []
    public let description: String
    public private(set) var isFulfilled = false
    public var expectedFulfillmentCount = 1
    private var count = 0

    public init(description: String) {
        self.description = description
        Self.pending.append(self)
    }

    public func fulfill() {
        count += 1
        if count >= expectedFulfillmentCount { isFulfilled = true }
    }
}

public func XCTFail(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTRun.fail("XCTFail \(message)", file, line)
}

public func XCTAssertTrue(_ e: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
                          file: StaticString = #filePath, line: UInt = #line) {
    do { if try !e() { XCTRun.fail("not true. \(message())", file, line) } }
    catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertFalse(_ e: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
                           file: StaticString = #filePath, line: UInt = #line) {
    do { if try e() { XCTRun.fail("not false. \(message())", file, line) } }
    catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssert(_ e: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
                      file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(try e(), message(), file: file, line: line)
}

public func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T,
                                         _ message: @autoclosure () -> String = "",
                                         file: StaticString = #filePath, line: UInt = #line) {
    do {
        let (x, y) = (try a(), try b())
        if x != y { XCTRun.fail("\(x) != \(y). \(message())", file, line) }
    } catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertNotEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T,
                                            _ message: @autoclosure () -> String = "",
                                            file: StaticString = #filePath, line: UInt = #line) {
    do {
        let (x, y) = (try a(), try b())
        if x == y { XCTRun.fail("\(x) == \(y). \(message())", file, line) }
    } catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertEqual<T: FloatingPoint>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T,
                                             accuracy: T, _ message: @autoclosure () -> String = "",
                                             file: StaticString = #filePath, line: UInt = #line) {
    do {
        let (x, y) = (try a(), try b())
        if abs(x - y) > accuracy { XCTRun.fail("\(x) != \(y) ±\(accuracy). \(message())", file, line) }
    } catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertGreaterThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T,
                                                _ message: @autoclosure () -> String = "",
                                                file: StaticString = #filePath, line: UInt = #line) {
    do {
        let (x, y) = (try a(), try b())
        if !(x > y) { XCTRun.fail("\(x) not > \(y). \(message())", file, line) }
    } catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertLessThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T,
                                             _ message: @autoclosure () -> String = "",
                                             file: StaticString = #filePath, line: UInt = #line) {
    do {
        let (x, y) = (try a(), try b())
        if !(x < y) { XCTRun.fail("\(x) not < \(y). \(message())", file, line) }
    } catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertNil<T>(_ e: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "",
                            file: StaticString = #filePath, line: UInt = #line) {
    do { if let v = try e() { XCTRun.fail("\(v) is not nil. \(message())", file, line) } }
    catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertNotNil<T>(_ e: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "",
                               file: StaticString = #filePath, line: UInt = #line) {
    do { if try e() == nil { XCTRun.fail("is nil. \(message())", file, line) } }
    catch { XCTRun.fail("threw \(error)", file, line) }
}

public func XCTAssertThrowsError<T>(_ e: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
                                    file: StaticString = #filePath, line: UInt = #line,
                                    _ handler: (Error) -> Void = { _ in }) {
    do { _ = try e(); XCTRun.fail("did not throw. \(message())", file, line) }
    catch { handler(error) }
}

public func XCTAssertNoThrow<T>(_ e: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
                                file: StaticString = #filePath, line: UInt = #line) {
    do { _ = try e() } catch { XCTRun.fail("threw \(error). \(message())", file, line) }
}

public struct XCTUnwrapError: Error {}

public func XCTUnwrap<T>(_ e: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "",
                         file: StaticString = #filePath, line: UInt = #line) throws -> T {
    guard let v = try e() else {
        XCTRun.fail("unwrap nil. \(message())", file, line)
        throw XCTUnwrapError()
    }
    return v
}

extension XCTestCase {
    /// Spins the current run loop (timers in the code under test need it) until fulfilled.
    public func fulfillment(of expectations: [XCTestExpectation], timeout: TimeInterval,
                            file: StaticString = #filePath, line: UInt = #line) async {
        wait(for: expectations, timeout: timeout, file: file, line: line)
    }
}
