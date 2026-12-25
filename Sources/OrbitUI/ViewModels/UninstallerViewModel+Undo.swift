import Foundation
import OrbitDomain

extension UninstallerViewModel {
    public var canUndo: Bool { lastEntryID != nil && !isUndoing }

    /// Devuelve lo último que se quitó desde aquí y actualiza las listas.
    public func undoLast() async {
        guard let history, let entryID = lastEntryID, !isUndoing else { return }
        isUndoing = true
        defer { isUndoing = false }

        let result = await history.undo(entryID: entryID)
        if !result.restored.isEmpty {
            await refreshInventory()
            await onStorageChanged()
        }
        showFeedback(result.summary, isWarning: !result.failures.isEmpty)
    }

    public func dismissFeedback() { showFeedback(nil) }

    /// Carpeta de la app, solo si hay otra con el mismo nombre y no se podrían distinguir.
    public func distinguishingFolder(of app: InstalledAppRecord) -> String? {
        guard apps.contains(where: { $0.id != app.id && $0.displayName == app.displayName }) else { return nil }
        return (app.bundleURL.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }

    /// Un aviso nuevo sustituye al anterior, y con él su «Deshacer».
    func showFeedback(_ message: String?, isWarning: Bool = false) {
        feedbackMessage = message
        feedbackIsWarning = isWarning
        lastEntryID = nil
    }
}
