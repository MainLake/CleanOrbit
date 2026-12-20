import Foundation

/// Guarda el historial en este Mac.
public protocol CleanupHistoryStore: Sendable {
    func load() async -> [CleanupHistoryEntry]
    /// Lanza un error si el historial no quedó guardado.
    func save(_ entries: [CleanupHistoryEntry]) async throws
}

/// Devuelve a su sitio original lo que sigue en la Papelera.
public protocol TrashRestorer: Sendable {
    /// Identificadores de los elementos que siguen en la Papelera y son los mismos que enviamos.
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID>
    /// Nunca reemplaza un archivo existente.
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult
}
