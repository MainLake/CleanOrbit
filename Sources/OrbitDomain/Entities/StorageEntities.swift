import Foundation

/// Fotografía real del almacenamiento del volumen principal (APFS).
public struct DiskOverview: Sendable, Equatable {
    public let volumeName: String
    public let totalCapacityBytes: Int64
    public let availableBytes: Int64
    /// Espacio disponible incluyendo espacio "purgable" gestionado por macOS APFS.
    public let availableIncludingPurgeableBytes: Int64

    public init(
        volumeName: String,
        totalCapacityBytes: Int64,
        availableBytes: Int64,
        availableIncludingPurgeableBytes: Int64
    ) {
        self.volumeName = volumeName
        self.totalCapacityBytes = max(1, totalCapacityBytes)
        self.availableBytes = max(0, availableBytes)
        self.availableIncludingPurgeableBytes = max(availableBytes, availableIncludingPurgeableBytes)
    }

    /// Espacio purgable oculto (snapshots locales de Time Machine, cachés de APFS).
    public var purgeableBytes: Int64 {
        max(0, availableIncludingPurgeableBytes - availableBytes)
    }

    public var strictlyUsedBytes: Int64 {
        max(0, totalCapacityBytes - availableBytes)
    }

    public var effectivelyUsedBytes: Int64 {
        max(0, totalCapacityBytes - availableIncludingPurgeableBytes)
    }

    public var usedFraction: Double {
        min(1.0, max(0.0, Double(strictlyUsedBytes) / Double(totalCapacityBytes)))
    }

    /// Detecta Macs con disco ajustado (ej. modelos de 256 GB) para ofrecer consejos específicos.
    public var isCompactDrive: Bool {
        totalCapacityBytes <= 300_000_000_000
    }
}

/// Nodo jerárquico para el explorador visual Space Map.
public struct SpaceNode: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let humanHint: String?
    public let url: URL
    public let allocatedBytes: Int64
    public let isDirectory: Bool
    public let safetyLevel: SafetyLevel
    public let children: [SpaceNode]

    public init(
        id: UUID = UUID(),
        name: String,
        humanHint: String? = nil,
        url: URL,
        allocatedBytes: Int64,
        isDirectory: Bool,
        safetyLevel: SafetyLevel,
        children: [SpaceNode] = []
    ) {
        self.id = id
        self.name = name
        self.humanHint = humanHint
        self.url = url
        self.allocatedBytes = allocatedBytes
        self.isDirectory = isDirectory
        self.safetyLevel = safetyLevel
        self.children = children
    }
}

/// Registro de aplicación instalada junto con todos sus archivos asociados ocultos en ~/Library.
public struct InstalledAppRecord: Identifiable, Sendable, Equatable {
    public let id: String
    public let displayName: String
    public let bundleIdentifier: String
    public let version: String?
    public let bundleURL: URL
    public let appBundleBytes: Int64
    public let supportURLs: [URL]
    public let supportBytes: Int64
    public let isSystemOrProtected: Bool
    public let isCurrentlyRunning: Bool

    public var totalFootprintBytes: Int64 {
        appBundleBytes + supportBytes
    }

    public init(
        displayName: String,
        bundleIdentifier: String,
        version: String?,
        bundleURL: URL,
        appBundleBytes: Int64,
        supportURLs: [URL],
        supportBytes: Int64,
        isSystemOrProtected: Bool,
        isCurrentlyRunning: Bool
    ) {
        self.id = bundleURL.path
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.bundleURL = bundleURL
        self.appBundleBytes = appBundleBytes
        self.supportURLs = supportURLs
        self.supportBytes = supportBytes
        self.isSystemOrProtected = isSystemOrProtected
        self.isCurrentlyRunning = isCurrentlyRunning
    }
}

/// Archivo o carpeta huérfana en ~/Library perteneciente a una app que ya fue borrada.
public struct OrphanedLeftover: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let suspectedAppName: String
    public let identifierHint: String
    public let locationKind: String
    public let url: URL
    public let allocatedBytes: Int64
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        suspectedAppName: String,
        identifierHint: String,
        locationKind: String,
        url: URL,
        allocatedBytes: Int64,
        isSelected: Bool = false
    ) {
        self.id = id
        self.suspectedAppName = suspectedAppName
        self.identifierHint = identifierHint
        self.locationKind = locationKind
        self.url = url
        self.allocatedBytes = allocatedBytes
        self.isSelected = isSelected
    }
}

public struct AppInventoryReport: Sendable, Equatable {
    public let apps: [InstalledAppRecord]
    public var orphanedLeftovers: [OrphanedLeftoversList]

    public typealias OrphanedLeftoversList = OrphanedLeftover

    public init(apps: [InstalledAppRecord], orphanedLeftovers: [OrphanedLeftover]) {
        self.apps = apps
        self.orphanedLeftovers = orphanedLeftovers
    }

    public var totalOrphanedBytes: Int64 {
        orphanedLeftovers.reduce(0) { $0 + $1.allocatedBytes }
    }
}
