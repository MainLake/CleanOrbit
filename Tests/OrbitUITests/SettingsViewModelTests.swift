import OrbitDomain
import OrbitUI
import Testing

@MainActor
private final class MemoryLanguageStore: LanguageStore {
    var appLanguages: [String]
    init(_ languages: [String] = []) { appLanguages = languages }
}

@MainActor
@Suite("OrbitUI — Ajustes")
struct SettingsViewModelTests {
    @Test("Elegir un idioma lo guarda y pide reabrir; volver al anterior ya no")
    func changesLanguage() {
        let store = MemoryLanguageStore()
        let viewModel = SettingsViewModel(store: store)
        #expect(viewModel.language == nil && !viewModel.needsRelaunch)

        viewModel.language = .portuguese
        #expect(store.appLanguages == ["pt-BR"] && viewModel.needsRelaunch)

        viewModel.language = nil
        #expect(store.appLanguages.isEmpty && !viewModel.needsRelaunch)
    }

    @Test("Reconoce lo elegido en Ajustes del Sistema", arguments: [
        ("fr-FR", AppLanguage?.some(.french)), ("pt-PT", .portuguese), ("es-419", .spanish), ("ja", nil)
    ])
    func readsSystemChoice(identifier: String, expected: AppLanguage?) {
        let store = MemoryLanguageStore([identifier, "en"])
        #expect(SettingsViewModel(store: store).language == expected)
        #expect(store.appLanguages == [identifier, "en"])
    }
}
