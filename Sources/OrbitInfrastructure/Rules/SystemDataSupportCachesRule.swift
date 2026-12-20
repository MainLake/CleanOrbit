import Foundation
import OrbitDomain

/// Cazador de "Datos del Sistema": cachés internos ocultos en ~/Library/Application Support
/// (Slack, Discord, VS Code, Notion, Figma, Spotify, Zoom) y actualizaciones antiguas de iOS.
public struct SystemDataSupportCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.application_support_caches"
    public let displayName = String(localized: "Datos internos de aplicaciones")
    public let category: CleanupCategory = .largeApplicationData
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    private static let browserRootsHandledSeparately: Set<String> = [
        "Google", "Arc", "BraveSoftware", "Microsoft Edge", "Firefox"
    ]

    private static let safeInternalCacheFolderNames: [String] = [
        "Cache", "Code Cache", "GPUCache", "DawnCache",
        "DawnWebGPUCache", "CachedData", "CachedExtensionVSIXs",
        "PersistentCache", "Service Worker/CacheStorage"
    ]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let appSupportRoot = context.homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        let appFolders = try DirectoryReader.children(of: appSupportRoot)

        var items: [CleanupItem] = []
        var foundUnreadableFolder = false

        for appFolder in appFolders {
            if Task.isCancelled { break }
            let name = appFolder.lastPathComponent
            if name.hasPrefix("com.apple.") || name == "MobileSync" || name == "CloudDocs" || Self.browserRootsHandledSeparately.contains(name) {
                continue
            }

            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: name)

            for cacheSubpath in Self.safeInternalCacheFolderNames {
                let candidateURL = appFolder.appendingPathComponent(cacheSubpath, isDirectory: true)
                guard FileManager.default.fileExists(atPath: candidateURL.path) else { continue }

                let footprint = APFSFileScanner.measureFootprint(at: candidateURL)
                if footprint.unreadableFolderCount > 0 { foundUnreadableFolder = true }
                guard footprint.allocatedBytes >= max(context.minimumReportableBytes, 512 * 1024) else { continue }

                // Spotify guarda en PersistentCache la música descargada para escuchar sin conexión.
                let mayHoldDownloads = cacheSubpath == "PersistentCache"
                items.append(
                    CleanupItem(
                        ruleID: id,
                        title: String(localized: "Caché de \(resolved.name) (\(cacheSubpath))"),
                        humanExplanation: String(localized: "Archivos temporales que macOS cuenta como «Datos del sistema»."),
                        consequenceNote: mayHoldDownloads
                            ? String(localized: "Sin marcar: puede incluir contenido que descargaste para usar sin conexión.")
                            : String(localized: "\(resolved.name) lo vuelve a crear. No borra tu cuenta ni tus ajustes."),
                        url: candidateURL,
                        allocatedBytes: footprint.allocatedBytes,
                        fileCount: footprint.fileCount,
                        category: category,
                        safetyLevel: mayHoldDownloads ? .reviewRequired : .safeAuto,
                        associatedBundleIdentifier: resolved.bundleID
                    )
                )
            }
        }

        if context.mode == .deepClean {
            for relPath in ["Library/iTunes/iPhone Software Updates", "Library/iTunes/iPad Software Updates"] {
                let updatesURL = context.homeDirectory.appendingPathComponent(relPath, isDirectory: true)
                let footprint = APFSFileScanner.measureFootprint(at: updatesURL)
                if footprint.allocatedBytes >= context.minimumReportableBytes {
                    items.append(
                        CleanupItem(
                            ruleID: id,
                            title: String(localized: "Actualizaciones de iPhone y iPad descargadas"),
                            humanExplanation: String(localized: "Instaladores de iOS que quedaron al actualizar un dispositivo por cable."),
                            consequenceNote: String(localized: "No afecta a tu iPhone ni a sus copias de seguridad."),
                            url: updatesURL,
                            allocatedBytes: footprint.allocatedBytes,
                            fileCount: footprint.fileCount,
                            category: category,
                            safetyLevel: .reviewRequired
                        )
                    )
                }
            }
        }

        if foundUnreadableFolder { throw ScanAccessError(partialItems: items) }
        return items
    }
}
