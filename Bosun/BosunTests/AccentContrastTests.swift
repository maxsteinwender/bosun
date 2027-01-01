import Foundation
import Testing

/// Contrast of the brand colors: in dark mode the blue for text and lines is lighter,
/// areas with white text keep the strong blue.
///
/// Reads the values straight from the asset catalog in the source folder. Resolving colors at runtime in the test host
/// (`performAsCurrentDrawingAppearance`) crashed the host.
struct AccentContrastTests {
    private struct RGB { let red, green, blue: Double }

    private static let assets = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Bosun/Assets.xcassets")

    /// Value of a color asset for the light or dark appearance. Components as 0–1 or `0xFF`.
    private func color(_ name: String, dark: Bool) throws -> RGB {
        let data = try Data(contentsOf: Self.assets.appending(path: "\(name).colorset/Contents.json"))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(json["colors"] as? [[String: Any]])
        let isDark = { (entry: [String: Any]) in
            ((entry["appearances"] as? [[String: String]]) ?? []).contains { $0["value"] == "dark" }
        }
        let entry = try #require(entries.first { isDark($0) == dark } ?? entries.first { !isDark($0) })
        let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
        func value(_ key: String) throws -> Double {
            let text = try #require(components[key])
            if text.hasPrefix("0x") { return Double(Int(text.dropFirst(2), radix: 16) ?? 0) / 255 }
            return try #require(Double(text))
        }
        return RGB(red: try value("red"), green: try value("green"), blue: try value("blue"))
    }

    private func luminance(_ color: RGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (light, dark) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (light + 0.05) / (dark + 0.05)
    }

    private let card = RGB(red: 0x3D / 255, green: 0x3D / 255, blue: 0x3D / 255)
    private let window = RGB(red: 0x1F / 255, green: 0x1F / 255, blue: 0x1F / 255)
    private let white = RGB(red: 1, green: 1, blue: 1)

    @Test func darkAccentIsReadableOnCardAndWindow() throws {
        let accent = try color("Brand", dark: true)
        #expect(contrast(accent, card) >= 4.0)
        #expect(contrast(accent, window) >= 4.5)
    }

    @Test func lightAccentStaysBrandBlueAndDarkIsLighter() throws {
        let light = try color("Brand", dark: false)
        let fill = try color("AccentFill", dark: false)
        #expect(abs(luminance(light) - luminance(fill)) < 0.001)
        #expect(luminance(try color("Brand", dark: true)) > luminance(light))
    }

    @Test func fillKeepsWhiteTextReadableInBothModes() throws {
        for dark in [false, true] {
            #expect(contrast(try color("AccentFill", dark: dark), white) >= 3.6, "white on AccentFill, dark: \(dark)")
        }
    }

    /// The colored chips on cards: text on its own tint (15 %) over the card. 4.5 is Apple's minimum for small text.
    @Test(arguments: ["OrangeText", "RedText", "GreenText"])
    func chipTextIsReadableInBothModes(name: String) throws {
        for dark in [false, true] {
            let text = try color(name, dark: dark)
            let base = dark ? card : white
            func mix(_ a: Double, _ b: Double) -> Double { a * 0.15 + b * 0.85 }
            let chip = RGB(red: mix(text.red, base.red), green: mix(text.green, base.green), blue: mix(text.blue, base.blue))
            #expect(contrast(text, chip) >= 4.5, "\(name), dark: \(dark)")
        }
    }
}
