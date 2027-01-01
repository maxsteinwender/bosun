import Foundation
import Testing
@testable import Bosun

/// Bosun ships in English and German. These tests catch texts that only exist in one language.
struct LocalizationTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable {
            struct Localization: Decodable { let stringUnit: StringUnit }
            struct StringUnit: Decodable { let state: String; let value: String }
            let shouldTranslate: Bool?
            let localizations: [String: Localization]?
        }
        let sourceLanguage: String
        let strings: [String: Entry]
    }

    private static let appFolder = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Bosun")

    private func catalog() throws -> Catalog {
        let data = try Data(contentsOf: Self.appFolder.appending(path: "Localizable.xcstrings"))
        return try JSONDecoder().decode(Catalog.self, from: data)
    }

    @Test func everyTextHasAGermanTranslation() throws {
        let catalog = try catalog()
        #expect(catalog.sourceLanguage == "en")
        for (key, entry) in catalog.strings where entry.shouldTranslate != false {
            let german = entry.localizations?["de"]?.stringUnit
            #expect(german?.state == "translated" && german?.value.isEmpty == false, "German is missing: \(key)")
        }
    }

    /// A different number or type of placeholders would crash or show nonsense at runtime.
    @Test func placeholdersMatch() throws {
        for (key, entry) in try catalog().strings {
            guard let german = entry.localizations?["de"]?.stringUnit.value else { continue }
            #expect(placeholders(in: german) == placeholders(in: key), "Placeholders differ: \(key)")
        }
    }

    @Test func bothLanguagesAreInTheApp() {
        #expect(Set(Bundle.main.localizations).isSuperset(of: ["en", "de"]))
        #expect(Bundle.main.developmentLocalization == "en")
        // A Mac in a third language gets English, not German.
        #expect(Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: ["fr-FR"]).first == "en")
    }

    @Test(arguments: ["en", "de"])
    func templatesExistAndParse(_ language: String) throws {
        let setup = BacklogSetup(prefix: "APP", projectName: "Demo", owner: "Robin")
        for file in BacklogSetup.files {
            let url = try #require(Bundle.main.url(
                forResource: file.resource, withExtension: nil, subdirectory: nil, localization: language
            ))
            let text = setup.render(try String(contentsOf: url, encoding: .utf8))
            #expect(!text.contains("{{"))
            switch file.path {
            case "backlog/README.md":
                let template = try #require(TicketTemplate.parse(readme: text))
                #expect(template.fieldOrder == TicketTemplate.standard.fieldOrder)
                #expect(template.sections.count == 6)
                #expect(template.sections.filter(\.isOptional).count == 1)
            case "backlog/board.yml":
                #expect(try BoardFile.parse(text, fallback: .standard).columns.map(\.id) == BoardSchema.standard.columns.map(\.id))
            default: break
            }
        }
    }

    private func placeholders(in text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld|lf)/).map { String($0.1) }.sorted()
    }
}
