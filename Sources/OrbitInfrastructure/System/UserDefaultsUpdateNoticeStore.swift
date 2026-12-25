import Foundation
import OrbitDomain

/// Guarda en las preferencias de la app si se avisa de las versiones nuevas.
@MainActor
public final class UserDefaultsUpdateNoticeStore: UpdateNoticeStore {
    private static let key = "updates.noticeEnabled"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `bool(forKey:)` devolvería `false` cuando el usuario aún no ha elegido.
    public var isUpdateNoticeEnabled: Bool {
        get { defaults.object(forKey: Self.key) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}
