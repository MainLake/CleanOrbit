import Foundation

/// Caso de uso: Valida cada elemento, mueve a Papelera y opcionalmente libera bloques físicos en disco.
public struct ExecuteCleanupUseCase: Sendable {
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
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
                skippedReasons.append("\(item.title): protegido (\(reason)).")
                continue
            case .allowed:
                break
            }

            if options.skipRunningApps,
               let bundleID = item.associatedBundleIdentifier,
               let activeName = runningApps[bundleID] {
                skippedReasons.append("\(item.title): omitido porque \(activeName) está abierta.")
                continue
            }

            if safetyValidator.isInsideUserTrash(item.url) {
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
        var pendingTrashURLs: [URL] = []
        var allFailures: [TrashItemFailure] = []

        if !itemsAlreadyInTrash.isEmpty {
            let purgeResult = await trashService.permanentlyDeleteFromTrash(urls: itemsAlreadyInTrash.map(\.url))
            let purgedSet = Set(purgeResult.trashedURLs.map { $0.standardizedFileURL.path })
            for item in itemsAlreadyInTrash where purgedSet.contains(item.url.standardizedFileURL.path) {
                cleanedIDs.insert(item.id)
                totalCleanedBytes += item.allocatedBytes
                physicallyFreed += item.allocatedBytes
            }
            allFailures.append(contentsOf: purgeResult.failures)
        }

        if !itemsToMoveToTrash.isEmpty {
            let moveResult = await trashService.moveToTrash(urls: itemsToMoveToTrash.map(\.url))
            let movedSet = Set(moveResult.trashedURLs.map { $0.standardizedFileURL.path })
            var movedBytes: Int64 = 0

            for item in itemsToMoveToTrash where movedSet.contains(item.url.standardizedFileURL.path) {
                cleanedIDs.insert(item.id)
                totalCleanedBytes += item.allocatedBytes
                movedBytes += item.allocatedBytes
            }
            allFailures.append(contentsOf: moveResult.failures)

            let resultingTrashURLs = moveResult.resultingTrashLocations
            if options.freeSpaceImmediately && !resultingTrashURLs.isEmpty {
                let emptyResult = await trashService.permanentlyDeleteFromTrash(urls: resultingTrashURLs)
                if emptyResult.failures.isEmpty {
                    physicallyFreed += movedBytes
                } else {
                    allFailures.append(contentsOf: emptyResult.failures)
                }
            } else {
                pendingTrashURLs = resultingTrashURLs
            }
        }

        return CleanupExecutionResult(
            isDryRun: false,
            cleanedItemIDs: cleanedIDs,
            freedBytes: totalCleanedBytes,
            physicallyFreedBytes: physicallyFreed,
            pendingTrashLocations: pendingTrashURLs,
            skippedReasons: skippedReasons,
            failures: allFailures
        )
    }

    /// Vacía exclusivamente los elementos que CleanOrbit acaba de enviar a la Papelera en la sesión actual.
    public func purgePendingTrashItems(_ trashURLs: [URL], expectedBytes: Int64) async -> Int64 {
        let verifiedTrashURLs = trashURLs.filter { safetyValidator.isInsideUserTrash($0) }
        guard !verifiedTrashURLs.isEmpty else { return 0 }
        let result = await trashService.permanentlyDeleteFromTrash(urls: verifiedTrashURLs)
        guard !result.trashedURLs.isEmpty else { return 0 }
        return expectedBytes
    }
}
