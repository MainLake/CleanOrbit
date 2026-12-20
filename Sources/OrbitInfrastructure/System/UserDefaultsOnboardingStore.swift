import Foundation
import OrbitDomain

/// Guarda el avance de la bienvenida en las preferencias de la app.
@MainActor
public final class UserDefaultsOnboardingStore: OnboardingStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isCompleted: Bool {
        get { defaults.bool(forKey: "onboarding.completed") }
        set { defaults.set(newValue, forKey: "onboarding.completed") }
    }

    public var lastPage: Int {
        get { defaults.integer(forKey: "onboarding.lastPage") }
        set { defaults.set(newValue, forKey: "onboarding.lastPage") }
    }
}
