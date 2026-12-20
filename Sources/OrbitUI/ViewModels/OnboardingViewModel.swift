import Observation
import OrbitDomain

/// Bienvenida de la primera vez. Recuerda la página porque macOS pide reabrir la app al dar el permiso.
@MainActor
@Observable
public final class OnboardingViewModel {
    public enum Page: Int, CaseIterable, Sendable {
        case purpose, promise, permission
    }

    public private(set) var page: Page
    public var isPresented: Bool

    private let store: any OnboardingStore

    public init(store: any OnboardingStore) {
        self.store = store
        isPresented = !store.isCompleted
        page = Page(rawValue: store.lastPage) ?? .purpose
    }

    public var isFirstPage: Bool { page == Page.allCases.first }
    public var isLastPage: Bool { page == Page.allCases.last }

    public func advance() { move(by: 1) }
    public func goBack() { move(by: -1) }

    /// Terminar o saltar: no vuelve a salir sola.
    public func finish() {
        store.isCompleted = true
        store.lastPage = 0
        isPresented = false
    }

    /// Volver a verla desde el menú Ayuda.
    public func showAgain() {
        page = .purpose
        isPresented = true
    }

    private func move(by offset: Int) {
        guard let next = Page(rawValue: page.rawValue + offset) else { return }
        page = next
        store.lastPage = next.rawValue
    }
}
