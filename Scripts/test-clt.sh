#!/bin/zsh
# Run Tests/DivanModeCoreTests with only the Command Line Tools, which have no XCTest and
# where `swift test` cannot find the platform SDK. Uses a small XCTest stand-in
# (Scripts/clt-xctest) and a generated main that calls every `func test…()`.
#
#   Scripts/test-clt.sh            run all tests
#   Scripts/test-clt.sh Keyboard   run only test classes whose name contains "Keyboard"
set -euo pipefail

ROOT=${0:A:h:h}
OUT=$ROOT/.build-clt/tests
ARCH=${DIVANMODE_ARCH:-$(uname -m)}
TARGET=$ARCH-apple-macos13.0
FILTER=${1:-}
mkdir -p $OUT

# Logging comes from the app build; build it the same way if missing.
LOG=$ROOT/.build-clt
if [[ ! -f $LOG/Logging.o ]]; then
    [[ -d $LOG/swift-log ]] || git clone -q --depth 1 --branch 1.5.4 https://github.com/apple/swift-log.git $LOG/swift-log
    swiftc -target $TARGET -O -wmo -parse-as-library -module-name Logging -emit-module \
        -emit-module-path $LOG/Logging.swiftmodule -c $LOG/swift-log/Sources/Logging/*.swift -o $LOG/Logging.o
fi

swiftc -target $TARGET -Onone -wmo -parse-as-library -module-name XCTest -emit-module \
    -emit-module-path $OUT/XCTest.swiftmodule -c $ROOT/Scripts/clt-xctest/XCTest.swift -o $OUT/XCTest.o

swiftc -target $TARGET -Onone -wmo -parse-as-library -enable-testing -module-name DivanModeCore -I $LOG \
    -emit-module -emit-module-path $OUT/DivanModeCore.swiftmodule \
    -c $(find $ROOT/Sources/DivanModeCore -name '*.swift') -o $OUT/DivanModeCore.o

# main.swift: one call per test method, grouped by class.
MAIN=$OUT/main.swift
{
    echo 'import Foundation'
    echo 'import XCTest'
    echo '@testable import DivanModeCore'
    echo 'var ran = 0'
    echo 'final class Flag: @unchecked Sendable { var done = false }'
    echo 'func run<T: XCTestCase>(_ type: T.Type, _ name: String, _ body: (T) throws -> Void) {'
    echo '    XCTRun.current = "\(T.self).\(name)"; ran += 1'
    echo '    let t = T(); t.setUp()'
    echo '    do { try body(t) } catch { XCTRun.fail("threw \(error)", #filePath, #line) }'
    echo '    t.tearDown()'
    echo '}'
    echo '// Async tests run on the main actor while this (plain, synchronous) top level spins'
    echo '// the main run loop, so main-queue work and timers in the code under test get to run.'
    echo 'func runAsync<T: XCTestCase>(_ type: T.Type, _ name: String, _ body: @escaping (T) async throws -> Void) {'
    echo '    XCTRun.current = "\(T.self).\(name)"; ran += 1'
    echo '    let t = T(); t.setUp()'
    echo '    let flag = Flag()'
    echo '    Task { @MainActor in'
    echo '        do { try await body(t) } catch { XCTRun.fail("threw \(error)", #filePath, #line) }'
    echo '        flag.done = true'
    echo '    }'
    echo '    while !flag.done { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }'
    echo '    t.tearDown()'
    echo '}'
    for f in $ROOT/Tests/DivanModeCoreTests/*.swift; do
        awk -v filter="$FILTER" '
            /^(final )?class [A-Za-z0-9_]+ *: *XCTestCase/ {
                cls = $0; sub(/^(final )?class /, "", cls); sub(/ *:.*/, "", cls); next
            }
            cls != "" && /^    func test[A-Za-z0-9_]*\(\)/ {
                if (filter != "" && index(cls, filter) == 0) next
                name = $0; sub(/^    func /, "", name); sub(/\(.*/, "", name)
                if ($0 ~ /async/) printf "runAsync(%s.self, \"%s\") { try await $0.%s() }\n", cls, name, name
                else printf "run(%s.self, \"%s\") { try $0.%s() }\n", cls, name, name
            }
        ' $f
    done
    echo 'print("\(ran) tests, \(XCTRun.failures) failures")'
    echo 'exit(XCTRun.failures == 0 && ran > 0 ? 0 : 1)'
} > $MAIN
rm -f $OUT/run-tests

swiftc -target $TARGET -Onone -suppress-warnings -I $OUT -I $LOG -module-name DivanModeCoreTests \
    $ROOT/Tests/DivanModeCoreTests/*.swift $MAIN \
    $OUT/XCTest.o $OUT/DivanModeCore.o $LOG/Logging.o \
    -framework GameController -framework IOKit -framework CoreGraphics -framework ApplicationServices \
    -framework AppKit -o $OUT/run-tests 2>&1 | grep -v "^ld: warning" || true
[[ -x $OUT/run-tests && $OUT/run-tests -nt $MAIN ]] || { echo "test build failed"; exit 1; }

# The engine logs every profile switch; show only failures and the summary.
$OUT/run-tests 2>&1 | grep -v ' info com\.divanmode\.'
