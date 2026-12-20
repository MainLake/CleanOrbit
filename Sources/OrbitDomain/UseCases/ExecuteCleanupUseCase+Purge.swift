import Foundation

public extension ExecuteCleanupUseCase {
    /// Vacía de la Papelera solo lo que CleanOrbit acaba de enviar y suma únicamente los bytes borrados de verdad.
    /// Lo que falle sigue pendiente para poder reintentarlo.
    func purgePendingTrash(from result: CleanupExecutionResult) async -> CleanupExecutionResult {
        let eligible = result.pendingTrashItems.filter { safetyValidator.isInsideUserTrash($0.url) }
        guard !eligible.isEmpty else { return result }

        let purge = await trashService.permanentlyDeleteFromTrash(
            eligible.map { TrashDeletionTarget(url: $0.url, expectedFileNumber: $0.fileNumber) }
        )
        let deletedPaths = Set(purge.trashedURLs.map(\.standardizedFileURL.path))
        let failedPaths = Set(purge.failures.map(\.url.standardizedFileURL.path))
        let deletedBytes = eligible
            .filter { deletedPaths.contains($0.url.standardizedFileURL.path) }
            .reduce(Int64(0)) { $0 + $1.allocatedBytes }

        return CleanupExecutionResult(
            isDryRun: false,
            cleanedItemIDs: result.cleanedItemIDs,
            freedBytes: result.freedBytes,
            physicallyFreedBytes: result.physicallyFreedBytes + deletedBytes,
            pendingTrashItems: result.pendingTrashItems.filter {
                failedPaths.contains($0.url.standardizedFileURL.path)
            },
            skippedReasons: result.skippedReasons,
            // Un reintento sustituye los errores anteriores de los mismos archivos.
            failures: result.failures.filter { old in !eligible.contains { $0.url == old.url } } + purge.failures,
            historyItems: result.historyItems
        )
    }
}
