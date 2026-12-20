import Foundation

/// Caso de uso: registra cada limpieza real y permite deshacerla.
/// Es un actor para que dos limpiezas seguidas no pisen el historial.
public actor CleanupHistoryUseCase {
    /// Las limpiezas más antiguas se olvidan; sus archivos siguen en la Papelera si no se vació.
    private static let maximumEntries = 100

    private let store: any CleanupHistoryStore
    private let restorer: any TrashRestorer
    private let onSaveStateChanged: @Sendable (_ lastSaveFailed: Bool) async -> Void
    private var cachedEntries: [CleanupHistoryEntry]?
    private var lastSave: Task<Void, Never>?
    /// Si es true, lo último registrado solo está en memoria y se perderá al cerrar la app.
    public private(set) var lastSaveFailed = false

    /// `onSaveStateChanged` avisa cuando un guardado falla y cuando uno posterior lo arregla.
    public init(
        store: any CleanupHistoryStore,
        restorer: any TrashRestorer,
        onSaveStateChanged: @escaping @Sendable (_ lastSaveFailed: Bool) async -> Void = { _ in }
    ) {
        self.store = store
        self.restorer = restorer
        self.onSaveStateChanged = onSaveStateChanged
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
        let entryID = UUID()
        await append(items, to: entryID, title: title)
        return entryID
    }

    /// Añade elementos a una limpieza en curso y los guarda al momento. La primera vez crea la entrada.
    public func append(_ items: [CleanupHistoryItem], to entryID: UUID, title: String) async {
        guard !items.isEmpty else { return }
        var updated = await entries()
        // Tras la espera manda lo que haya en memoria: otra llamada pudo registrar algo.
        updated = cachedEntries ?? updated
        if let index = updated.firstIndex(where: { $0.id == entryID }) {
            updated[index].items += items
        } else {
            updated.insert(CleanupHistoryEntry(id: entryID, title: title, items: items), at: 0)
        }
        cachedEntries = Array(updated.prefix(Self.maximumEntries))
        await save()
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
        await save()
        return result
    }

    /// Los guardados van en fila para que uno antiguo no pise a otro más nuevo ni cambie el aviso.
    private func save() async {
        let previous = lastSave
        let current = Task {
            await previous?.value
            await writeLatestEntries()
        }
        lastSave = current
        await current.value
    }

    private func writeLatestEntries() async {
        var failed = false
        do {
            try await store.save(cachedEntries ?? [])
        } catch {
            failed = true
        }
        guard failed != lastSaveFailed else { return }
        lastSaveFailed = failed
        await onSaveStateChanged(failed)
    }
}
