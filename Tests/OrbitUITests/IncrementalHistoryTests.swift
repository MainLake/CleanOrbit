import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct Validator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.safeAuto) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .safeAuto }
}

private struct NoApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct NoRestorer: TrashRestorer {
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> { [] }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult { RestoreBatchResult(restored: [], failures: []) }
}

private struct DiskFull: Error {}

private actor FlakyStore: CleanupHistoryStore {
    private(set) var saved: [CleanupHistoryEntry] = []
    private var isBroken = false
    func setBroken(_ value: Bool) { isBroken = value }
    func load() -> [CleanupHistoryEntry] { [] }
    func save(_ entries: [CleanupHistoryEntry]) async throws {
        // Los primeros guardados tardan más: sin orden, uno antiguo pisaría a otro más nuevo.
        try await Task.sleep(for: .milliseconds(max(0, 10 - (entries.first?.items.count ?? 0))))
        if isBroken { throw DiskFull() }
        saved = entries
    }
}

/// Antes de mover cada elemento apunta lo que ya estaba guardado en el historial.
private actor WatchingTrash: TrashService {
    let store: FlakyStore
    private(set) var savedBeforeEachMove: [[String]] = []
    init(store: FlakyStore) { self.store = store }

    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        savedBeforeEachMove.append(await store.saved.flatMap(\.items).map(\.title))
        return TrashBatchResult(
            records: urls.map {
                TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/h/.Trash/\($0.lastPathComponent)"), fileNumber: 1)
            },
            failures: []
        )
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        TrashBatchResult(records: [], failures: [])
    }
}

private struct ThreeCaches: ScannerRule {
    let id = "r"
    let displayName = "r"
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean]
    func scan(context: ScanContext) async -> [CleanupItem] {
        [("A", 30), ("B", 20), ("C", 10)].map { name, bytes in
            CleanupItem(
                ruleID: id, title: name, humanExplanation: "", consequenceNote: "", url: URL(fileURLWithPath: "/h/\(name)"),
                allocatedBytes: Int64(bytes), fileCount: 1, category: category, safetyLevel: .safeAuto
            )
        }
    }
}

@MainActor
@Suite("OrbitUI — Historial al momento y aviso si no se guarda")
struct IncrementalHistoryTests {
    private let store = FlakyStore()
    private let status = HistorySaveStatusViewModel()

    private func makeHistory() -> CleanupHistoryUseCase {
        CleanupHistoryUseCase(store: store, restorer: NoRestorer()) { [status] failed in
            await status.update(lastSaveFailed: failed)
        }
    }

    private func item(_ title: String) -> CleanupHistoryItem {
        CleanupHistoryItem(
            title: title, originalURL: URL(fileURLWithPath: "/h/\(title)"), trashedURL: nil, fileNumber: nil, allocatedBytes: 1
        )
    }

    @Test("Cada elemento queda guardado antes de mover el siguiente, en una sola limpieza")
    func savesAfterEachItem() async {
        let history = makeHistory()
        let trash = WatchingTrash(store: store)
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [ThreeCaches()], safetyValidator: Validator(), runningAppsProvider: NoApps(),
                homeDirectory: URL(fileURLWithPath: "/h")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(
                safetyValidator: Validator(), trashService: trash, runningAppsProvider: NoApps()
            ),
            runningAppsProvider: NoApps(), history: history
        )
        viewModel.startScan()
        for _ in 0..<100 where viewModel.report == nil { try? await Task.sleep(for: .milliseconds(20)) }
        await viewModel.performCleanup(title: "Prueba")

        #expect(await trash.savedBeforeEachMove == [[], ["A"], ["A", "B"]])
        #expect(await store.saved.map(\.title) == ["Prueba"])
        #expect(await store.saved.first?.items.map(\.title) == ["A", "B", "C"])
        #expect(viewModel.canUndoLastCleanup)
        #expect(status.warning == nil)
    }

    @Test("Un fallo al guardar muestra el aviso, que se quita cuando otro guardado funciona")
    func warnsUntilRecovered() async {
        let history = makeHistory()
        await store.setBroken(true)
        let id = await history.record(title: "Desinstalación", items: [item("uno")])
        #expect(id != nil)
        #expect(await history.lastSaveFailed)
        #expect(status.warning != nil)

        await history.record(title: "Otra", items: [item("dos")])
        #expect(status.warning != nil)

        await store.setBroken(false)
        await history.record(title: "Última", items: [item("tres")])
        #expect(status.warning == nil)
        // Lo que no se pudo guardar antes se guarda ahora.
        #expect(await store.saved.map(\.title) == ["Última", "Otra", "Desinstalación"])
    }

    @Test("Guardados simultáneos no pierden elementos")
    func concurrentAppendsKeepEverything() async {
        let history = makeHistory()
        let id = UUID()
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<10 {
                let added = item("\(number)")
                group.addTask { await history.append([added], to: id, title: "Prueba") }
            }
        }
        #expect(await store.saved.map(\.id) == [id])
        #expect(await store.saved.first?.items.count == 10)
    }
}
