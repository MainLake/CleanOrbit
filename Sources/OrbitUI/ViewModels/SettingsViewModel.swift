import Foundation
import Observation
import OrbitDomain

/// Idiomas a los que está traducida la app.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case spanish = "es", english = "en", portuguese = "pt-BR", french = "fr", german = "de", italian = "it"

    public var id: String { rawValue }

    /// Cada idioma se muestra en su propio idioma, para poder encontrarlo aunque la app esté en otro.
    public var nativeName: String {
        switch self {
        case .spanish: return "Español"
        case .english: return "English"
        case .portuguese: return "Português (Brasil)"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .italian: return "Italiano"
        }
    }

    /// macOS puede guardar variantes como "fr-FR" o "es-MX".
    static func matching(_ identifiers: [String]) -> AppLanguage? {
        guard let first = identifiers.first else { return nil }
        let code = Locale.Language(identifier: first).languageCode
        return allCases.first { Locale.Language(identifier: $0.rawValue).languageCode == code }
    }
}

/// Ajustes de la app. macOS aplica el idioma al abrirla, por eso un cambio pide volver a abrirla.
@MainActor
@Observable
public final class SettingsViewModel {
    /// `nil` significa el idioma del Mac.
    public var language: AppLanguage? {
        didSet {
            guard language != oldValue else { return }
            store.appLanguages = language.map { [$0.rawValue] } ?? []
        }
    }

    private let languageAtLaunch: AppLanguage?
    private let store: any LanguageStore

    public init(store: any LanguageStore) {
        self.store = store
        let current = AppLanguage.matching(store.appLanguages)
        language = current
        languageAtLaunch = current
    }

    public var needsRelaunch: Bool { language != languageAtLaunch }
}
