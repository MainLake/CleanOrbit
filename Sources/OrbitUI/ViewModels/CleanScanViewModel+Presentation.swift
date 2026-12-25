import Foundation
import OrbitDomain

/// Estado derivado que consumen las vistas de limpieza.
extension CleanScanViewModel {
    public var ringState: OrbitalRingView.VisualState {
        if isScanning {
            return .scanning(progress: scanProgress, liveBytes: liveDiscoveredBytes)
        }
        if let result = lastCleanupResult, (report?.items.isEmpty ?? true) {
            return .cleaned(freedBytes: result.freedBytes, wasDryRun: result.isDryRun)
        }
        if let report {
            return .ready(selectedBytes: report.selectedBytes, totalBytes: report.totalDiscoveredBytes)
        }
        return .idle
    }

    public var groupedCategories: [(category: CleanupCategory, items: [CleanupItem], totalBytes: Int64)] {
        guard let report else { return [] }
        return CleanupCategory.allCases.compactMap { category in
            let matching = report.items(in: category)
            guard !matching.isEmpty else { return nil }
            let sum = matching.reduce(0) { $0 + $1.allocatedBytes }
            return (category, matching, sum)
        }
        .sorted { $0.totalBytes > $1.totalBytes }
    }

    /// Elementos marcados que ya están en la Papelera y se borrarían para siempre.
    public var selectedTrashItems: [CleanupItem] {
        report?.items(in: .trashCan).filter(\.isSelected) ?? []
    }

    /// Punto de entrada del botón "Limpiar": pide confirmación si algo se borraría definitivamente.
    public func requestCleanup() async {
        if !isDryRunEnabled && !selectedTrashItems.isEmpty {
            isAwaitingPermanentDeletionConfirmation = true
        } else {
            await performCleanup()
        }
    }

    /// Punto de entrada del botón "Liberar": solo pide confirmación, no borra nada.
    public func requestEmptyPendingTrash() {
        guard let last = lastCleanupResult, !last.pendingTrashLocations.isEmpty, !isCleaning else { return }
        isAwaitingPendingTrashConfirmation = true
    }

    /// Lo que ocupa espacio y no se ofrece limpiar, sin repetir lo que ya está en la lista.
    public var visibleInsights: [StorageInsight] {
        guard let report, let insights else { return [] }
        return insights.insights.compactMap { $0.excluding(report.items, minimumBytes: 1_000_000_000) }
    }

    /// El mismo nombre que se ve en la lista, y no el de la carpeta en disco.
    public func displayName(of url: URL) -> String {
        report?.items.first { $0.url == url }?.title ?? url.lastPathComponent
    }

    public var bytesAwaitingReview: Int64 {
        report.map { $0.totalDiscoveredBytes - $0.selectedBytes } ?? 0
    }

    public func select(_ itemIDs: Set<UUID>) {
        guard var current = report else { return }
        for idx in current.items.indices where itemIDs.contains(current.items[idx].id) {
            if !current.items[idx].isAppCurrentlyRunning { current.items[idx].isSelected = true }
        }
        report = current
    }

    /// Espera al análisis en curso, también si otro lo reemplazó, y a la lista de archivos grandes.
    func waitUntilFinished() async {
        while isScanning, let task = scanTask { await task.value }
        await insights?.waitUntilLoaded()
    }

    /// Quita los avisos de la última acción sin deshacer nada.
    func dismissFeedback() {
        undoMessage = nil
        insights?.dismissFeedback()
        lastCleanupResult = nil
    }

    /// Lo último enviado a la Papelera ya no se puede deshacer ni liberar otra vez.
    func forgetLastCleanup() {
        dismissFeedback()
        lastHistoryEntryID = nil
        lastCleanedItems = []
    }
}
