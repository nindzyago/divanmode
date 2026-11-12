import Foundation

/// Single source of truth for the DivanMode version.
public enum DivanModeVersion {
    public static let current = "0.4.0"

    /// Build stamp ("8 Nov 02:40, 4db12e5") that Scripts/build-clt.sh writes into Info.plist.
    public static let build = Bundle.main.object(forInfoDictionaryKey: "DivanModeBuild") as? String

    /// Version plus build stamp, so two builds of the same version can be told apart.
    public static var display: String {
        build.map { "\(current) (\($0))" } ?? current
    }
}
