import Foundation
import Testing

@Suite("Catálogo de traducciones")
struct TranslationCatalogTests {
    private static let languages: Set<String> = ["es", "en", "pt-BR", "fr", "de", "it"]

    private struct Catalog: Decodable {
        struct Entry: Decodable {
            let extractionState: String?
            let shouldTranslate: Bool?
            let localizations: [String: Localization]?
        }
        struct Localization: Decodable { let stringUnit: Unit }
        struct Unit: Decodable { let state: String; let value: String }
        let strings: [String: Entry]
    }

    private static func resource(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("Resources/\(name)"))
    }

    /// Huecos y marcas de negrita de un texto, sin importar su orden.
    private static func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld|%)|\*\*/).map { String($0.output.1 ?? "**") }.sorted()
    }

    @Test("Cada texto está traducido a todos los idiomas y conserva sus huecos")
    func everyTextIsTranslated() throws {
        let catalog = try JSONDecoder().decode(Catalog.self, from: Self.resource("Localizable.xcstrings"))
        #expect(!catalog.strings.isEmpty)

        for (key, entry) in catalog.strings where entry.shouldTranslate != false {
            #expect(entry.extractionState != "stale", "Ya no se usa: \(key)")
            let localizations = entry.localizations ?? [:]
            #expect(Set(localizations.keys) == Self.languages, "Faltan idiomas en: \(key)")
            for (language, localization) in localizations {
                let unit = localization.stringUnit
                #expect(unit.state == "translated" && !unit.value.isEmpty, "\(language): \(key)")
                #expect(Self.placeholders(unit.value) == Self.placeholders(key), "\(language): \(key)")
            }
        }
    }

    @Test("La app declara los mismos idiomas que el catálogo")
    func infoPlistDeclaresLanguages() throws {
        let plist = try PropertyListSerialization.propertyList(from: Self.resource("Info.plist"), format: nil)
        let declared = (plist as? [String: Any])?["CFBundleLocalizations"] as? [String] ?? []
        #expect(Set(declared) == Self.languages)
    }
}
