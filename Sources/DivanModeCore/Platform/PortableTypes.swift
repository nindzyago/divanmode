import Foundation

// The few Apple types the shared code uses, for systems without them.

#if !canImport(CoreGraphics)
/// Same bits as CoreGraphics' `CGEventFlags`. On other systems ⌘ usually becomes Ctrl or the
/// Windows / Super key; that choice belongs to the platform's keyboard.
public struct CGEventFlags: OptionSet {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }

    public static let maskShift = CGEventFlags(rawValue: 0x0002_0000)
    public static let maskControl = CGEventFlags(rawValue: 0x0004_0000)
    public static let maskAlternate = CGEventFlags(rawValue: 0x0008_0000)
    public static let maskCommand = CGEventFlags(rawValue: 0x0010_0000)
    public static let maskNumericPad = CGEventFlags(rawValue: 0x0020_0000)
    public static let maskSecondaryFn = CGEventFlags(rawValue: 0x0080_0000)
}
#endif

#if !canImport(Darwin)
public typealias CFAbsoluteTime = Double
func CFAbsoluteTimeGetCurrent() -> CFAbsoluteTime { Date().timeIntervalSinceReferenceDate }
#endif

extension Timer {
    /// Same as `Timer(timeInterval:repeats:block:)` on Apple systems. Foundation on Linux and
    /// Windows makes that one fire at once instead of after the interval.
    convenience init(firstAfter interval: TimeInterval, repeats: Bool, block: @escaping @Sendable (Timer) -> Void) {
        self.init(fire: Date().addingTimeInterval(interval), interval: interval, repeats: repeats, block: block)
    }
}
