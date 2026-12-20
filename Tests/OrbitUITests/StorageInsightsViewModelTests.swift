import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct PersonalFileValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .blocked(reason: "Protegido") }
    func validatePersonalFileRemoval(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .protected }
}

private actor TrashSpy: TrashService {
    private(set) var moved: [String] = []
    func moveToTrash(urls: [URL]) -> TrashBatchResult {
        moved += urls.map(\.path)
        return TrashBatchResult(
            records: urls.map { TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/t/.Trash/v"), fileNumber: 1) },
            failures: []
        )
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private actor NoStore: CleanupHistoryStore {
    func load() -> [CleanupHistoryEntry] { [] }
    func save(_ entries: [CleanupHistoryEntry]) {}
}

private struct RestoreAll: TrashRestorer {
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> { Set(items.map(\.id)) }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult { RestoreBatchResult(restored: items, failures: []) }
}

private struct TwoVideos: StorageInsightsProvider {
    func findInsights() async -> [StorageInsight] {
        [("grande", 20), ("menor", 10)].map { name, bytes in
            StorageInsight(
                id: name, kind: .personalFile, title: name, advice: "", allocatedBytes: Int64(bytes),
                url: URL(fileURLWithPath: "/t/Desktop/\(name)")
            )
        }
    }
}

@MainActor
@Suite("OrbitUI — Archivos grandes")
struct StorageInsightsViewModelTests {
    @Test("Pide confirmación, mueve solo ese archivo y Deshacer lo devuelve a la lista")
    func confirmsMovesAndUndoes() async throws {
        let trash = TrashSpy()
        let history = CleanupHistoryUseCase(store: NoStore(), restorer: RestoreAll())
        let viewModel = StorageInsightsViewModel(
            provider: TwoVideos(),
            trashFile: TrashPersonalFileUseCase(safetyValidator: PersonalFileValidator(), trashService: trash, history: history)
        )
        viewModel.load()
        for _ in 0..<100 where viewModel.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        let video = try #require(viewModel.insights.first)

        viewModel.pendingConfirmation = video
        #expect(await trash.moved.isEmpty)

        await viewModel.moveToTrash(video)
        #expect(await trash.moved == ["/t/Desktop/grande"])
        #expect(viewModel.insights.map(\.title) == ["menor"])
        #expect(await history.entries().map(\.title) == ["Archivo: grande"])
        #expect(viewModel.canUndo)

        await viewModel.undoLast()
        #expect(viewModel.insights.map(\.title) == ["grande", "menor"])
        #expect(!viewModel.canUndo)
        #expect(!viewModel.feedbackIsWarning)
    }
}
