import Foundation

/// Resultado de validar si una ruta puede ser enviada a la Papelera.
public enum PathValidationResult: Sendable, Equatable {
    case allowed(SafetyLevel)
    case blocked(reason: String)

    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

/// Contexto inyectado a cada regla de escaneo (permite testear reglas en directorios temporales).
public struct ScanContext: Sendable {
    public let homeDirectory: URL
    public let mode: ScanMode
    public let minimumReportableBytes: Int64

    public init(
        homeDirectory: URL,
        mode: ScanMode,
        minimumReportableBytes: Int64 = 64 * 1024
    ) {
        self.homeDirectory = homeDirectory
        self.mode = mode
        self.minimumReportableBytes = minimumReportableBytes
    }
}

/// Contrato abierto para agregar detectores de basura (Open/Closed Principle).
public protocol ScannerRule: Sendable {
    var id: String { get }
    var displayName: String { get }
    var category: CleanupCategory { get }
    var supportedModes: Set<ScanMode> { get }

    func scan(context: ScanContext) async -> [CleanupItem]
}

/// Guardián central de rutas críticas del sistema y datos personales.
public protocol PathSafetyValidator: Sendable {
    func validateDeletion(of url: URL) -> PathValidationResult
    func classify(url: URL) -> SafetyLevel
}

/// Proveedor de métricas reales del disco APFS y estado de permisos.
public protocol DiskMetricsProvider: Sendable {
    func fetchStartupDiskOverview() async throws -> DiskOverview
    func hasFullDiskAccess() -> Bool
}

/// Resultado de mover un conjunto de rutas a la Papelera.
public struct TrashItemFailure: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let url: URL
    public let humanReason: String

    public init(id: UUID = UUID(), url: URL, humanReason: String) {
        self.id = id
        self.url = url
        self.humanReason = humanReason
    }
}

public struct TrashBatchResult: Sendable, Equatable {
    public let trashedURLs: [URL]
    public let failures: [TrashItemFailure]

    public init(trashedURLs: [URL], failures: [TrashItemFailure]) {
        self.trashedURLs = trashedURLs
        self.failures = failures
    }
}

/// Servicio de Papelera nativa (Trash-First Policy).
public protocol TrashService: Sendable {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult
}

/// Proveedor de aplicaciones actualmente en ejecución en macOS.
public protocol RunningAppsProvider: Sendable {
    func runningApplicationsByBundleID() -> [String: String]
}

/// Escáner jerárquico para el módulo visual Space Map.
public protocol SpaceMapScanner: Sendable {
    func scanDirectory(at rootURL: URL, maxChildrenPerLevel: Int, maxDepth: Int) async -> SpaceNode?
}

/// Escáner para el Desinstalador Completo y Cazador de Huérfanos.
public protocol AppInventoryScanner: Sendable {
    func scanInventory() async -> AppInventoryReport
}
