import OrbitDomain
import OrbitUI
import Testing

@MainActor
private final class MemoryStore: OnboardingStore {
    var isCompleted = false
    var lastPage = 0
}

@MainActor
@Suite("OrbitUI — Bienvenida")
struct OnboardingViewModelTests {
    @Test("Al reabrir la app para dar el permiso sigue en la misma página")
    func resumesWhereItWas() {
        let store = MemoryStore()
        let first = OnboardingViewModel(store: store)
        #expect(first.isPresented && first.isFirstPage)
        first.goBack()
        #expect(first.isFirstPage)
        first.advance()
        first.advance()
        first.advance()
        #expect(first.page == .permission)

        let reopened = OnboardingViewModel(store: store)
        #expect(reopened.isPresented && reopened.page == .permission)
    }

    @Test("Una vez vista o saltada no vuelve a salir sola, pero se puede abrir otra vez")
    func finishedStaysFinished() {
        let store = MemoryStore()
        OnboardingViewModel(store: store).finish()
        let reopened = OnboardingViewModel(store: store)
        #expect(!reopened.isPresented)
        reopened.showAgain()
        #expect(reopened.isPresented && reopened.isFirstPage)
    }

    @Test("Una página guardada que ya no existe vuelve al principio")
    func ignoresUnknownPage() {
        let store = MemoryStore()
        store.lastPage = 9
        #expect(OnboardingViewModel(store: store).page == .purpose)
    }
}
