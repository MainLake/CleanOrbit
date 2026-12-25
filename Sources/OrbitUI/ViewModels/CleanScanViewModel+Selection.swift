import Foundation
import OrbitDomain

/// Qué está marcado para limpiar.
extension CleanScanViewModel {
    public func toggleItem(_ itemID: UUID) {
        guard var current = report,
              let idx = current.items.firstIndex(where: { $0.id == itemID }),
              current.items[idx].canToggleSelection else { return }
        current.items[idx].isSelected.toggle()
        report = current
    }

    public func closeRunningAppAndSelect(_ itemID: UUID) async {
        guard closingItemID == nil, let current = report,
              let target = current.items.first(where: { $0.id == itemID }),
              let bundleID = target.associatedBundleIdentifier else { return }

        closingItemID = itemID
        undoMessage = nil
        let closed = await runningAppsProvider.terminateGracefully(bundleIdentifier: bundleID)
        closingItemID = nil
        guard closed else {
            let name = target.runningAppName ?? target.title
            undoMessage = String(localized: "No se pudo cerrar «\(name)». Revisa si tiene documentos sin guardar.")
            undoIsWarning = true
            return
        }
        guard var updated = report else { return }

        for idx in updated.items.indices where updated.items[idx].associatedBundleIdentifier == bundleID {
            var refreshed = updated.items[idx].withRunningApp(name: nil)
            // Lo demás de la misma app solo se marca si se vuelve a crear; el resto lo decide el usuario.
            refreshed.isSelected = refreshed.id == itemID || refreshed.safetyLevel == .safeAuto
            updated.items[idx] = refreshed
        }
        report = updated
    }

    public func selectOnlySafeAuto() {
        guard var current = report else { return }
        for idx in current.items.indices {
            let item = current.items[idx]
            current.items[idx].isSelected = (item.safetyLevel == .safeAuto && !item.isAppCurrentlyRunning)
        }
        report = current
    }

    public func setCategorySelection(_ category: CleanupCategory, isSelected: Bool) {
        guard var current = report else { return }
        for idx in current.items.indices where current.items[idx].category == category {
            if isSelected && current.items[idx].isAppCurrentlyRunning { continue }
            current.items[idx].isSelected = isSelected
        }
        report = current
    }

    /// Quita lo limpiado de la lista actual, con lo que hubiera dentro, y conserva lo que el usuario marcó mientras tanto.
    func removeCleaned(_ cleaned: [CleanupItem]) {
        guard var current = report else { return }
        let ids = Set(cleaned.map(\.id))
        current.items.removeAll { item in
            ids.contains(item.id) || cleaned.contains { item.isInside($0) }
        }
        report = current
    }
}
