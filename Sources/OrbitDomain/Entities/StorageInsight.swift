import Foundation

/// Espacio que CleanOrbit explica pero no borra: lo decide el usuario o lo administra otra app.
public struct StorageInsight: Identifiable, Sendable, Equatable {
    public enum Kind: Int, Sendable, CaseIterable, Identifiable {
        case personalFile
        case appData
        case system

        public var id: Int { rawValue }

        public var title: String {
            switch self {
            case .personalFile: return String(localized: "Tus archivos más grandes")
            case .appData: return String(localized: "Datos grandes de tus apps")
            case .system: return String(localized: "macOS y Xcode")
            }
        }
    }

    public let id: String
    public let kind: Kind
    public let title: String
    /// Qué es y cómo reducirlo.
    public let advice: String
    public let allocatedBytes: Int64
    /// nil si no tiene una carpeta que enseñar en Finder.
    public let url: URL?

    public init(id: String, kind: Kind, title: String, advice: String, allocatedBytes: Int64, url: URL?) {
        self.id = id
        self.kind = kind
        self.title = title
        self.advice = advice
        self.allocatedBytes = allocatedBytes
        self.url = url
    }

    /// Descuenta lo que ya se ofrece limpiar, para no contar dos veces el mismo espacio.
    public func excluding(_ items: [CleanupItem], minimumBytes: Int64) -> StorageInsight? {
        guard let path = url?.standardizedFileURL.path else { return self }
        let offered = items.filter { item in
            let itemPath = item.url.standardizedFileURL.path
            return itemPath == path || itemPath.hasPrefix(path + "/")
        }
        if items.contains(where: { path.hasPrefix($0.url.standardizedFileURL.path + "/") }) { return nil }
        let remaining = allocatedBytes - offered.reduce(0) { $0 + $1.allocatedBytes }
        guard offered.isEmpty || remaining >= minimumBytes else { return nil }
        return StorageInsight(id: id, kind: kind, title: title, advice: advice, allocatedBytes: remaining, url: url)
    }
}

/// Explica qué ocupa el espacio que no se puede limpiar directamente.
public protocol StorageInsightsProvider: Sendable {
    func findInsights() async -> [StorageInsight]
}
