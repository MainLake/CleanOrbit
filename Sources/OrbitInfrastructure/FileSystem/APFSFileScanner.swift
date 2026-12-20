import Darwin
import Foundation

/// Métrica física calculada sobre un directorio o archivo en APFS.
public struct DirectoryFootprint: Sendable, Equatable {
    public private(set) var allocatedBytes: Int64 = 0
    public private(set) var fileCount = 0
    public private(set) var latestModificationDate: Date?
    /// Carpetas que macOS no permitió leer: si hay alguna, `allocatedBytes` es un mínimo.
    public private(set) var unreadableFolderCount = 0

    public init() {}

    mutating func addFile(bytes: Int64, modifiedAt: Date) {
        allocatedBytes += bytes
        fileCount += 1
        latestModificationDate = max(latestModificationDate ?? modifiedAt, modifiedAt)
    }

    mutating func addUnreadableFolder() {
        unreadableFolderCount += 1
    }
}

/// Medición física con `fts`, que lee todos los metadatos en una sola llamada por archivo.
/// No sigue enlaces simbólicos, no sale del volumen y no cuenta archivos sin descargar de iCloud (ocupan 0 bloques).
public enum APFSFileScanner {
    private static let bytesPerBlock: Int64 = 512

    private struct FileIdentity: Hashable {
        let device: dev_t
        let inode: ino_t
    }

    /// Lo que encuentra `walk`. Cada `enterDirectory` tiene su `leaveDirectory`.
    enum WalkEvent {
        case enterDirectory(name: String)
        case leaveDirectory(isReadable: Bool)
        case file(name: String, bytes: Int64, modifiedAt: Date)
        case unreadableItem(name: String)
    }

    public static func measureFootprint(at targetURL: URL) -> DirectoryFootprint {
        var footprint = DirectoryFootprint()
        walk(at: targetURL) { event in
            switch event {
            case .file(_, let bytes, let modifiedAt): footprint.addFile(bytes: bytes, modifiedAt: modifiedAt)
            case .leaveDirectory(isReadable: false), .unreadableItem: footprint.addUnreadableFolder()
            case .enterDirectory, .leaveDirectory: break
            }
        }
        return footprint
    }

    static func walk(at targetURL: URL, onEvent: (WalkEvent) -> Void) {
        guard let path = strdup(targetURL.path) else { return }
        defer { free(path) }

        // FTS_NOCHDIR es imprescindible: sin él, fts cambia el directorio de trabajo de todo el proceso.
        var arguments: [UnsafeMutablePointer<CChar>?] = [path, nil]
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(stream) }

        // Un archivo con varios enlaces duros ocupa sus bloques una sola vez.
        var countedHardLinks = Set<FileIdentity>()

        while let entry = fts_read(stream) {
            if Task.isCancelled { break }

            switch Int32(entry.pointee.fts_info) {
            case FTS_D:
                onEvent(.enterDirectory(name: name(of: entry)))
            case FTS_DP:
                onEvent(.leaveDirectory(isReadable: true))
            case FTS_DNR:
                onEvent(.leaveDirectory(isReadable: false))
            case FTS_F:
                guard let info = entry.pointee.fts_statp?.pointee else { continue }
                let bytes = Int64(info.st_blocks) * bytesPerBlock
                guard bytes > 0 else { continue }
                if info.st_nlink > 1,
                   !countedHardLinks.insert(FileIdentity(device: info.st_dev, inode: info.st_ino)).inserted {
                    continue
                }
                let modifiedAt = Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
                onEvent(.file(name: name(of: entry), bytes: bytes, modifiedAt: modifiedAt))
            case FTS_NS where [EPERM, EACCES].contains(entry.pointee.fts_errno):
                onEvent(.unreadableItem(name: name(of: entry)))
            default:
                continue
            }
        }
    }

    private static func name(of entry: UnsafeMutablePointer<FTSENT>) -> String {
        let nameOffset = Int(entry.pointee.fts_pathlen) - Int(entry.pointee.fts_namelen)
        return String(cString: entry.pointee.fts_path + max(0, nameOffset))
    }
}
