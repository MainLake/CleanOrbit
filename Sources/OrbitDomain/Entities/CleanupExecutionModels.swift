import Foundation

/// Opciones de ejecución de limpieza.
public struct CleanupExecutionOptions: Sendable, Equatable {
    public let isDryRun: Bool
    public let skipRunningApps: Bool
    /// Si es true, vacía inmediatamente de la Papelera lo recién limpiado para liberar gigabytes reales al instante.
    public let freeSpaceImmediately: Bool
    /// Autoriza borrar para siempre lo que ya está en la Papelera. Requiere confirmación explícita del usuario.
    public let allowPermanentDeletion: Bool

    public init(
        isDryRun: Bool = false,
        skipRunningApps: Bool = true,
        freeSpaceImmediately: Bool = false,
        allowPermanentDeletion: Bool = false
    ) {
        self.isDryRun = isDryRun
        self.skipRunningApps = skipRunningApps
        self.freeSpaceImmediately = freeSpaceImmediately
        self.allowPermanentDeletion = allowPermanentDeletion
    }
}

/// Elemento enviado a la Papelera que todavía ocupa espacio en disco.
public struct PendingTrashItem: Sendable, Equatable {
    public let url: URL
    public let allocatedBytes: Int64
    /// Identifica el archivo en disco: sin él no se borra para siempre.
    public let fileNumber: UInt64?

    public init(url: URL, allocatedBytes: Int64, fileNumber: UInt64?) {
        self.url = url
        self.allocatedBytes = allocatedBytes
        self.fileNumber = fileNumber
    }
}

/// Qué ocurrió realmente, para no anunciar un éxito que no hubo.
public enum CleanupOutcome: Sendable, Equatable {
    case simulated
    case nothingCleaned
    case movedToTrash
    case freed
}

/// Resultado transparente tras ejecutar o simular una limpieza.
public struct CleanupExecutionResult: Sendable, Equatable {
    public let isDryRun: Bool
    public let cleanedItemIDs: Set<UUID>
    public let freedBytes: Int64
    public let physicallyFreedBytes: Int64
    public let pendingTrashItems: [PendingTrashItem]
    public let skippedReasons: [String]
    public let failures: [TrashItemFailure]
    /// Todo lo limpiado de verdad, para el historial. Vacío en una simulación.
    public let historyItems: [CleanupHistoryItem]

    public var bytesPendingInTrash: Int64 {
        pendingTrashItems.reduce(0) { $0 + $1.allocatedBytes }
    }

    public var pendingTrashLocations: [URL] {
        pendingTrashItems.map(\.url)
    }

    public var outcome: CleanupOutcome {
        if cleanedItemIDs.isEmpty { return .nothingCleaned }
        if isDryRun { return .simulated }
        return physicallyFreedBytes >= freedBytes ? .freed : .movedToTrash
    }

    public init(
        isDryRun: Bool,
        cleanedItemIDs: Set<UUID>,
        freedBytes: Int64,
        physicallyFreedBytes: Int64 = 0,
        pendingTrashItems: [PendingTrashItem] = [],
        skippedReasons: [String],
        failures: [TrashItemFailure],
        historyItems: [CleanupHistoryItem] = []
    ) {
        self.isDryRun = isDryRun
        self.cleanedItemIDs = cleanedItemIDs
        self.freedBytes = freedBytes
        self.physicallyFreedBytes = physicallyFreedBytes
        self.pendingTrashItems = pendingTrashItems
        self.skippedReasons = skippedReasons
        self.failures = failures
        self.historyItems = historyItems
    }

    /// Descuenta lo devuelto a su sitio. nil si ya no queda nada limpiado que mostrar.
    public func removingRestored(_ restored: [CleanupHistoryItem]) -> CleanupExecutionResult? {
        let ids = Set(restored.map(\.id))
        let paths = Set(restored.compactMap { $0.trashedURL?.standardizedFileURL.path })
        let remainingIDs = cleanedItemIDs.subtracting(ids)
        guard !remainingIDs.isEmpty else { return nil }
        return CleanupExecutionResult(
            isDryRun: isDryRun,
            cleanedItemIDs: remainingIDs,
            freedBytes: freedBytes - restored.reduce(0) { $0 + $1.allocatedBytes },
            physicallyFreedBytes: physicallyFreedBytes,
            pendingTrashItems: pendingTrashItems.filter { !paths.contains($0.url.standardizedFileURL.path) },
            skippedReasons: skippedReasons,
            failures: failures,
            historyItems: historyItems.filter { !ids.contains($0.id) }
        )
    }
}
