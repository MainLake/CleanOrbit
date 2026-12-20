import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct AllowAllValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct RunningAppsStub: RunningAppsProvider {
    let openApps: [String: String]
    func runningApplicationsByBundleID() -> [String: String] { openApps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct InventoryStub: AppInventoryScanner {
    let app: InstalledAppRecord
    func scanInventory() async -> AppInventoryReport { AppInventoryReport(apps: [app], orphanedLeftovers: []) }
}

private actor SelectiveTrash: TrashService {
    let failingPath: String?
    private(set) var movedPaths: [String] = []

    init(failingPath: String?) { self.failingPath = failingPath }

    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        let moved = urls.filter { $0.path != failingPath }
        movedPaths += moved.map(\.path)
        let failures = urls.filter { $0.path == failingPath }.map { TrashItemFailure(url: $0, humanReason: "Sin permiso") }
        return TrashBatchResult(trashedURLs: moved, failures: failures)
    }

    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        TrashBatchResult(records: [], failures: [])
    }
}

private actor HistoryStoreStub: CleanupHistoryStore {
    func load() -> [CleanupHistoryEntry] { [] }
    func save(_ entries: [CleanupHistoryEntry]) {}
}

private struct NoRestorer: TrashRestorer {
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> { [] }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult { RestoreBatchResult(restored: [], failures: []) }
}

@MainActor
@Suite("OrbitUI — Desinstalador")
struct UninstallerViewModelTests {
    private let appPath = "/Applications/Foo.app"
    private let history = CleanupHistoryUseCase(store: HistoryStoreStub(), restorer: NoRestorer())
    private let dataPath = "/tmp/vm/Library/Application Support/Foo"

    private func uninstall(
        failingPath: String? = nil,
        openApps: [String: String] = [:]
    ) async throws -> (viewModel: UninstallerViewModel, moved: [String]) {
        let app = InstalledAppRecord(
            displayName: "Foo", bundleIdentifier: "com.foo.app", version: nil,
            bundleURL: URL(fileURLWithPath: appPath), appBundleBytes: 10,
            supportURLs: [URL(fileURLWithPath: dataPath)], supportBytes: 5, supportSizes: [URL(fileURLWithPath: dataPath): 5],
            isSystemOrProtected: false, isCurrentlyRunning: false
        )
        let trash = SelectiveTrash(failingPath: failingPath)
        let viewModel = UninstallerViewModel(
            inventoryScanner: InventoryStub(app: app), safetyValidator: AllowAllValidator(),
            trashService: trash, runningAppsProvider: RunningAppsStub(openApps: openApps), history: history
        )
        await viewModel.refreshInventory()
        await viewModel.uninstallAppCompletely(app)
        return (viewModel, await trash.movedPaths)
    }

    @Test("Si la app no se puede mover, sus datos no se tocan")
    func failedBundleKeepsData() async throws {
        let result = try await uninstall(failingPath: appPath)
        #expect(result.moved.isEmpty)
        #expect(await history.entries().isEmpty)
        #expect(result.viewModel.apps.count == 1)
        #expect(result.viewModel.feedbackMessage?.contains("Sin permiso") == true)
        #expect(result.viewModel.feedbackIsWarning)
    }

    @Test("Una desinstalación correcta mueve primero la app y después sus datos")
    func successMovesBundleThenData() async throws {
        let result = try await uninstall(failingPath: nil)
        #expect(result.moved == [appPath, dataPath])
        let entry = try #require(await history.entries().first)
        #expect(entry.title == "Desinstalación: Foo")
        #expect(entry.items.map(\.allocatedBytes) == [10, 5])
        #expect(result.viewModel.apps.isEmpty)
    }

    @Test("Avisa si los datos de la app no se pudieron mover")
    func reportsRemainingData() async throws {
        let result = try await uninstall(failingPath: dataPath)
        #expect(result.viewModel.apps.isEmpty)
        #expect(result.viewModel.feedbackMessage?.contains("Sin mover: ") == true)
        #expect(result.viewModel.feedbackIsWarning)
    }

    @Test("No desinstala una app que se abrió después de cargar el inventario")
    func refusesReopenedApp() async throws {
        let result = try await uninstall(openApps: ["com.foo.app": "Foo"])
        #expect(result.moved.isEmpty)
        #expect(result.viewModel.apps.first?.isCurrentlyRunning == true)
    }
}
