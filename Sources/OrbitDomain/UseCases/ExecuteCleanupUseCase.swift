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

    /// Limpia los elementos de uno en uno. `onItemCleaned` se espera tras cada uno, para registrarlo antes de seguir
    /// con el siguiente; en una simulación no se llama nunca.
    public func execute(
        items: [CleanupItem],
        options: CleanupExecutionOptions = CleanupExecutionOptions(),
        onItemCleaned: @Sendable (CleanupHistoryItem) async -> Void = { _ in }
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
                skippedReasons.append(
                    active.name == CleanupItem.systemProcessName
                        ? String(localized: "\(item.title): macOS lo está usando ahora.")
                        : String(localized: "\(item.title): cierra \(active.name) para limpiarlo.")
                )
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

        var progress = CleanupProgress(skippedReasons: skippedReasons)
        for item in itemsAlreadyInTrash {
            let target = TrashDeletionTarget(url: item.url, expectedFileNumber: item.trashedFileNumber)
            let result = await trashService.permanentlyDeleteFromTrash([target])
            let record = result.records.first.map { _ in TrashedItemRecord(originalURL: item.url, trashedURL: nil) }
            if let cleaned = progress.add(item, record: record, permanently: true, failures: result.failures) {
                await onItemCleaned(cleaned)
            }
        }
        // Lo que está dentro de otra carpeta marcada va antes que ella: después ya no estaría en su sitio.
        let innerFirst = itemsToMoveToTrash.filter { item in itemsToMoveToTrash.contains { item.isInside($0) } }
            .sorted { $0.url.pathComponents.count > $1.url.pathComponents.count }
        let innerIDs = Set(innerFirst.map(\.id))
        for item in innerFirst + itemsToMoveToTrash.filter({ !innerIDs.contains($0.id) }) {
            let result = await trashService.moveToTrash(urls: [item.url])
            var failures = result.failures
            if result.records.isEmpty && failures.isEmpty {
                failures = [TrashItemFailure(url: item.url, humanReason: String(localized: "El archivo ya no está ahí."))]
            }
            if let cleaned = progress.add(item, record: result.records.first, permanently: false, failures: failures) {
                await onItemCleaned(cleaned)
            }
        }

        return options.freeSpaceImmediately ? await purgePendingTrash(from: progress.result) : progress.result
    }
}

/// Suma lo limpiado a medida que ocurre.
private struct CleanupProgress {
    let skippedReasons: [String]
    private var cleanedIDs = Set<UUID>()
    private var cleanedBytes: Int64 = 0
    private var physicallyFreedBytes: Int64 = 0
    private var pendingTrash: [PendingTrashItem] = []
    private var failures: [TrashItemFailure] = []
    private var historyItems: [CleanupHistoryItem] = []

    init(skippedReasons: [String]) {
        self.skippedReasons = skippedReasons
    }

    /// `permanently` distingue lo borrado para siempre de lo que macOS movió sin decir adónde.
    /// Devuelve lo que hay que apuntar en el historial, o nil si el elemento no se limpió.
    mutating func add(
        _ item: CleanupItem, record: TrashedItemRecord?, permanently: Bool, failures newFailures: [TrashItemFailure]
    ) -> CleanupHistoryItem? {
        failures += newFailures
        guard let record else { return nil }
        cleanedIDs.insert(item.id)
        cleanedBytes += item.allocatedBytes
        if permanently {
            physicallyFreedBytes += item.allocatedBytes
        } else if let trashURL = record.trashedURL {
            pendingTrash.append(
                PendingTrashItem(url: trashURL, allocatedBytes: item.allocatedBytes, fileNumber: record.fileNumber)
            )
        }
        let cleaned = CleanupHistoryItem(id: item.id, title: item.title, record: record, allocatedBytes: item.allocatedBytes)
        historyItems.append(cleaned)
        return cleaned
    }

    var result: CleanupExecutionResult {
        CleanupExecutionResult(
            isDryRun: false,
            cleanedItemIDs: cleanedIDs,
            freedBytes: cleanedBytes,
            physicallyFreedBytes: physicallyFreedBytes,
            pendingTrashItems: pendingTrash,
            skippedReasons: skippedReasons,
            failures: failures,
            historyItems: historyItems
        )
    }
}
