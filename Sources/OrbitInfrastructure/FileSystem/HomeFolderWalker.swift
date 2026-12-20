import Foundation

/// Recorre las carpetas personales (no ~/Library ni las ocultas de la raíz) sin entrar en paquetes como .app o fototecas.
enum HomeFolderWalker {
    enum Step { case descend, skip }

    /// Devuelve false si macOS no dejó leer alguna carpeta.
    static func walk(home: URL, keys: [URLResourceKey], visit: (URL) -> Step) -> Bool {
        guard let roots = try? FileManager.default.contentsOfDirectory(
            at: home, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return false }

        var isComplete = true
        for root in roots where root.lastPathComponent != "Library" {
            if Task.isCancelled { return isComplete }
            guard (try? root.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                _ = visit(root)
                continue
            }
            guard let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants],
                errorHandler: { _, _ in
                    isComplete = false
                    return true
                }
            ) else { continue }

            for case let url as URL in enumerator {
                if Task.isCancelled { return isComplete }
                // Sobre un archivo, skipDescendants() se saltaría el resto de la carpeta que lo contiene.
                if visit(url) == .skip, (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    enumerator.skipDescendants()
                }
            }
        }
        return isComplete
    }
}
