import Foundation
import OrbitDomain

/// Historial en un archivo JSON dentro de ~/Library/Application Support/CleanOrbit. Nunca sale de este Mac.
public actor FileCleanupHistoryStore: CleanupHistoryStore {
    private let fileURL: URL

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.fileURL = homeDirectory.appendingPathComponent("Library/Application Support/CleanOrbit/history.json")
    }

    public func load() -> [CleanupHistoryEntry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        if let entries = try? JSONDecoder().decode([CleanupHistoryEntry].self, from: data) { return entries }

        // Si está dañado se aparta en vez de sobrescribirlo.
        let damaged = fileURL.deletingPathExtension().appendingPathExtension("damaged-\(UUID().uuidString).json")
        try? FileManager.default.moveItem(at: fileURL, to: damaged)
        return []
    }

    public func save(_ entries: [CleanupHistoryEntry]) {
        let folder = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
