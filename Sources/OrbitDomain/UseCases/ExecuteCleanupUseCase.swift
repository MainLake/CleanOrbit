import Foundation

/// Opciones de ejecución de limpieza (incluye modo Simulación / Dry Run).
public struct CleanupExecutionOptions: Sendable, Equatable {
    public let isDryRun: Bool
    public let skipRunningApps: Bool

    public init(isDryRun: Bool = false, skipRunningApps: Bool = true) {
        self.isDryRun = isDryRun
        self.skipRunningApps = skipRunningApps
    }
}

/// Resultado transparente tras ejecutar o simular una limpieza.
public struct CleanupExecutionResult: Sendable, Equatable {
    public let isDryRun: Bool
    public let cleanedItemIDs: Set<UUID>
    public let freedBytes: Int64
    public let skippedReasons: [String]
    public let failures: [TrashItemFailure]

    public init(
        isDryRun: Bool,
        cleanedItemIDs: Set<UUID>,
        freedBytes: Int64,
        skippedReasons: [String],
        failures: [TrashItemFailure]
    ) {
        self.isDryRun = isDryRun
        self.cleanedItemIDs = cleanedItemIDs
        self.freedBytes = freedBytes
        self.skippedReasons = skippedReasons
        self.failures = failures
    }
}

/// Caso de uso: Valida cada elemento seleccionado con defensa en profundidad y lo envía a la Papelera.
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

        var approvedItems: [CleanupItem] = []
        var skippedReasons: [String] = []

        for item in selectedItems {
            // 1. Re-verificación obligatoria contra SystemPathGuard justo antes de actuar.
            switch safetyValidator.validateDeletion(of: item.url) {
            case .blocked(let reason):
                skippedReasons.append("\(item.title): protegido (\(reason)).")
                continue
            case .allowed:
                break
            }

            // 2. Verificar si la aplicación dueña del caché se abrió mientras el usuario revisaba.
            if options.skipRunningApps,
               let bundleID = item.associatedBundleIdentifier,
               let activeName = runningApps[bundleID] {
                skippedReasons.append("\(item.title): omitido porque \(activeName) está abierta en este momento.")
                continue
            }

            approvedItems.append(item)
        }

        guard !approvedItems.isEmpty else {
            return CleanupExecutionResult(
                isDryRun: options.isDryRun,
                cleanedItemIDs: [],
                freedBytes: 0,
                skippedReasons: skippedReasons,
                failures: []
            )
        }

        // Modo Simulación (Dry Run): cero escrituras en disco.
        if options.isDryRun {
            let simulatedBytes = approvedItems.reduce(0) { $0 + $1.allocatedBytes }
            let simulatedIDs = Set(approvedItems.map(\.id))
            return CleanupExecutionResult(
                isDryRun: true,
                cleanedItemIDs: simulatedIDs,
                freedBytes: simulatedBytes,
                skippedReasons: skippedReasons,
                failures: []
            )
        }

        // Ejecución real: Trash-First Policy.
        let urlsToTrash = approvedItems.map(\.url)
        let batchResult = await trashService.moveToTrash(urls: urlsToTrash)
        let trashedPathSet = Set(batchResult.trashedURLs.map { $0.standardizedFileURL.path })

        var cleanedIDs = Set<UUID>()
        var freedBytes: Int64 = 0

        for item in approvedItems where trashedPathSet.contains(item.url.standardizedFileURL.path) {
            cleanedIDs.insert(item.id)
            freedBytes += item.allocatedBytes
        }

        return CleanupExecutionResult(
            isDryRun: false,
            cleanedItemIDs: cleanedIDs,
            freedBytes: freedBytes,
            skippedReasons: skippedReasons,
            failures: batchResult.failures
        )
    }
}
