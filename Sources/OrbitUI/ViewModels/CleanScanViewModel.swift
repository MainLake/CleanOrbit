import Foundation
import Observation
import OrbitDomain

/// ViewModel desacoplado que coordina Limpieza rápida y Limpieza profunda.
@MainActor
@Observable
public final class CleanScanViewModel {
    public private(set) var mode: ScanMode
    public private(set) var isScanning = false
    public internal(set) var isCleaning = false
    public private(set) var currentRuleLabel = ""
    public private(set) var scanProgress: Double = 0
    public private(set) var liveDiscoveredBytes: Int64 = 0
    public internal(set) var report: ScanReport?
    public internal(set) var lastCleanupResult: CleanupExecutionResult?
    /// Aviso al pie: qué se devolvió, o por qué no se pudo cerrar una app.
    public internal(set) var undoMessage: String?
    public internal(set) var undoIsWarning = false
    /// Elemento cuya app se está cerrando.
    public internal(set) var closingItemID: UUID?
    public var isDryRunEnabled = false
    public var isAwaitingPermanentDeletionConfirmation = false
    public var isAwaitingPendingTrashConfirmation = false

    private let runScanUseCase: RunScanUseCase
    private let executeCleanupUseCase: ExecuteCleanupUseCase
    let runningAppsProvider: any RunningAppsProvider
    public let insights: StorageInsightsViewModel?
    let history: CleanupHistoryUseCase?
    let onStorageChanged: @MainActor () async -> Void
    var lastCleanedItems: [CleanupItem] = []
    var lastHistoryEntryID: UUID?
    var scanTask: Task<Void, Never>?

    public init(
        mode: ScanMode,
        runScanUseCase: RunScanUseCase,
        executeCleanupUseCase: ExecuteCleanupUseCase,
        runningAppsProvider: any RunningAppsProvider,
        insights: StorageInsightsViewModel? = nil,
        history: CleanupHistoryUseCase? = nil,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.mode = mode
        self.runScanUseCase = runScanUseCase
        self.executeCleanupUseCase = executeCleanupUseCase
        self.runningAppsProvider = runningAppsProvider
        self.insights = insights
        self.history = history
        self.onStorageChanged = onStorageChanged
    }

    /// Durante una limpieza no se analiza: el resultado podría incluir lo que se está quitando.
    public func startScan() {
        guard !isCleaning else { return }
        scanTask?.cancel()
        isScanning = true
        lastCleanupResult = nil
        undoMessage = nil
        scanProgress = 0.05
        liveDiscoveredBytes = 0
        currentRuleLabel = String(localized: "Preparando el análisis…")

        insights?.load()
        let targetMode = mode
        let useCase = runScanUseCase

        scanTask = Task {
            for await event in useCase.executeStream(mode: targetMode) {
                if Task.isCancelled { break }
                switch event {
                case .started:
                    scanProgress = 0.08
                case .ruleFinished(let ruleName, let completed, let total, let bytesSoFar):
                    currentRuleLabel = String(localized: "Revisando: \(ruleName)")
                    liveDiscoveredBytes = bytesSoFar
                    scanProgress = total > 0 ? Double(completed) / Double(total) : 1.0
                case .finished(let finalReport):
                    report = finalReport
                    isScanning = false
                    currentRuleLabel = ""
                }
            }
            // Un análisis cancelado no debe apagar el indicador del que lo reemplazó.
            if !Task.isCancelled { isScanning = false }
        }
    }

    public func cancelScan() {
        scanTask?.cancel()
        insights?.cancelLoading()
        isScanning = false
        currentRuleLabel = ""
    }

    /// Sin confirmación explícita, los elementos que ya están en la Papelera se omiten.
    /// `categories` limita la limpieza a lo que el usuario está viendo en ese momento.
    /// Devuelve la entrada del historial donde quedó registrada, si movió algo.
    @discardableResult
    public func performCleanup(
        permanentDeletionConfirmed: Bool = false, only categories: Set<CleanupCategory>? = nil, title: String? = nil
    ) async -> UUID? {
        guard let current = report, !isCleaning, !isScanning else { return nil }
        let candidates = current.items.filter { $0.isSelected && categories?.contains($0.category) ?? true }
        guard !candidates.isEmpty else { return nil }
        isCleaning = true
        defer { isCleaning = false }

        let options = CleanupExecutionOptions(
            isDryRun: isDryRunEnabled,
            skipRunningApps: true,
            allowPermanentDeletion: permanentDeletionConfirmed
        )
        // Cada elemento se registra en cuanto se limpia: si la app se cierra a mitad, lo ya movido se puede deshacer.
        let entryID = UUID()
        let entryTitle = title ?? mode.title
        let result = await executeCleanupUseCase.execute(items: candidates, options: options) { [history] item in
            await history?.append([item], to: entryID, title: entryTitle)
        }
        lastCleanupResult = result
        undoMessage = nil
        lastCleanedItems = result.isDryRun ? [] : candidates.filter { result.cleanedItemIDs.contains($0.id) }
        lastHistoryEntryID = history == nil || result.historyItems.isEmpty ? nil : entryID

        if !result.isDryRun && !result.cleanedItemIDs.isEmpty {
            removeCleaned(candidates.filter { result.cleanedItemIDs.contains($0.id) })
            await onStorageChanged()
        }
        return lastHistoryEntryID
    }

    /// Borra para siempre lo recién enviado a la Papelera. La vista debe pedir antes confirmación.
    public func emptyPendingTrashNow() async {
        guard let last = lastCleanupResult, !last.pendingTrashLocations.isEmpty, !isCleaning else { return }
        isCleaning = true
        defer { isCleaning = false }

        let updated = await executeCleanupUseCase.purgePendingTrash(from: last)
        lastCleanupResult = updated
        if updated.physicallyFreedBytes > last.physicallyFreedBytes {
            await onStorageChanged()
        }
    }
}
