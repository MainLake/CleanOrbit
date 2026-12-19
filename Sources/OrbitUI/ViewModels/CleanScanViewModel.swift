import Foundation
import Observation
import OrbitDomain

/// ViewModel desacoplado que coordina Smart Clean y Limpieza Profunda.
@MainActor
@Observable
public final class CleanScanViewModel {
    public private(set) var mode: ScanMode
    public private(set) var isScanning = false
    public private(set) var isCleaning = false
    public private(set) var currentRuleLabel = ""
    public private(set) var scanProgress: Double = 0
    public private(set) var liveDiscoveredBytes: Int64 = 0
    public private(set) var report: ScanReport?
    public private(set) var lastCleanupResult: CleanupExecutionResult?
    public var isDryRunEnabled = false

    private let runScanUseCase: RunScanUseCase
    private let executeCleanupUseCase: ExecuteCleanupUseCase
    private let runningAppsProvider: any RunningAppsProvider
    private let onStorageChanged: @MainActor () async -> Void
    private var scanTask: Task<Void, Never>?

    public init(
        mode: ScanMode,
        runScanUseCase: RunScanUseCase,
        executeCleanupUseCase: ExecuteCleanupUseCase,
        runningAppsProvider: any RunningAppsProvider,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.mode = mode
        self.runScanUseCase = runScanUseCase
        self.executeCleanupUseCase = executeCleanupUseCase
        self.runningAppsProvider = runningAppsProvider
        self.onStorageChanged = onStorageChanged
    }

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

    public func startScan() {
        scanTask?.cancel()
        isScanning = true
        lastCleanupResult = nil
        scanProgress = 0.05
        liveDiscoveredBytes = 0
        currentRuleLabel = "Preparando análisis seguro..."

        let targetMode = mode
        let useCase = runScanUseCase

        scanTask = Task {
            for await event in useCase.executeStream(mode: targetMode) {
                if Task.isCancelled { break }
                switch event {
                case .started:
                    scanProgress = 0.08
                case .ruleFinished(let ruleName, let completed, let total, let bytesSoFar):
                    currentRuleLabel = "Revisando: \(ruleName)"
                    liveDiscoveredBytes = bytesSoFar
                    scanProgress = total > 0 ? Double(completed) / Double(total) : 1.0
                case .finished(let finalReport):
                    report = finalReport
                    isScanning = false
                    currentRuleLabel = ""
                }
            }
            isScanning = false
        }
    }

    public func cancelScan() {
        scanTask?.cancel()
        isScanning = false
        currentRuleLabel = ""
    }

    public func toggleItem(_ itemID: UUID) {
        guard var current = report,
              let idx = current.items.firstIndex(where: { $0.id == itemID }) else { return }
        current.items[idx].isSelected.toggle()
        report = current
    }

    public func closeRunningAppAndSelect(_ itemID: UUID) async {
        guard let current = report,
              let target = current.items.first(where: { $0.id == itemID }),
              let bundleID = target.associatedBundleIdentifier else { return }

        let closed = await runningAppsProvider.terminateGracefully(bundleIdentifier: bundleID)
        guard closed, var updated = report else { return }

        for idx in updated.items.indices where updated.items[idx].associatedBundleIdentifier == bundleID {
            var refreshed = updated.items[idx].withRunningApp(name: nil)
            refreshed.isSelected = true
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

    public func performCleanup() async {
        guard let current = report, current.selectedCount > 0, !isCleaning else { return }
        isCleaning = true
        defer { isCleaning = false }

        let options = CleanupExecutionOptions(isDryRun: isDryRunEnabled, skipRunningApps: true)
        let result = await executeCleanupUseCase.execute(items: current.items, options: options)
        lastCleanupResult = result

        if !result.isDryRun && !result.cleanedItemIDs.isEmpty {
            var updated = current
            updated.items.removeAll { result.cleanedItemIDs.contains($0.id) }
            report = updated
            await onStorageChanged()
        }
    }

    public func emptyPendingTrashNow() async {
        guard let last = lastCleanupResult, !last.pendingTrashLocations.isEmpty, !isCleaning else { return }
        isCleaning = true
        defer { isCleaning = false }

        let purgedBytes = await executeCleanupUseCase.purgePendingTrashItems(
            last.pendingTrashLocations,
            expectedBytes: last.bytesPendingInTrash
        )
        if purgedBytes > 0 {
            lastCleanupResult = CleanupExecutionResult(
                isDryRun: false,
                cleanedItemIDs: last.cleanedItemIDs,
                freedBytes: last.freedBytes,
                physicallyFreedBytes: last.physicallyFreedBytes + purgedBytes,
                pendingTrashLocations: [],
                skippedReasons: last.skippedReasons,
                failures: last.failures
            )
            await onStorageChanged()
        }
    }
}
