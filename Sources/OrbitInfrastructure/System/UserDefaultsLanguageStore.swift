import Foundation
import OrbitDomain

/// Usa la misma preferencia que Ajustes del Sistema > Idioma y región > Aplicaciones, así que los dos sitios coinciden.
@MainActor
public final class UserDefaultsLanguageStore: LanguageStore {
    private static let key = "AppleLanguages"
    private let defaults: UserDefaults
    private let domain: String

    public init(defaults: UserDefaults = .standard, domain: String = Bundle.main.bundleIdentifier ?? "") {
        self.defaults = defaults
        self.domain = domain
    }

    /// Solo lo elegido para esta app: `defaults` también devolvería los idiomas del Mac.
    public var appLanguages: [String] {
        get { defaults.persistentDomain(forName: domain)?[Self.key] as? [String] ?? [] }
        set {
            if newValue.isEmpty {
                defaults.removeObject(forKey: Self.key)
            } else {
                defaults.set(newValue, forKey: Self.key)
            }
        }
    }
}
