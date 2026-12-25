import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct TrashAwareValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { url.path.contains("/.Trash/") }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct TrashedFileRule: ScannerRule {
    let id = "trash.rule"
    let displayName = "Papelera"
    let category: CleanupCategory = .trashCan
    let supportedModes: Set<ScanMode> = [.smartClean]

    func scan(context: ScanContext) async -> [CleanupItem] {
        [CleanupItem(
            ruleID: id, title: "Foto", humanExplanation: "", consequenceNote: "",
            url: URL(fileURLWithPath: "/tmp/vm/.Trash/Foto.jpg"), allocatedBytes: 100, fileCount: 1,
            category: .trashCan, safetyLevel: .reviewRequired
        )]
    }
}

private struct CacheFileRule: ScannerRule {
    let id = "cache.rule"
    let displayName = "Caché"
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean]

    func scan(context: ScanContext) async -> [CleanupItem] {
        [CleanupItem(
            ruleID: id, title: "Caché", humanExplanation: "", consequenceNote: "",
            url: URL(fileURLWithPath: "/tmp/vm/cache"), allocatedBytes: 100, fileCount: 1,
            category: .appCaches, safetyLevel: .safeAuto
        )]
    }
}

private actor MemoryHistoryStore: CleanupHistoryStore {
    private var entries: [CleanupHistoryEntry] = []
    func load() -> [CleanupHistoryEntry] { entries }
    func save(_ entries: [CleanupHistoryEntry]) { self.entries = entries }
}

private struct AcceptingRestorer: TrashRestorer {
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> { Set(items.map(\.id)) }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult {
        RestoreBatchResult(restored: items, failures: [])
    }
}

private actor DeletionRecorder: TrashService {
    private(set) var deleted: [URL] = []
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        TrashBatchResult(
            records: urls.map {
                TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/tmp/vm/.Trash/\($0.lastPathComponent)"))
            },
            failures: []
        )
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        deleted += targets.map(\.url)
        return TrashBatchResult(trashedURLs: targets.map(\.url), failures: [])
    }
}

@MainActor
@Suite("OrbitUI — Confirmación de borrado definitivo")
struct PermanentDeletionTests {
    private let trash = DeletionRecorder()

    private func scannedViewModel() async throws -> CleanScanViewModel {
        let validator = TrashAwareValidator()
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [TrashedFileRule()], safetyValidator: validator, runningAppsProvider: NoRunningApps(),
                homeDirectory: URL(fileURLWithPath: "/tmp/vm")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(
                safetyValidator: validator, trashService: trash, runningAppsProvider: NoRunningApps()
            ),
            runningAppsProvider: NoRunningApps()
        )
        viewModel.startScan()
        for _ in 0..<100 where viewModel.report == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        _ = try #require(viewModel.report)
        viewModel.setCategorySelection(.trashCan, isSelected: true)
        return viewModel
    }

    @Test("Limpiar la Papelera pide confirmación y no borra nada hasta recibirla")
    func asksBeforeDeleting() async throws {
        let viewModel = try await scannedViewModel()
        await viewModel.requestCleanup()
        #expect(viewModel.isAwaitingPermanentDeletionConfirmation)
        #expect(await trash.deleted.isEmpty)

        await viewModel.performCleanup(permanentDeletionConfirmed: true)
        #expect(await trash.deleted.count == 1)
    }

    @Test("Liberar lo recién limpiado también pide confirmación")
    func asksBeforeEmptyingPendingTrash() async throws {
        let validator = TrashAwareValidator()
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [CacheFileRule()], safetyValidator: validator, runningAppsProvider: NoRunningApps(),
                homeDirectory: URL(fileURLWithPath: "/tmp/vm")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(
                safetyValidator: validator, trashService: trash, runningAppsProvider: NoRunningApps()
            ),
            runningAppsProvider: NoRunningApps()
        )
        viewModel.startScan()
        for _ in 0..<100 where viewModel.report == nil { try await Task.sleep(for: .milliseconds(20)) }
        await viewModel.performCleanup()

        viewModel.requestEmptyPendingTrash()
        #expect(viewModel.isAwaitingPendingTrashConfirmation)
        #expect(await trash.deleted.isEmpty)

        await viewModel.emptyPendingTrashNow()
        #expect(await trash.deleted.map(\.path) == ["/tmp/vm/.Trash/cache"])
    }

    @Test("Deshacer devuelve el elemento a la lista, sin marcar, y ya no queda pendiente de borrar")
    func undoReturnsItemToList() async throws {
        let validator = TrashAwareValidator()
        let history = CleanupHistoryUseCase(store: MemoryHistoryStore(), restorer: AcceptingRestorer())
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [CacheFileRule()], safetyValidator: validator, runningAppsProvider: NoRunningApps(),
                homeDirectory: URL(fileURLWithPath: "/tmp/vm")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(
                safetyValidator: validator, trashService: trash, runningAppsProvider: NoRunningApps()
            ),
            runningAppsProvider: NoRunningApps(),
            history: history
        )
        viewModel.startScan()
        for _ in 0..<100 where viewModel.report == nil { try await Task.sleep(for: .milliseconds(20)) }

        viewModel.isDryRunEnabled = true
        await viewModel.performCleanup()
        #expect(await history.entries().isEmpty)
        #expect(!viewModel.canUndoLastCleanup)

        viewModel.isDryRunEnabled = false
        await viewModel.performCleanup()
        #expect(viewModel.report?.items.isEmpty == true)
        #expect(await history.entries().first?.items.map(\.title) == ["Caché"])

        await viewModel.undoLastCleanup()
        #expect(viewModel.report?.items.map(\.title) == ["Caché"])
        #expect(viewModel.report?.selectedCount == 0)
        #expect(viewModel.lastCleanupResult == nil)
        #expect(!viewModel.undoIsWarning)

        await viewModel.emptyPendingTrashNow()
        #expect(await trash.deleted.isEmpty)
    }

    @Test("Sin confirmación, el caso de uso omite la Papelera aunque se invoque directamente")
    func useCaseRefusesWithoutConfirmation() async throws {
        let viewModel = try await scannedViewModel()
        await viewModel.performCleanup()
        #expect(await trash.deleted.isEmpty)
        #expect(viewModel.lastCleanupResult?.skippedReasons.count == 1)
    }

    @Test("La simulación no pide confirmación ni borra")
    func dryRunNeedsNoConfirmation() async throws {
        let viewModel = try await scannedViewModel()
        viewModel.isDryRunEnabled = true
        await viewModel.requestCleanup()
        #expect(!viewModel.isAwaitingPermanentDeletionConfirmation)
        #expect(await trash.deleted.isEmpty)
        #expect(viewModel.lastCleanupResult?.freedBytes == 100)
    }
}
