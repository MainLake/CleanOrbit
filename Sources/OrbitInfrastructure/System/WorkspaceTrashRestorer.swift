import Darwin
import Foundation
import OrbitDomain

/// Saca elementos de ~/.Trash hacia su ubicación original, sin reemplazar nunca lo que ya exista allí.
public struct WorkspaceTrashRestorer: TrashRestorer, Sendable {
    private let trashPath: String
    private let cloudPath: String

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let homePath = homeDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        self.trashPath = homePath + "/.Trash"
        self.cloudPath = homePath + "/Library/Mobile Documents/"
    }

    public func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> {
        await Task.detached(priority: .userInitiated) {
            Set(items.filter { verifiedTrashPath(for: $0) != nil }.map(\.id))
        }.value
    }

    public func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult {
        await Task.detached(priority: .userInitiated) {
            var restored: [CleanupHistoryItem] = []
            var failures: [TrashItemFailure] = []
            for item in items {
                if let reason = restoreFailure(for: item) {
                    failures.append(TrashItemFailure(url: item.originalURL, humanReason: reason))
                } else {
                    restored.append(item)
                }
            }
            return RestoreBatchResult(restored: restored, failures: failures)
        }.value
    }

    /// Número de archivo en APFS: se conserva al mover y no se reutiliza. No sigue enlaces simbólicos.
    static func fileNumber(atPath path: String) -> UInt64? {
        var info = stat()
        return lstat(path, &info) == 0 ? UInt64(info.st_ino) : nil
    }

    /// Solo acepta elementos situados directamente en la Papelera y que sean los mismos que enviamos.
    private func verifiedTrashPath(for item: CleanupHistoryItem) -> String? {
        guard let url = item.trashedURL, let expected = item.fileNumber else { return nil }
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        // iCloud Drive tiene su propia Papelera dentro de la carpeta donde macOS lo guarda.
        let isCloudTrash = parent.hasPrefix(cloudPath) && parent.hasSuffix("/.Trash")
        let path = parent + "/" + url.lastPathComponent
        guard parent == trashPath || isCloudTrash, Self.fileNumber(atPath: path) == expected else { return nil }
        return path
    }

    /// nil si volvió a su sitio; si no, el motivo en lenguaje claro.
    private func restoreFailure(for item: CleanupHistoryItem) -> String? {
        guard let source = verifiedTrashPath(for: item) else { return String(localized: "Ya no está en la Papelera.") }

        let folder = item.originalURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return String(localized: "No se pudo recrear la carpeta donde estaba. Sigue en la Papelera.")
        }

        // RENAME_EXCL hace que el propio sistema rechace el movimiento si el destino ya existe.
        guard renamex_np(source, item.originalURL.path, UInt32(RENAME_EXCL)) != 0 else { return nil }
        switch errno {
        case EEXIST, ENOTEMPTY:
            return String(localized: "Ya hay una versión nueva en su sitio. La anterior sigue en la Papelera.")
        case EPERM, EACCES:
            return String(localized: "macOS no permitió sacarlo. Ábrelo en la Papelera y elige «Sacar de la Papelera».")
        default:
            return String(localized: "\(String(cString: strerror(errno))). Sigue en la Papelera.")
        }
    }
}
