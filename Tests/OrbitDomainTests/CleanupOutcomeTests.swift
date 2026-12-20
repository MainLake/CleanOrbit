import Foundation
import OrbitDomain
import Testing

private struct TrashValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.safeAuto) }
    func isInsideUserTrash(_ url: URL) -> Bool { url.path.contains("/.Trash/") }
    func classify(url: URL) -> SafetyLevel { .safeAuto }
}

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

/// Mueve o borra todo salvo los nombres indicados.
private struct PartialTrash: TrashService {
    var failingMoves: Set<String> = []
    var failingPurges: Set<String> = []

    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        split(urls, failing: failingMoves) { URL(fileURLWithPath: "/tmp/o/.Trash/\($0.lastPathComponent)") }
    }

    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        split(targets.map(\.url), failing: failingPurges) { _ in nil }
    }

    private func split(_ urls: [URL], failing: Set<String>, destination: (URL) -> URL?) -> TrashBatchResult {
        TrashBatchResult(
            records: urls.filter { !failing.contains($0.lastPathComponent) }
                .map { TrashedItemRecord(originalURL: $0, trashedURL: destination($0)) },
            failures: urls.filter { failing.contains($0.lastPathComponent) }
                .map { TrashItemFailure(url: $0, humanReason: "Sin permiso") }
        )
    }
}

@Suite("OrbitDomain — Cifras y resultado reales")
struct CleanupOutcomeTests {
    private let items = [("A", Int64(100)), ("B", Int64(40))].map { name, bytes in
        CleanupItem(
            ruleID: "r", title: name, humanExplanation: "", consequenceNote: "",
            url: URL(fileURLWithPath: "/tmp/o/Caches/\(name)"), allocatedBytes: bytes, fileCount: 1,
            category: .appCaches, safetyLevel: .safeAuto
        )
    }

    private func useCase(_ trash: PartialTrash) -> ExecuteCleanupUseCase {
        ExecuteCleanupUseCase(safetyValidator: TrashValidator(), trashService: trash, runningAppsProvider: NoRunningApps())
    }

    @Test("Un vaciado parcial solo cuenta lo borrado, deja el resto pendiente y permite reintentar")
    func partialPurgeCountsOnlyDeletedBytes() async {
        let failing = useCase(PartialTrash(failingPurges: ["B"]))
        let moved = await failing.execute(items: items)
        #expect(moved.outcome == .movedToTrash)

        let partial = await failing.purgePendingTrash(from: moved)
        #expect(partial.physicallyFreedBytes == 100)
        #expect(partial.bytesPendingInTrash == 40)
        #expect(partial.failures.count == 1)
        #expect(partial.outcome == .movedToTrash)

        let retried = await useCase(PartialTrash()).purgePendingTrash(from: partial)
        #expect(retried.physicallyFreedBytes == 140)
        #expect(retried.failures.isEmpty)
        #expect(retried.outcome == .freed)
    }

    @Test("Si todo falla, el resultado no es un éxito")
    func totalFailureIsNotSuccess() async {
        let result = await useCase(PartialTrash(failingMoves: ["A", "B"])).execute(items: items)
        #expect(result.outcome == .nothingCleaned)
        #expect(result.freedBytes == 0)
        #expect(result.failures.count == 2)
    }

    @Test("Liberar al instante también cuenta solo lo borrado")
    func immediateFreeingCountsOnlyDeletedBytes() async {
        let result = await useCase(PartialTrash(failingPurges: ["B"]))
            .execute(items: items, options: CleanupExecutionOptions(freeSpaceImmediately: true))
        #expect(result.physicallyFreedBytes == 100)
        #expect(result.bytesPendingInTrash == 40)
    }
}
