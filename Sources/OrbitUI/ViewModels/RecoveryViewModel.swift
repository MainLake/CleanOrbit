import Foundation
import Observation
import OrbitDomain

/// Guía "Recupera espacio": analiza, recorre los pasos de mayor a menor y termina con el antes y el después.
/// Comparte el análisis con Limpieza profunda para que ambas pantallas cuenten lo mismo.
@MainActor
@Observable
public final class RecoveryViewModel {
    public enum Phase: Equatable {
        case intro
        case analyzing
        case step(RecoveryStep)
        case summary
    }

    public private(set) var phase: Phase = .intro
    public private(set) var steps: [RecoveryStep] = []
    public private(set) var recoverableAtStart: Int64 = 0
    public private(set) var freeBytesBefore: Int64?
    public private(set) var freeBytesNow: Int64?
    /// Todo lo limpiado desde que empezó el recorrido, menos lo devuelto.
    public private(set) var cleanedBytes: Int64 = 0
    /// Lo enviado por este recorrido que sigue ocupando espacio en la Papelera.
    public private(set) var pendingTrash: [CleanupHistoryItem] = []
    public private(set) var purgeFailureMessage: String?
    public private(set) var isPurging = false
    public var isConfirmingPurge = false
    public var isConfirmingTrashStep = false

    public let scan: CleanScanViewModel
    private let history: CleanupHistoryUseCase
    private let executeCleanupUseCase: ExecuteCleanupUseCase
    private let diskMetricsProvider: any DiskMetricsProvider
    private let onStorageChanged: @MainActor () async -> Void
    /// Limpiezas del historial hechas en este recorrido. Lo quitado desde otras pantallas no se cuenta ni se borra.
    private var ownEntryIDs = Set<UUID>()
    private var analysisID = UUID()

    public init(
        scan: CleanScanViewModel,
        history: CleanupHistoryUseCase,
        executeCleanupUseCase: ExecuteCleanupUseCase,
        diskMetricsProvider: any DiskMetricsProvider,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.scan = scan
        self.history = history
        self.executeCleanupUseCase = executeCleanupUseCase
        self.diskMetricsProvider = diskMetricsProvider
        self.onStorageChanged = onStorageChanged
    }

    public var pendingTrashBytes: Int64 { pendingTrash.reduce(0) { $0 + $1.allocatedBytes } }
    public var isBusy: Bool { scan.isCleaning || scan.isScanning || isPurging || (scan.insights?.isBusy ?? false) }

    public func start() async {
        guard phase != .analyzing else { return }
        phase = .analyzing
        ownEntryIDs = []
        let currentID = UUID()
        analysisID = currentID
        cleanedBytes = 0
        pendingTrash = []
        purgeFailureMessage = nil
        freeBytesBefore = await freeBytes()
        freeBytesNow = freeBytesBefore

        let requestedAt = Date()
        scan.startScan()
        await scan.waitUntilFinished()
        guard analysisID == currentID else { return }
        guard let report = scan.report, report.scannedAt >= requestedAt else {
            phase = .intro
            return
        }
        steps = RecoveryStep.ordered(bytes: bytes(in:))
        recoverableAtStart = steps.reduce(0) { $0 + bytes(in: $1) }
        phase = steps.first.map(Phase.step) ?? .summary
    }

    public func cancelAnalysis() {
        analysisID = UUID()
        scan.cancelScan()
        if phase == .analyzing { phase = .intro }
    }

    public func advance() async {
        guard case .step(let current) = phase, let index = steps.firstIndex(of: current) else { return }
        scan.dismissFeedback()
        if index + 1 < steps.count {
            phase = .step(steps[index + 1])
        } else {
            await refreshTotals()
            phase = .summary
        }
    }

    public func goBack() {
        scan.dismissFeedback()
        switch phase {
        case .step(let current):
            guard let index = steps.firstIndex(of: current), index > 0 else { return }
            phase = .step(steps[index - 1])
        case .summary:
            if let last = steps.last { phase = .step(last) }
        case .intro, .analyzing:
            break
        }
    }

    /// Punto de entrada del botón de cada paso: la Papelera pide antes confirmación.
    public func requestCleanup(of step: RecoveryStep) async {
        if step == .trash && !scan.isDryRunEnabled {
            isConfirmingTrashStep = true
        } else {
            await clean(step)
        }
    }

    public func clean(_ step: RecoveryStep, permanentDeletionConfirmed: Bool = false) async {
        guard !isBusy else { return }
        let entryID = await scan.performCleanup(
            permanentDeletionConfirmed: permanentDeletionConfirmed, only: step.categories, title: String(localized: "Recupera espacio")
        )
        await addToTotals(entryID)
    }

    /// Suma al recorrido una limpieza hecha en uno de sus pasos.
    func addToTotals(_ entryID: UUID?) async {
        if let entryID { ownEntryIDs.insert(entryID) }
        await refreshTotals()
    }

    /// Borra para siempre solo lo que envió este recorrido. La vista debe pedir antes confirmación.
    public func purgePendingTrash() async {
        guard !isBusy else { return }
        isPurging = true
        defer { isPurging = false }

        // Se vuelve a mirar: el usuario pudo vaciar la Papelera o sustituir un archivo mientras tanto.
        await refreshTotals()
        let result = await executeCleanupUseCase.purgePendingTrash(
            from: CleanupExecutionResult(
                isDryRun: false,
                cleanedItemIDs: Set(pendingTrash.map(\.id)),
                freedBytes: pendingTrashBytes,
                pendingTrashItems: pendingTrash.compactMap { item in
                    item.trashedURL.map {
                        PendingTrashItem(url: $0, allocatedBytes: item.allocatedBytes, fileNumber: item.fileNumber)
                    }
                },
                skippedReasons: [],
                failures: []
            )
        )
        purgeFailureMessage = result.failures.first.map { String(localized: "No se pudo borrar todo: \($0.humanReason)") }
        scan.forgetLastCleanup()
        await onStorageChanged()
        await refreshTotals()
    }

    public func refreshTotals() async {
        let items = await history.entries().filter { ownEntryIDs.contains($0.id) }.flatMap(\.items).filter { !$0.isRestored }
        let inTrash = await history.restorableItemIDs()
        cleanedBytes = items.reduce(0) { $0 + $1.allocatedBytes }
        pendingTrash = items.filter { inTrash.contains($0.id) }
        freeBytesNow = await freeBytes()
    }

    private func freeBytes() async -> Int64? {
        try? await diskMetricsProvider.fetchStartupDiskOverview().availableBytes
    }
}
