import OrbitDomain
import OrbitUI
import Testing

@MainActor
private final class MemoryLanguageStore: LanguageStore {
    var appLanguages: [String]
    init(_ languages: [String] = []) { appLanguages = languages }
}

@MainActor
private final class MemoryUpdateNoticeStore: UpdateNoticeStore {
    var isUpdateNoticeEnabled = true
}

@MainActor
@Suite("OrbitUI — Ajustes")
struct SettingsViewModelTests {
    @Test("Elegir un idioma lo guarda y pide reabrir; volver al anterior ya no")
    func changesLanguage() {
        let store = MemoryLanguageStore()
        let viewModel = SettingsViewModel(store: store, updateNoticeStore: MemoryUpdateNoticeStore())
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
        #expect(SettingsViewModel(store: store, updateNoticeStore: MemoryUpdateNoticeStore()).language == expected)
        #expect(store.appLanguages == [identifier, "en"])
    }

    @Test("El interruptor del aviso de versiones se guarda, y al apagarlo se oculta el aviso")
    func togglesUpdateNotice() {
        let store = MemoryUpdateNoticeStore()
        var hidden = 0
        let viewModel = SettingsViewModel(store: MemoryLanguageStore(), updateNoticeStore: store) { hidden += 1 }
        #expect(viewModel.isUpdateNoticeEnabled)

        viewModel.isUpdateNoticeEnabled = false
        #expect(!store.isUpdateNoticeEnabled && hidden == 1)
        #expect(!SettingsViewModel(store: MemoryLanguageStore(), updateNoticeStore: store).isUpdateNoticeEnabled)

        viewModel.isUpdateNoticeEnabled = true
        #expect(store.isUpdateNoticeEnabled && hidden == 1)
    }
}
