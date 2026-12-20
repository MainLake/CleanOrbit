import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct Validator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { url.path.contains("/.Trash/") }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct NoApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private actor TrashSpy: TrashService {
    private(set) var moved: [String] = []
    private(set) var purged: [String] = []
    private(set) var expectedNumbers: [UInt64?] = []
    func moveToTrash(urls: [URL]) -> TrashBatchResult {
        moved += urls.map(\.lastPathComponent)
        return TrashBatchResult(
            records: urls.map {
                TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/t/.Trash/\($0.lastPathComponent)"), fileNumber: 42)
            },
            failures: []
        )
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) -> TrashBatchResult {
        expectedNumbers += targets.map(\.expectedFileNumber)
        purged += targets.map(\.url.lastPathComponent)
        return TrashBatchResult(trashedURLs: targets.map(\.url), failures: [])
    }
}

private actor Store: CleanupHistoryStore {
    let initial: [CleanupHistoryEntry]
    init(_ initial: [CleanupHistoryEntry]) { self.initial = initial }
    func load() -> [CleanupHistoryEntry] { initial }
    func save(_ entries: [CleanupHistoryEntry]) {}
}

private struct Restorer: TrashRestorer {
    let trash: TrashSpy
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> {
        let purged = await trash.purged
        return Set(items.filter { !purged.contains($0.originalURL.lastPathComponent) }.map(\.id))
    }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult { RestoreBatchResult(restored: items, failures: []) }
}

private struct Disk: DiskMetricsProvider {
    func fetchStartupDiskOverview() async throws -> DiskOverview {
        DiskOverview(volumeName: "HD", totalCapacityBytes: 1000, availableBytes: 100, availableIncludingPurgeableBytes: 100)
    }
    func hasFullDiskAccess() -> Bool { true }
}

private struct Rule: ScannerRule {
    let id = "r"
    let displayName = "r"
    let category: CleanupCategory = .projectArtifacts
    let supportedModes: Set<ScanMode> = [.deepClean]
    func scan(context: ScanContext) async -> [CleanupItem] {
        [
            item("cache", 10, .appCaches, .safeAuto), item("vieja", 50, .trashCan),
            item("viejo", 30, .projectArtifacts, used: .distantPast), item("activo", 20, .projectArtifacts, used: Date()),
            item("sin-fecha", 5, .projectArtifacts)
        ]
    }
    private func item(
        _ name: String, _ bytes: Int64, _ category: CleanupCategory, _ level: SafetyLevel = .reviewRequired, used: Date? = nil
    ) -> CleanupItem {
        CleanupItem(
            ruleID: id, title: name, humanExplanation: "", consequenceNote: "",
            url: URL(fileURLWithPath: category == .trashCan ? "/t/.Trash/\(name)" : "/t/\(name)"),
            allocatedBytes: bytes, fileCount: 1, category: category, safetyLevel: level, lastUsedAt: used
        )
    }
}

@MainActor
@Suite("OrbitUI — Recupera espacio")
struct RecoveryViewModelTests {
    private let trash = TrashSpy()

    private func makeViewModel(history entries: [CleanupHistoryEntry] = []) -> RecoveryViewModel {
        let execute = ExecuteCleanupUseCase(safetyValidator: Validator(), trashService: trash, runningAppsProvider: NoApps())
        let history = CleanupHistoryUseCase(store: Store(entries), restorer: Restorer(trash: trash))
        let scan = CleanScanViewModel(
            mode: .deepClean,
            runScanUseCase: RunScanUseCase(
                rules: [Rule()], safetyValidator: Validator(), runningAppsProvider: NoApps(), homeDirectory: URL(fileURLWithPath: "/t")
            ),
            executeCleanupUseCase: execute, runningAppsProvider: NoApps(), history: history
        )
        return RecoveryViewModel(scan: scan, history: history, executeCleanupUseCase: execute, diskMetricsProvider: Disk())
    }

    @Test("Va de lo que más ocupa a lo que menos, con la Papelera al final, y solo recomienda lo que lleva tiempo sin usarse")
    func ordersStepsAndSuggestsOnlyUnusedProjects() async {
        let viewModel = makeViewModel()
        await viewModel.start()
        #expect(viewModel.steps == [.projects, .temporary, .trash])
        #expect(viewModel.phase == .step(.projects))
        #expect(viewModel.recoverableAtStart == 115)
        #expect(viewModel.selectedBytes(in: .projects) == 0)

        viewModel.selectSuggestions(in: .projects)
        #expect(viewModel.items(in: .projects).filter(\.isSelected).map(\.title) == ["viejo"])
    }

    @Test("Cada paso limpia solo lo suyo y Liberar borra solo lo de este recorrido")
    func cleansOnlyTheCurrentStepAndPurgesOnlyThisSession() async {
        let earlier = CleanupHistoryEntry(
            date: Date().addingTimeInterval(-3600), title: "Antes",
            items: [CleanupHistoryItem(
                title: "anterior", originalURL: URL(fileURLWithPath: "/t/anterior"),
                trashedURL: URL(fileURLWithPath: "/t/.Trash/anterior"), fileNumber: nil, allocatedBytes: 7
            )]
        )
        let viewModel = makeViewModel(history: [earlier])
        await viewModel.start()
        viewModel.selectSuggestions(in: .projects)
        await viewModel.requestCleanup(of: .projects)
        #expect(await trash.moved == ["viejo"])

        await viewModel.advance()
        #expect(viewModel.phase == .step(.temporary))
        await viewModel.advance()
        await viewModel.advance()
        #expect(viewModel.phase == .summary)
        #expect(viewModel.cleanedBytes == 30)
        #expect(await trash.purged.isEmpty)

        await viewModel.purgePendingTrash()
        #expect(await trash.purged == ["viejo"])
        #expect(await trash.expectedNumbers == [42])
        #expect(viewModel.pendingTrash.isEmpty)
        #expect(!viewModel.scan.canUndoLastCleanup)
    }

    @Test("La Papelera se confirma antes, y lo devuelto deja de contar")
    func trashNeedsConfirmationAndUndoIsDiscounted() async throws {
        let viewModel = makeViewModel()
        await viewModel.start()
        let old = try #require(viewModel.items(in: .trash).first)
        viewModel.scan.toggleItem(old.id)
        await viewModel.requestCleanup(of: .trash)
        #expect(viewModel.isConfirmingTrashStep)
        #expect(await trash.purged.isEmpty)

        viewModel.selectSuggestions(in: .projects)
        await viewModel.requestCleanup(of: .projects)
        await viewModel.scan.undoLastCleanup()
        await viewModel.refreshTotals()
        #expect(viewModel.cleanedBytes == 0)
        #expect(viewModel.pendingTrash.isEmpty)
    }

    @Test("Con la simulación activada no se mueve nada")
    func simulationMovesNothing() async {
        let viewModel = makeViewModel()
        await viewModel.start()
        viewModel.scan.isDryRunEnabled = true
        viewModel.selectSuggestions(in: .projects)
        await viewModel.requestCleanup(of: .projects)
        #expect(await trash.moved.isEmpty)
        #expect(viewModel.cleanedBytes == 0)
    }
}
