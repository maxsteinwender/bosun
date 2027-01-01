import SwiftUI

/// Look of the columns: all grey (Mono) or each in its own color.
enum ColumnStyle: String, CaseIterable, Identifiable {
    case color
    case mono

    var id: Self { self }

    var label: String {
        switch self {
        case .color: String(localized: "Color")
        case .mono: "Mono"
        }
    }

    /// Key in the app settings.
    static let storageKey = "columnStyle"
}

extension EnvironmentValues {
    /// Set from the settings in `ContentView` so every column can read it.
    @Entry var columnStyle: ColumnStyle = .color
}

extension BoardSchema.Column {
    /// Column color in the color version, from the color name in the schema.
    var tint: Color {
        switch color {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        // Brand blue from the app icon (#437DFC), see AccentColor.
        case "blue": .accentColor
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "brown": .brown
        default: .gray
        }
    }
}
