import Foundation

/// App version from Info.plist (in Xcode: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`).
/// `1.1`, `1.2` … for releases with new features, `1.0.1` for pure bug fixes in between.
nonisolated enum AppVersion {
    static func short(_ bundle: Bundle = .main) -> String {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    static func build(_ bundle: Bundle = .main) -> String {
        bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    /// "Version 1.0 (1)"
    static func display(_ bundle: Bundle = .main) -> String {
        "Version \(short(bundle)) (\(build(bundle)))"
    }
}
