import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct ValidatorStub: PathSafetyValidator {
    var blockedPath: String?
    func validateDeletion(of url: URL) -> PathValidationResult {
        url.path == blockedPath ? .blocked(reason: "Protegido") : .allowed(.reviewRequired)
    }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct RunningAppsStub: RunningAppsProvider {
    let openApps: [String: String]
    func runningApplicationsByBundleID() -> [String: String] { openApps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct InventoryStub: AppInventoryScanner {
    var apps: [InstalledAppRecord] = []
    var orphans: [OrphanedLeftover] = []
    func scanInventory() async -> AppInventoryReport { AppInventoryReport(apps: apps, orphanedLeftovers: orphans) }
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
        removingData: Bool = true,
        hasData: Bool = true,
        failingPath: String? = nil,
        openApps: [String: String] = [:]
    ) async throws -> (viewModel: UninstallerViewModel, moved: [String]) {
        let dataURLs = hasData ? [URL(fileURLWithPath: dataPath)] : []
        let app = InstalledAppRecord(
            displayName: "Foo", bundleIdentifier: "com.foo.app", version: nil,
            bundleURL: URL(fileURLWithPath: appPath), appBundleBytes: 10_000_000,
            supportURLs: dataURLs, supportBytes: hasData ? 5_000_000 : 0,
            supportSizes: Dictionary(uniqueKeysWithValues: dataURLs.map { ($0, 5_000_000) }),
            isSystemOrProtected: false, isCurrentlyRunning: false
        )
        let trash = SelectiveTrash(failingPath: failingPath)
        let viewModel = UninstallerViewModel(
            inventoryScanner: InventoryStub(apps: [app]), safetyValidator: ValidatorStub(),
            trashService: trash, runningAppsProvider: RunningAppsStub(openApps: openApps), history: history
        )
        await viewModel.refreshInventory()
        await viewModel.uninstall(app, removingData: removingData)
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
        #expect(entry.items.map(\.allocatedBytes) == [10_000_000, 5_000_000])
        let message = try #require(result.viewModel.feedbackMessage)
        #expect(message.contains("y sus datos están en la Papelera"))
        #expect(message.contains(OrbitByteFormatter.string(fromBytes: 15_000_000)))
        #expect(!result.viewModel.feedbackIsWarning)
        #expect(result.viewModel.apps.isEmpty)
    }

    @Test("«Solo la app» no mueve sus datos, lo dice y registra solo la app")
    func appOnlyKeepsData() async throws {
        let result = try await uninstall(removingData: false)
        #expect(result.moved == [appPath])
        let entry = try #require(await history.entries().first)
        #expect(entry.items.map(\.originalURL.path) == [appPath])
        #expect(entry.items.map(\.allocatedBytes) == [10_000_000])
        let message = try #require(result.viewModel.feedbackMessage)
        #expect(message.contains("Sus datos siguen en tu Mac"))
        #expect(message.contains(OrbitByteFormatter.string(fromBytes: 10_000_000)))
        #expect(!result.viewModel.feedbackIsWarning)
        #expect(result.viewModel.apps.isEmpty)
    }

    @Test("Si la app no tiene datos, el mensaje no los menciona", arguments: [true, false])
    func appWithoutData(removingData: Bool) async throws {
        let result = try await uninstall(removingData: removingData, hasData: false)
        #expect(result.moved == [appPath])
        #expect(result.viewModel.feedbackMessage?.contains("datos") == false)
        #expect(!result.viewModel.feedbackIsWarning)
    }

    @Test("Los restos elegidos se cuentan, y solo se registra lo que se movió")
    func orphansReportOnlyWhatMoved() async throws {
        let orphans = ["uno", "dos", "tres"].map {
            OrphanedLeftover(
                suspectedAppName: $0, identifierHint: $0, locationKind: "Datos",
                url: URL(fileURLWithPath: "/tmp/vm/\($0)"), allocatedBytes: 1_000_000, isSelected: $0 != "tres"
            )
        }
        let trash = SelectiveTrash(failingPath: nil)
        let viewModel = UninstallerViewModel(
            inventoryScanner: InventoryStub(orphans: orphans), safetyValidator: ValidatorStub(blockedPath: "/tmp/vm/dos"),
            trashService: trash, runningAppsProvider: RunningAppsStub(openApps: [:]), history: history
        )
        await viewModel.refreshInventory()
        #expect(viewModel.selectedOrphansCount == 2)
        #expect(viewModel.selectedOrphansBytes == 2_000_000)

        await viewModel.cleanSelectedOrphans()
        #expect(await trash.movedPaths == ["/tmp/vm/uno"])
        let entry = try #require(await history.entries().first)
        #expect(entry.items.map(\.title) == ["uno"])
        #expect(viewModel.orphanedLeftovers.map(\.suspectedAppName) == ["dos", "tres"])
        #expect(viewModel.feedbackMessage?.contains("Protegido") == true)
        #expect(viewModel.feedbackIsWarning)
    }

    @Test("Avisa si los datos de la app no se pudieron mover")
    func reportsRemainingData() async throws {
        let result = try await uninstall(failingPath: dataPath)
        #expect(result.viewModel.apps.isEmpty)
        #expect(result.viewModel.feedbackMessage?.contains("Sin mover: ") == true)
        #expect(await history.entries().first?.items.map(\.originalURL.path) == [appPath])
        #expect(result.viewModel.feedbackIsWarning)
    }

    @Test("No desinstala una app que se abrió después de cargar el inventario")
    func refusesReopenedApp() async throws {
        let result = try await uninstall(openApps: ["com.foo.app": "Foo"])
        #expect(result.moved.isEmpty)
        #expect(result.viewModel.apps.first?.isCurrentlyRunning == true)
    }
}
