import Foundation
import OrbitDomain

extension CleanScanViewModel {
    public var canUndoLastCleanup: Bool {
        guard let last = lastCleanupResult else { return false }
        return lastHistoryEntryID != nil && !last.pendingTrashItems.isEmpty
    }

    /// Devuelve a su sitio lo que esta limpieza envió a la Papelera.
    public func undoLastCleanup() async {
        guard canUndoLastCleanup, let history, let entryID = lastHistoryEntryID, !isCleaning else { return }
        isCleaning = true
        defer { isCleaning = false }

        let result = await history.undo(entryID: entryID)
        undoMessage = result.summary
        undoIsWarning = !result.failures.isEmpty
        applyRestored(result.restored)
        if !result.restored.isEmpty { await onStorageChanged() }
    }

    /// Lo devuelto reaparece en la lista, sin marcar, y deja de estar pendiente de borrado definitivo.
    public func applyRestored(_ restored: [CleanupHistoryItem]) {
        let ids = Set(restored.map(\.id))
        let returning = lastCleanedItems.filter { ids.contains($0.id) }
        guard !returning.isEmpty else { return }

        lastCleanedItems.removeAll { ids.contains($0.id) }
        if var current = report {
            current.items += returning.map { item in
                var copy = item
                copy.isSelected = false
                return copy
            }
            current.items.sort { $0.allocatedBytes > $1.allocatedBytes }
            report = current
        }
        lastCleanupResult = lastCleanupResult?.removingRestored(restored)
    }
}
