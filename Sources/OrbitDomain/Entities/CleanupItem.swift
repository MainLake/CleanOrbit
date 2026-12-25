import Foundation

/// Hallazgo individual traducido a lenguaje humano.
public struct CleanupItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let ruleID: String
    public let title: String
    public let humanExplanation: String
    public let consequenceNote: String
    public let url: URL
    public let allocatedBytes: Int64
    public let fileCount: Int
    public let category: CleanupCategory
    public let safetyLevel: SafetyLevel
    public let associatedBundleIdentifier: String?
    public let runningAppName: String?
    /// Última vez que se usó, si se sabe.
    public let lastUsedAt: Date?
    /// Número de archivo al analizarlo. Solo para lo que ya está en la Papelera: sin él no se borra para siempre.
    public let trashedFileNumber: UInt64?
    public var isSelected: Bool

    /// Nombre común de los procesos internos de macOS, que no se ofrecen para cerrar.
    public static let systemProcessName = "macOS"

    public var isAppCurrentlyRunning: Bool {
        runningAppName != nil
    }

    public var isInUseBySystem: Bool {
        runningAppName == Self.systemProcessName
    }

    /// Lo de una app abierta no se limpia, así que tampoco se puede marcar. Desmarcarlo sí se puede siempre.
    public var canToggleSelection: Bool {
        isSelected || !isAppCurrentlyRunning
    }

    public init(
        id: UUID = UUID(),
        ruleID: String,
        title: String,
        humanExplanation: String,
        consequenceNote: String,
        url: URL,
        allocatedBytes: Int64,
        fileCount: Int,
        category: CleanupCategory,
        safetyLevel: SafetyLevel,
        associatedBundleIdentifier: String? = nil,
        runningAppName: String? = nil,
        lastUsedAt: Date? = nil,
        trashedFileNumber: UInt64? = nil,
        isSelected: Bool? = nil
    ) {
        self.id = id
        self.ruleID = ruleID
        self.title = title
        self.humanExplanation = humanExplanation
        self.consequenceNote = consequenceNote
        self.url = url
        self.allocatedBytes = allocatedBytes
        self.fileCount = max(1, fileCount)
        self.category = category
        self.safetyLevel = safetyLevel
        self.associatedBundleIdentifier = associatedBundleIdentifier
        self.runningAppName = runningAppName
        self.lastUsedAt = lastUsedAt
        self.trashedFileNumber = trashedFileNumber

        if let explicitSelection = isSelected {
            self.isSelected = explicitSelection
        } else {
            // Si la app asociada está abierta o requiere revisión, no se marca a ciegas.
            self.isSelected = safetyLevel.isSelectedByDefault && runningAppName == nil
        }
    }

    public func withRunningApp(name: String?, bundleID: String? = nil) -> CleanupItem {
        CleanupItem(
            id: id,
            ruleID: ruleID,
            title: title,
            humanExplanation: humanExplanation,
            consequenceNote: consequenceNote,
            url: url,
            allocatedBytes: allocatedBytes,
            fileCount: fileCount,
            category: category,
            safetyLevel: safetyLevel,
            associatedBundleIdentifier: bundleID ?? associatedBundleIdentifier,
            runningAppName: name,
            lastUsedAt: lastUsedAt,
            trashedFileNumber: trashedFileNumber,
            isSelected: safetyLevel.isSelectedByDefault && name == nil
        )
    }
}

/// Resultado consolidado de un escaneo.
public struct ScanReport: Sendable, Equatable {
    public let mode: ScanMode
    public let scannedAt: Date
    public let durationSeconds: TimeInterval
    public var items: [CleanupItem]
    /// Áreas que no se pudieron leer por completo: con alguna, "sin resultados" no significa "limpio".
    public let unreadableAreas: [String]

    public init(
        mode: ScanMode,
        scannedAt: Date = Date(),
        durationSeconds: TimeInterval,
        items: [CleanupItem],
        unreadableAreas: [String] = []
    ) {
        self.mode = mode
        self.scannedAt = scannedAt
        self.durationSeconds = durationSeconds
        self.items = items
        self.unreadableAreas = unreadableAreas
    }

    public var totalDiscoveredBytes: Int64 {
        items.reduce(0) { $0 + $1.allocatedBytes }
    }

    public var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.allocatedBytes }
    }

    public var safeAutoBytes: Int64 {
        items.filter { $0.safetyLevel == .safeAuto }.reduce(0) { $0 + $1.allocatedBytes }
    }

    public var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    public func items(in category: CleanupCategory) -> [CleanupItem] {
        items.filter { $0.category == category }
    }
}
