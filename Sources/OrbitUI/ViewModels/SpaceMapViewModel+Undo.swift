import Foundation
import OrbitDomain

extension SpaceMapViewModel {
    public var canUndo: Bool { lastEntryID != nil && !isUndoing }

    /// Devuelve a su sitio lo último que se quitó desde el mapa y vuelve a medir la carpeta.
    public func undoLast() async {
        guard let history, let entryID = lastEntryID, !isUndoing else { return }
        isUndoing = true
        defer { isUndoing = false }

        let result = await history.undo(entryID: entryID)
        if !result.restored.isEmpty {
            reloadIfLoaded()
            await onStorageChanged()
        }
        showBanner(result.summary, isWarning: !result.failures.isEmpty)
    }

    public func dismissBanner() { showBanner(nil) }

    /// Un aviso nuevo sustituye al anterior, y con él su «Deshacer».
    func showBanner(_ message: String?, isWarning: Bool = false) {
        statusBanner = message
        bannerIsWarning = isWarning
        lastEntryID = nil
    }
}
