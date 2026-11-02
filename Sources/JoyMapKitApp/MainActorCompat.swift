import Foundation

#if compiler(<5.9)
extension MainActor {
    /// Backport of `MainActor.assumeIsolated` for Swift 5.8 toolchains.
    static func assumeIsolated<T>(_ operation: @MainActor () throws -> T) rethrows -> T {
        precondition(Thread.isMainThread, "assumeIsolated called off the main thread")
        return try withoutActuallyEscaping(operation) { op in
            try unsafeBitCast(op, to: (() throws -> T).self)()
        }
    }
}
#endif
