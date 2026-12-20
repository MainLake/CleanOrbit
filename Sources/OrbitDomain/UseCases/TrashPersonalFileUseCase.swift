import Foundation

/// Caso de uso: envía a la Papelera un archivo personal que el usuario eligió y confirmó, y lo registra para deshacerlo.
public struct TrashPersonalFileUseCase: Sendable {
    public enum Outcome: Sendable, Equatable {
        case trashed(CleanupHistoryItem, entryID: UUID?)
        case failed(reason: String)
    }

    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let history: CleanupHistoryUseCase

    public init(
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        history: CleanupHistoryUseCase
    ) {
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.history = history
    }

    public func execute(_ insight: StorageInsight) async -> Outcome {
        guard insight.kind == .personalFile, let url = insight.url else {
            return .failed(reason: String(localized: "Solo se pueden enviar archivos tuyos."))
        }
        if case .blocked(let reason) = safetyValidator.validatePersonalFileRemoval(of: url) {
            return .failed(reason: reason)
        }

        let result = await trashService.moveToTrash(urls: [url])
        guard let record = result.records.first else {
            return .failed(reason: result.failures.first?.humanReason ?? String(localized: "El archivo ya no está ahí."))
        }
        let item = CleanupHistoryItem(title: insight.title, record: record, allocatedBytes: insight.allocatedBytes)
        return .trashed(item, entryID: await history.record(title: String(localized: "Archivo: \(insight.title)"), items: [item]))
    }

    public func undo(entryID: UUID) async -> RestoreBatchResult {
        await history.undo(entryID: entryID)
    }
}
