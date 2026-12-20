import Foundation
import OrbitDomain

/// Lectura de carpetas que distingue "no existe" (nada que limpiar) de "macOS no nos deja leerla".
enum DirectoryReader {
    static func children(of directory: URL) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            throw ScanAccessError()
        }
    }

    static func isUnreadableDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        return (try? FileManager.default.contentsOfDirectory(atPath: url.path)) == nil
    }
}
