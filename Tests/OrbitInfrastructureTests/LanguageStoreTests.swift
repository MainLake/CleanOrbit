import Foundation
import OrbitInfrastructure
import Testing

@MainActor
@Suite("OrbitInfrastructure — Idioma de la app")
struct LanguageStoreTests {
    @Test("Sin elección no confunde los idiomas del Mac con los de la app")
    func storesOnlyTheAppChoice() throws {
        let domain = "org.cleanorbit.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = UserDefaultsLanguageStore(defaults: defaults, domain: domain)

        #expect(store.appLanguages.isEmpty)
        store.appLanguages = ["de"]
        #expect(store.appLanguages == ["de"])
        store.appLanguages = []
        #expect(store.appLanguages.isEmpty)
    }
}
