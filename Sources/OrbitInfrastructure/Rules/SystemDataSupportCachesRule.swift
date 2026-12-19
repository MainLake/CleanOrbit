import Foundation
import OrbitDomain

/// Cazador de "Datos del Sistema": cachés internos ocultos en ~/Library/Application Support
/// (Slack, Discord, VS Code, Notion, Figma, Spotify, Zoom) y actualizaciones antiguas de iOS.
public struct SystemDataSupportCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.application_support_caches"
    public let displayName = "Cachés ocultos en Datos del Sistema"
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

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let appSupportRoot = context.homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        guard let appFolders = try? FileManager.default.contentsOfDirectory(
            at: appSupportRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanupItem] = []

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
                guard footprint.allocatedBytes >= max(context.minimumReportableBytes, 512 * 1024) else { continue }

                items.append(
                    CleanupItem(
                        ruleID: id,
                        title: "Caché interno de \(resolved.name) (\(cacheSubpath))",
                        humanExplanation: "Datos temporales que macOS esconde dentro de la categoría gris 'Datos del Sistema'.",
                        consequenceNote: "Se regenera automáticamente al usar \(resolved.name), sin borrar tu cuenta ni ajustes.",
                        url: candidateURL,
                        allocatedBytes: footprint.allocatedBytes,
                        fileCount: footprint.fileCount,
                        category: category,
                        safetyLevel: .safeAuto,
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
                            title: "Actualizaciones antiguas descargadas de iPhone/iPad",
                            humanExplanation: "Instaladores de iOS/iPadOS guardados en tu Mac tras actualizar un dispositivo por cable.",
                            consequenceNote: "No afecta a tu iPhone ni a tus respaldos personales.",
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

        return items
    }
}
