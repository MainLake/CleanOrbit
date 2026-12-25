import Foundation

/// Resultado de validar si una ruta puede ser limpiada.
public enum PathValidationResult: Sendable, Equatable {
    case allowed(SafetyLevel)
    case blocked(reason: String)

    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

/// Contexto inyectado a cada regla de escaneo.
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

/// macOS no permitió leer parte de lo que revisa una regla. Conserva lo que sí se pudo analizar.
public struct ScanAccessError: Error, Sendable {
    public let partialItems: [CleanupItem]

    public init(partialItems: [CleanupItem] = []) {
        self.partialItems = partialItems
    }
}

/// Contrato abierto para agregar detectores de basura (Open/Closed Principle).
public protocol ScannerRule: Sendable {
    var id: String { get }
    var displayName: String { get }
    var category: CleanupCategory { get }
    var supportedModes: Set<ScanMode> { get }

    /// Lanza `ScanAccessError` si no pudo leer una carpeta; una carpeta inexistente no es un error.
    func scan(context: ScanContext) async throws -> [CleanupItem]
}

/// Guardián central de rutas críticas del sistema y datos personales.
public protocol PathSafetyValidator: Sendable {
    func validateDeletion(of url: URL) -> PathValidationResult
    /// Variante para desinstalar: puede aceptar la carpeta de datos de una app concreta.
    func validateAppDataRemoval(of url: URL) -> PathValidationResult
    /// Variante para un archivo personal suelto que el usuario eligió y confirmó.
    func validatePersonalFileRemoval(of url: URL) -> PathValidationResult
    /// Variante para el mapa del disco: un solo elemento que el usuario eligió y confirmó.
    func manualRemoval(of url: URL) -> ManualRemoval
    /// Comando o arranque automático de un programa de terminal. Solo para desinstalarlo.
    func validateToolLinkRemoval(of url: URL) -> PathValidationResult
    func isInsideUserTrash(_ url: URL) -> Bool
    func classify(url: URL) -> SafetyLevel
}

public extension PathSafetyValidator {
    func validateAppDataRemoval(of url: URL) -> PathValidationResult {
        validateDeletion(of: url)
    }

    func validatePersonalFileRemoval(of url: URL) -> PathValidationResult {
        .blocked(reason: String(localized: "CleanOrbit no borra archivos personales."))
    }

    func validateToolLinkRemoval(of url: URL) -> PathValidationResult {
        validateDeletion(of: url)
    }

    func manualRemoval(of url: URL) -> ManualRemoval {
        switch validateDeletion(of: url) {
        case .allowed: return .allowed
        case .blocked(let reason): return .blocked(reason: reason)
        }
    }
}

/// Proveedor de métricas reales del disco APFS y estado de permisos.
public protocol DiskMetricsProvider: Sendable {
    func fetchStartupDiskOverview() async throws -> DiskOverview
    func hasFullDiskAccess() -> Bool
}

/// Error individual humanizado durante una operación de Papelera o vaciado.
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

/// Par (origen -> ubicación resultante dentro de ~/.Trash) para permitir liberación inmediata posterior.
public struct TrashedItemRecord: Sendable, Equatable {
    public let originalURL: URL
    public let trashedURL: URL?
    /// Identifica el archivo en disco para poder devolverlo con seguridad.
    public let fileNumber: UInt64?

    public init(originalURL: URL, trashedURL: URL?, fileNumber: UInt64? = nil) {
        self.originalURL = originalURL
        self.trashedURL = trashedURL
        self.fileNumber = fileNumber
    }
}

public struct TrashBatchResult: Sendable, Equatable {
    public let records: [TrashedItemRecord]
    public let failures: [TrashItemFailure]

    public var trashedURLs: [URL] {
        records.map(\.originalURL)
    }

    public var resultingTrashLocations: [URL] {
        records.compactMap(\.trashedURL)
    }

    public init(records: [TrashedItemRecord], failures: [TrashItemFailure]) {
        self.records = records
        self.failures = failures
    }

    public init(trashedURLs: [URL], failures: [TrashItemFailure]) {
        self.records = trashedURLs.map { TrashedItemRecord(originalURL: $0, trashedURL: nil) }
        self.failures = failures
    }
}

/// Servicio de Papelera nativa y liberación física controlada de elementos en Papelera.
public protocol TrashService: Sendable {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult
    /// Solo borra cada elemento si sigue siendo el mismo archivo; si no, lo devuelve como fallo.
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult
}

/// Proveedor y controlador amable de aplicaciones en ejecución.
public protocol RunningAppsProvider: Sendable {
    func runningApplicationsByBundleID() -> [String: String]
    func terminateGracefully(bundleIdentifier: String) async -> Bool
    /// App abierta a la que afectaría quitar `url`: ella misma o la dueña de esa carpeta de datos.
    func runningAppName(using url: URL) -> String?
}

public extension RunningAppsProvider {
    func runningAppName(using url: URL) -> String? {
        RunningAppMatcher.appName(usingDataAt: url, runningApps: runningApplicationsByBundleID())
    }
}

/// Escáner jerárquico para el mapa del disco.
public protocol SpaceMapScanner: Sendable {
    /// `onProgress` recibe la fracción completada (0...1), siempre creciente.
    func scanDirectory(
        at rootURL: URL,
        maxChildrenPerLevel: Int,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async -> SpaceNode?
}

/// Escáner para el Desinstalador Completo y Cazador de Huérfanos.
public protocol AppInventoryScanner: Sendable {
    func scanInventory() async -> AppInventoryReport
}
