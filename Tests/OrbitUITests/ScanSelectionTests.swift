import Foundation
import OrbitDomain
@testable import OrbitUI
import Testing

private struct AllowAll: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct Spotify: RunningAppsProvider {
    var isOpen = true
    var closes = true
    func runningApplicationsByBundleID() -> [String: String] { isOpen ? ["com.spotify.client": "Spotify"] : [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { closes }
}

/// Se queda a medias hasta que la prueba lo deja seguir.
private actor PausedTrash: TrashService {
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var isWaiting = false
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        isWaiting = true
        await withCheckedContinuation { gate = $0 }
        return TrashBatchResult(trashedURLs: urls, failures: [])
    }
    func resume() { gate?.resume(); gate = nil }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private struct SpotifyRule: ScannerRule {
    let id = "r", displayName = "r"
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean]
    func scan(context: ScanContext) async -> [CleanupItem] {
        [("Cache", SafetyLevel.safeAuto), ("Otra", .safeAuto), ("PersistentCache", .reviewRequired)].map { name, level in
            CleanupItem(
                ruleID: id, title: name, humanExplanation: "", consequenceNote: "", url: URL(fileURLWithPath: "/t/\(name)"),
                allocatedBytes: 10, fileCount: 1, category: category, safetyLevel: level, associatedBundleIdentifier: "com.spotify.client"
            )
        }
    }
}

@MainActor
@Suite("OrbitUI — Qué queda marcado")
struct ScanSelectionTests {
    private func scanned(trash: any TrashService = PausedTrash(), isOpen: Bool = true, closes: Bool = true) async throws -> CleanScanViewModel {
        let apps = Spotify(isOpen: isOpen, closes: closes)
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [SpotifyRule()], safetyValidator: AllowAll(), runningAppsProvider: apps, homeDirectory: URL(fileURLWithPath: "/t")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(safetyValidator: AllowAll(), trashService: trash, runningAppsProvider: apps),
            runningAppsProvider: apps
        )
        viewModel.startScan()
        await viewModel.waitUntilFinished()
        return viewModel
    }

    private func marked(_ viewModel: CleanScanViewModel) -> Set<String> {
        Set((viewModel.report?.items ?? []).filter(\.isSelected).map(\.title))
    }

    @Test("Cerrar y marcar no marca lo que el usuario debe revisar, salvo que sea lo que pulsó")
    func closingDoesNotSelectRiskyItems() async throws {
        let viewModel = try await scanned()
        #expect(marked(viewModel).isEmpty)
        let safe = try #require(viewModel.report?.items.first { $0.title == "Cache" })
        await viewModel.closeRunningAppAndSelect(safe.id)
        #expect(marked(viewModel) == ["Cache", "Otra"])

        let other = try await scanned()
        let risky = try #require(other.report?.items.first { $0.title == "PersistentCache" })
        await other.closeRunningAppAndSelect(risky.id)
        #expect(marked(other).contains("PersistentCache"))
    }

    @Test("Durante una limpieza no se puede analizar y se respeta lo que el usuario cambia")
    func cleaningKeepsLiveChanges() async throws {
        let trash = PausedTrash()
        let viewModel = try await scanned(trash: trash, isOpen: false)
        let items = try #require(viewModel.report?.items)
        let other = try #require(items.first { $0.title == "Otra" })
        let risky = try #require(items.first { $0.title == "PersistentCache" })
        viewModel.toggleItem(other.id)
        #expect(marked(viewModel) == ["Cache"])

        let cleaning = Task { await viewModel.performCleanup() }
        for _ in 0..<200 where await !trash.isWaiting { try await Task.sleep(for: .milliseconds(5)) }
        viewModel.startScan()
        #expect(!viewModel.isScanning)
        viewModel.toggleItem(risky.id)
        await trash.resume()
        await cleaning.value
        #expect(viewModel.report?.items.map(\.title).sorted() == ["Otra", "PersistentCache"])
        #expect(marked(viewModel) == ["PersistentCache"])
    }

    @Test("Lo de una app abierta no se puede marcar: no se limpiaría y el total mentiría")
    func openAppItemsStayUnselected() async throws {
        let viewModel = try await scanned()
        let item = try #require(viewModel.report?.items.first)
        #expect(!item.canToggleSelection)
        viewModel.toggleItem(item.id)
        #expect(viewModel.report?.selectedBytes == 0)

        await viewModel.closeRunningAppAndSelect(item.id)
        viewModel.toggleItem(item.id)
        #expect(!marked(viewModel).contains(item.title))
        viewModel.toggleItem(item.id)
        #expect(marked(viewModel).contains(item.title))
    }

    @Test("Si la app no se cierra, se explica y no se marca nada")
    func explainsAppThatStaysOpen() async throws {
        let viewModel = try await scanned(closes: false)
        let item = try #require(viewModel.report?.items.first)
        await viewModel.closeRunningAppAndSelect(item.id)
        #expect(marked(viewModel).isEmpty)
        #expect(viewModel.undoIsWarning)
        #expect(viewModel.undoMessage?.contains("Spotify") == true)
        #expect(viewModel.closingItemID == nil)
    }

    @Test("Lo que no se pudo limpiar se nombra igual que en la lista")
    func failuresUseListNames() async throws {
        let viewModel = try await scanned()
        #expect(viewModel.displayName(of: URL(fileURLWithPath: "/t/Cache")) == "Cache")
        #expect(viewModel.displayName(of: URL(fileURLWithPath: "/otra/com.foo")) == "com.foo")
    }
}
