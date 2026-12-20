import Foundation

/// Caso de uso: registra cada limpieza real y permite deshacerla.
/// Es un actor para que dos limpiezas seguidas no pisen el historial.
public actor CleanupHistoryUseCase {
    /// Las limpiezas más antiguas se olvidan; sus archivos siguen en la Papelera si no se vació.
    private static let maximumEntries = 100

    private let store: any CleanupHistoryStore
    private let restorer: any TrashRestorer
    private var cachedEntries: [CleanupHistoryEntry]?

    public init(store: any CleanupHistoryStore, restorer: any TrashRestorer) {
        self.store = store
        self.restorer = restorer
    }

    /// De la más reciente a la más antigua.
    public func entries() async -> [CleanupHistoryEntry] {
        if let cachedEntries { return cachedEntries }
        let loaded = await store.load()
        // Otra llamada pudo cargarlo, o registrar algo, mientras se leía el disco.
        if let cachedEntries { return cachedEntries }
        cachedEntries = loaded
        return loaded
    }

    /// Devuelve el identificador de la limpieza, o nil si no hubo nada que registrar.
    @discardableResult
    public func record(title: String, items: [CleanupHistoryItem]) async -> UUID? {
        guard !items.isEmpty else { return nil }
        _ = await entries()
        let entry = CleanupHistoryEntry(title: title, items: items)
        let updated = Array(([entry] + (cachedEntries ?? [])).prefix(Self.maximumEntries))
        cachedEntries = updated
        await store.save(updated)
        return entry.id
    }

    public func restorableItemIDs() async -> Set<UUID> {
        let pending = await entries().flatMap(\.items).filter { !$0.isRestored && $0.trashedURL != nil }
        return await restorer.itemsStillInTrash(pending)
    }

    /// Deshace una limpieza completa, o solo los elementos indicados.
    public func undo(entryID: UUID, itemIDs: Set<UUID>? = nil) async -> RestoreBatchResult {
        guard let entry = await entries().first(where: { $0.id == entryID }) else {
            return RestoreBatchResult(restored: [], failures: [])
        }
        let pending = entry.items.filter { item in
            !item.isRestored && item.trashedURL != nil && itemIDs?.contains(item.id) ?? true
        }
        // En orden inverso: una carpeta vuelve antes que lo que se sacó de dentro de ella.
        let result = await restorer.restore(pending.reversed())
        let restoredIDs = Set(result.restored.map(\.id))
        guard !restoredIDs.isEmpty, var updated = cachedEntries,
              let index = updated.firstIndex(where: { $0.id == entryID }) else { return result }

        for itemIndex in updated[index].items.indices where restoredIDs.contains(updated[index].items[itemIndex].id) {
            updated[index].items[itemIndex].isRestored = true
        }
        cachedEntries = updated
        await store.save(updated)
        return result
    }
}
