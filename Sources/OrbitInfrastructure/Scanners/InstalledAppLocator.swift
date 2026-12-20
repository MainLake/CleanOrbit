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
        registeredAppURL(bundleID: bundleID) != nil
    }

    /// La app instalada con ese identificador, con el nombre que ve el usuario.
    static func installedApp(bundleID: String) -> InstalledAppLookup.App? {
        registeredAppURL(bundleID: bundleID).map { describeApp(at: $0, requestedBundleID: bundleID) }
    }

    static func describeApp(at url: URL, requestedBundleID: String) -> InstalledAppLookup.App {
        let bundle = Bundle(url: url)
        // Algunas apps, como WhatsApp, empiezan su nombre con caracteres invisibles.
        let invisible = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let name = ["CFBundleDisplayName", "CFBundleName"].lazy
            .compactMap { bundle?.object(forInfoDictionaryKey: $0) as? String }
            .map { $0.trimmingCharacters(in: invisible) }
            .first { !$0.isEmpty }
        return InstalledAppLookup.App(
            name: name ?? url.deletingPathExtension().lastPathComponent,
            bundleID: bundle?.bundleIdentifier ?? requestedBundleID
        )
    }

    static func isInTrash(_ url: URL) -> Bool {
        // `.Trashes` es la papelera de los discos externos.
        !Set(url.pathComponents).isDisjoint(with: [".Trash", ".Trashes"])
    }

    private static func registeredAppURL(bundleID: String) -> URL? {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).first {
            !isInTrash($0) && FileManager.default.fileExists(atPath: $0.path)
        }
    }
}
