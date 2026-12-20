import AppKit
import Foundation

/// Localiza aplicaciones instaladas, incluidas las que están en subcarpetas como /Applications/Utilities.
enum InstalledAppLocator {
    private static let maximumDepth = 3

    static func appURLs(in root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        var apps: [URL] = []
        for case let url as URL in enumerator {
            if Task.isCancelled { break }
            if url.pathExtension.lowercased() == "app" {
                apps.append(url)
                enumerator.skipDescendants()
            } else if enumerator.level >= maximumDepth {
                enumerator.skipDescendants()
            }
        }
        return apps
    }

    /// Consulta si macOS conoce una app con ese identificador en cualquier ubicación, salvo la Papelera.
    static func isRegisteredWithSystem(bundleID: String) -> Bool {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).contains {
            !$0.path.contains("/.Trash/") && FileManager.default.fileExists(atPath: $0.path)
        }
    }
}
