import Foundation

/// Un archivo o carpeta que CleanOrbit limpió, con lo necesario para devolverlo a su sitio.
public struct CleanupHistoryItem: Codable, Identifiable, Sendable, Equatable {
    public let id: UUID
    public let title: String
    public let originalURL: URL
    /// nil si se borró para siempre.
    public let trashedURL: URL?
    /// Número de archivo en disco: distingue lo que enviamos de otra cosa con el mismo nombre en la Papelera.
    public let fileNumber: UInt64?
    public let allocatedBytes: Int64
    public var isRestored: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        originalURL: URL,
        trashedURL: URL?,
        fileNumber: UInt64?,
        allocatedBytes: Int64,
        isRestored: Bool = false
    ) {
        self.id = id
        self.title = title
        self.originalURL = originalURL
        self.trashedURL = trashedURL
        self.fileNumber = fileNumber
        self.allocatedBytes = allocatedBytes
        self.isRestored = isRestored
    }

    public init(id: UUID = UUID(), title: String, record: TrashedItemRecord, allocatedBytes: Int64) {
        self.init(
            id: id, title: title, originalURL: record.originalURL, trashedURL: record.trashedURL,
            fileNumber: record.fileNumber, allocatedBytes: allocatedBytes
        )
    }
}

/// Una limpieza completa, tal como la hizo el usuario.
public struct CleanupHistoryEntry: Codable, Identifiable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let title: String
    public var items: [CleanupHistoryItem]

    public var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.allocatedBytes }
    }

    /// Qué se devolvió ya: nada, una parte o todo.
    public enum RestoreState: Sendable, Equatable { case none, partial, full }

    public var restoreState: RestoreState {
        let restored = items.filter(\.isRestored).count
        if restored == 0 { return .none }
        return restored == items.count ? .full : .partial
    }

    public init(id: UUID = UUID(), date: Date = Date(), title: String, items: [CleanupHistoryItem]) {
        self.id = id
        self.date = date
        self.title = title
        self.items = items
    }
}

/// Qué volvió a su sitio y qué no.
public struct RestoreBatchResult: Sendable, Equatable {
    public let restored: [CleanupHistoryItem]
    public let failures: [TrashItemFailure]

    public init(restored: [CleanupHistoryItem], failures: [TrashItemFailure]) {
        self.restored = restored
        self.failures = failures
    }

    public var summary: String {
        var parts: [String] = []
        if !restored.isEmpty {
            let bytes = restored.reduce(Int64(0)) { $0 + $1.allocatedBytes }
            let count = OrbitCountFormatter.string(restored.count, "elemento", "elementos")
            parts.append(String(localized: "De vuelta en su sitio: \(count) (\(OrbitByteFormatter.string(fromBytes: bytes)))."))
        }
        if let first = failures.first {
            let count = OrbitCountFormatter.string(failures.count, "elemento", "elementos")
            parts.append(String(localized: "Sin devolver: \(count). \(first.humanReason)"))
        }
        return parts.isEmpty ? String(localized: "No quedaba nada por devolver.") : parts.joined(separator: " ")
    }
}
