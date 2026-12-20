import Foundation

/// Caso de uso: Valida cada elemento, mueve a Papelera y opcionalmente libera bloques físicos en disco.
public struct ExecuteCleanupUseCase: Sendable {
    let safetyValidator: any PathSafetyValidator
    let trashService: any TrashService
    private let runningAppsProvider: any RunningAppsProvider

    public init(
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        runningAppsProvider: any RunningAppsProvider
    ) {
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.runningAppsProvider = runningAppsProvider
    }

    public func execute(
        items: [CleanupItem],
        options: CleanupExecutionOptions = CleanupExecutionOptions()
    ) async -> CleanupExecutionResult {
        let selectedItems = items.filter(\.isSelected)
        let runningApps = runningAppsProvider.runningApplicationsByBundleID()

        var itemsToMoveToTrash: [CleanupItem] = []
        var itemsAlreadyInTrash: [CleanupItem] = []
        var skippedReasons: [String] = []

        for item in selectedItems {
            switch safetyValidator.validateDeletion(of: item.url) {
            case .blocked(let reason):
                skippedReasons.append("\(item.title): \(reason)")
                continue
            case .allowed:
                break
            }

            if options.skipRunningApps,
               let active = RunningAppMatcher.match(item: item, runningApps: runningApps) {
                skippedReasons.append(String(localized: "\(item.title): cierra \(active.name) para limpiarlo."))
                continue
            }

            if safetyValidator.isInsideUserTrash(item.url) {
                guard options.isDryRun || options.allowPermanentDeletion else {
                    skippedReasons.append(String(localized: "\(item.title): falta confirmar que quieres borrarlo para siempre."))
                    continue
                }
                itemsAlreadyInTrash.append(item)
            } else {
                itemsToMoveToTrash.append(item)
            }
        }

        let allApproved = itemsToMoveToTrash + itemsAlreadyInTrash
        guard !allApproved.isEmpty else {
            return CleanupExecutionResult(
                isDryRun: options.isDryRun,
                cleanedItemIDs: [],
                freedBytes: 0,
                skippedReasons: skippedReasons,
                failures: []
            )
        }

        if options.isDryRun {
            let total = allApproved.reduce(0) { $0 + $1.allocatedBytes }
            return CleanupExecutionResult(
                isDryRun: true,
                cleanedItemIDs: Set(allApproved.map(\.id)),
                freedBytes: total,
                physicallyFreedBytes: total,
                skippedReasons: skippedReasons,
                failures: []
            )
        }

        var cleanedIDs = Set<UUID>()
        var totalCleanedBytes: Int64 = 0
        var physicallyFreed: Int64 = 0
        var pendingTrash: [PendingTrashItem] = []
        var allFailures: [TrashItemFailure] = []
        var historyItems: [CleanupHistoryItem] = []

        if !itemsAlreadyInTrash.isEmpty {
            let purgeResult = await trashService.permanentlyDeleteFromTrash(
                itemsAlreadyInTrash.map { TrashDeletionTarget(url: $0.url, expectedFileNumber: $0.trashedFileNumber) }
            )
            let purgedSet = Set(purgeResult.trashedURLs.map { $0.standardizedFileURL.path })
            for item in itemsAlreadyInTrash where purgedSet.contains(item.url.standardizedFileURL.path) {
                cleanedIDs.insert(item.id)
                totalCleanedBytes += item.allocatedBytes
                physicallyFreed += item.allocatedBytes
                let record = TrashedItemRecord(originalURL: item.url, trashedURL: nil)
                historyItems.append(
                    CleanupHistoryItem(id: item.id, title: item.title, record: record, allocatedBytes: item.allocatedBytes)
                )
            }
            allFailures.append(contentsOf: purgeResult.failures)
        }

        if !itemsToMoveToTrash.isEmpty {
            let moveResult = await trashService.moveToTrash(urls: itemsToMoveToTrash.map(\.url))
            let recordsByPath = Dictionary(
                moveResult.records.map { ($0.originalURL.standardizedFileURL.path, $0) },
                uniquingKeysWith: { first, _ in first }
            )

            for item in itemsToMoveToTrash {
                guard let record = recordsByPath[item.url.standardizedFileURL.path] else { continue }
                cleanedIDs.insert(item.id)
                totalCleanedBytes += item.allocatedBytes
                historyItems.append(
                    CleanupHistoryItem(id: item.id, title: item.title, record: record, allocatedBytes: item.allocatedBytes)
                )
                if let trashURL = record.trashedURL {
                    pendingTrash.append(PendingTrashItem(
                        url: trashURL, allocatedBytes: item.allocatedBytes, fileNumber: record.fileNumber
                    ))
                }
            }
            allFailures.append(contentsOf: moveResult.failures)
        }

        let result = CleanupExecutionResult(
            isDryRun: false,
            cleanedItemIDs: cleanedIDs,
            freedBytes: totalCleanedBytes,
            physicallyFreedBytes: physicallyFreed,
            pendingTrashItems: pendingTrash,
            skippedReasons: skippedReasons,
            failures: allFailures,
            historyItems: historyItems
        )
        return options.freeSpaceImmediately ? await purgePendingTrash(from: result) : result
    }
}
