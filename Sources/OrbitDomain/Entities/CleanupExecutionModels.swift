import Foundation

/// Opciones de ejecución de limpieza.
public struct CleanupExecutionOptions: Sendable, Equatable {
    public let isDryRun: Bool
    public let skipRunningApps: Bool
    /// Si es true, vacía inmediatamente de la Papelera lo recién limpiado para liberar gigabytes reales al instante.
    public let freeSpaceImmediately: Bool

    public init(
        isDryRun: Bool = false,
        skipRunningApps: Bool = true,
        freeSpaceImmediately: Bool = false
    ) {
        self.isDryRun = isDryRun
        self.skipRunningApps = skipRunningApps
        self.freeSpaceImmediately = freeSpaceImmediately
    }
}

/// Resultado transparente tras ejecutar o simular una limpieza.
public struct CleanupExecutionResult: Sendable, Equatable {
    public let isDryRun: Bool
    public let cleanedItemIDs: Set<UUID>
    public let freedBytes: Int64
    public let physicallyFreedBytes: Int64
    public let pendingTrashLocations: [URL]
    public let skippedReasons: [String]
    public let failures: [TrashItemFailure]

    public var bytesPendingInTrash: Int64 {
        max(0, freedBytes - physicallyFreedBytes)
    }

    public init(
        isDryRun: Bool,
        cleanedItemIDs: Set<UUID>,
        freedBytes: Int64,
        physicallyFreedBytes: Int64 = 0,
        pendingTrashLocations: [URL] = [],
        skippedReasons: [String],
        failures: [TrashItemFailure]
    ) {
        self.isDryRun = isDryRun
        self.cleanedItemIDs = cleanedItemIDs
        self.freedBytes = freedBytes
        self.physicallyFreedBytes = physicallyFreedBytes
        self.pendingTrashLocations = pendingTrashLocations
        self.skippedReasons = skippedReasons
        self.failures = failures
    }
}
