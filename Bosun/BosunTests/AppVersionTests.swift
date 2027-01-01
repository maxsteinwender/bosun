import Testing
@testable import Bosun

/// The app reports its version from the Info.plist.
struct AppVersionTests {
    @Test func reportsVersionFromInfoPlist() throws {
        let short = AppVersion.short()
        #expect(short.split(separator: ".").count >= 2 && short.split(separator: ".").allSatisfy { Int($0) != nil })
        #expect(AppVersion.display() == "Version \(short) (\(AppVersion.build()))")
        #expect(Int(AppVersion.build()) != nil)
    }
}
