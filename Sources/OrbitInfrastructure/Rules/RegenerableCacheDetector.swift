import Foundation

/// Decide si una carpeta de ~/Library/Caches se puede regenerar, por su nombre o por su contenido.
enum RegenerableCacheDetector {
    private static let knownNames: Set<String> = [
        "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.VSCode",
        "com.todesktop.230313mzl4w4u92", "notion.id", "com.figma.Desktop",
        "com.openai.chat", "com.anthropic.claudefordesktop",
        "Yarn", "CocoaPods", "node-gyp", "go-build", "typescript"
    ]

    /// Archivos que crea macOS (URLCache) para guardar respuestas web de cualquier app.
    private static let webCacheNames: Set<String> = [
        "Cache.db", "Cache.db-shm", "Cache.db-wal", "fsCachedData", ".DS_Store"
    ]

    static func isRegenerable(_ folder: URL) -> Bool {
        if knownNames.contains(folder.lastPathComponent) { return true }
        guard let names = contents(of: folder), names.contains("Cache.db") else { return false }

        // Basta un archivo que no reconozcamos para dejar la carpeta en "Revisión sugerida".
        return names.allSatisfy { name in
            webCacheNames.contains(name)
                || name == "update.zip"
                || (name == "pending" && isDownloadedUpdate(folder.appendingPathComponent(name)))
        }
    }

    /// Actualización ya descargada por la app; si falta, la app la vuelve a descargar.
    private static func isDownloadedUpdate(_ folder: URL) -> Bool {
        guard let names = contents(of: folder), names.contains("update-info.json") else { return false }
        return names.allSatisfy { $0 == "update-info.json" || $0 == ".DS_Store" || $0.lowercased().hasSuffix(".zip") }
    }

    private static func contents(of folder: URL) -> [String]? {
        try? FileManager.default.contentsOfDirectory(atPath: folder.path)
    }
}
