import Foundation
import OrbitDomain
import OrbitUI
import Testing

private actor FakeCatalog: ReleaseCatalog {
    private(set) var requests = 0
    private let onFetch: @Sendable () async -> Void

    init(onFetch: @escaping @Sendable () async -> Void = {}) { self.onFetch = onFetch }

    func fetchReleases() async -> [AppRelease] {
        requests += 1
        await onFetch()
        return [AppRelease(tag: "v0.2.0", pageURL: URL(fileURLWithPath: "/v0.2.0"), isDraft: false)]
    }
}

@MainActor
private final class MemoryStore: UpdateNoticeStore {
    var isUpdateNoticeEnabled = true
}

/// Permite ocultar el aviso justo mientras se espera la respuesta.
@MainActor
private final class Box {
    var viewModel: UpdateNoticeViewModel?
}

@MainActor
@Suite("OrbitUI — Aviso de versión nueva")
struct UpdateNoticeViewModelTests {
    private func makeViewModel(_ catalog: FakeCatalog) -> UpdateNoticeViewModel {
        UpdateNoticeViewModel(
            checkForUpdate: CheckForUpdateUseCase(catalog: catalog, store: MemoryStore(), installedVersion: "0.1.0")
        )
    }

    @Test("Muestra la versión nueva y, al ocultarla, no vuelve en esa sesión")
    func dismissesForTheSession() async {
        let catalog = FakeCatalog()
        let viewModel = makeViewModel(catalog)
        #expect(viewModel.update == nil)

        await viewModel.checkOnce()
        #expect(viewModel.update?.version.description == "0.2.0")

        viewModel.dismiss()
        await viewModel.checkOnce()
        #expect(viewModel.update == nil)
        #expect(await catalog.requests == 1)
    }

    @Test("Si se desactiva mientras llega la respuesta, el aviso no aparece")
    func dismissedWhileLoading() async {
        let box = Box()
        let viewModel = makeViewModel(FakeCatalog { await box.viewModel?.dismiss() })
        box.viewModel = viewModel
        await viewModel.checkOnce()
        #expect(viewModel.update == nil)
    }
}
