/// Recuerda si el usuario ya vio la bienvenida y en qué página iba.
@MainActor
public protocol OnboardingStore: AnyObject {
    var isCompleted: Bool { get set }
    var lastPage: Int { get set }
}

/// Idioma elegido solo para esta app. Vacío significa el idioma del Mac.
@MainActor
public protocol LanguageStore: AnyObject {
    var appLanguages: [String] { get set }
}
