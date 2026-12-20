import Foundation
import OrbitDomain

/// Regla especializada en navegadores: limpia tanto ~/Library/Caches como cachés pesados por perfil
/// (Default, Profile 1, Profile 2...) en Chrome, Arc, Brave y Edge sin tocar cookies, sesiones ni contraseñas.
public struct BrowserCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.browser_caches"
    public let displayName = String(localized: "Temporales de navegadores")
    public let category: CleanupCategory = .browserCaches
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    /// Subcarpetas 100% regenerables dentro de cada perfil Chromium.
    private static let safeProfileCacheSubpaths: [String] = [
        "Service Worker/CacheStorage",
        "Service Worker/ScriptCache",
        "Code Cache",
        "GPUCache",
        "DawnWebGPUCache"
    ]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        var items: [CleanupItem] = []
        var foundUnreadableFolder = false

        for target in BrowserTarget.all {
            if Task.isCancelled { break }

            // 1. Cachés principales en ~/Library/Caches o en el contenedor del navegador
            for cachePath in target.cachePaths {
                let mainCacheURL = context.homeDirectory.appendingPathComponent(cachePath, isDirectory: true)
                foundUnreadableFolder = foundUnreadableFolder || DirectoryReader.isUnreadableDirectory(mainCacheURL)
                if FileManager.default.fileExists(atPath: mainCacheURL.path) {
                    let footprint = APFSFileScanner.measureFootprint(at: mainCacheURL)
                    if footprint.allocatedBytes >= context.minimumReportableBytes {
                        items.append(
                            CleanupItem(
                                ruleID: id,
                                title: String(localized: "Temporales de \(target.name)"),
                                humanExplanation: String(localized: "Copias de páginas e imágenes que ya visitaste."),
                                consequenceNote: String(localized: "No cierra sesiones ni borra contraseñas, historial o marcadores."),
                                url: mainCacheURL,
                                allocatedBytes: footprint.allocatedBytes,
                                fileCount: footprint.fileCount,
                                category: category,
                                safetyLevel: .safeAuto,
                                associatedBundleIdentifier: target.bundleID
                            )
                        )
                    }
                }
            }

            // 2. Cachés ocultos por perfil (Default, Profile 1...) en Application Support
            if let userDataRel = target.chromiumUserDataPath {
                let userDataURL = context.homeDirectory.appendingPathComponent(userDataRel, isDirectory: true)
                foundUnreadableFolder = foundUnreadableFolder || DirectoryReader.isUnreadableDirectory(userDataURL)
                items.append(contentsOf: scanChromiumProfiles(at: userDataURL, target: target, context: context))
            }
        }

        if foundUnreadableFolder { throw ScanAccessError(partialItems: items) }
        return items
    }

    private func scanChromiumProfiles(
        at userDataURL: URL,
        target: BrowserTarget,
        context: ScanContext
    ) -> [CleanupItem] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: userDataURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var profileItems: [CleanupItem] = []

        for profileDir in entries {
            let folderName = profileDir.lastPathComponent
            // Algunos navegadores permiten nombrar la carpeta del perfil; todas guardan un archivo Preferences.
            let isProfile = folderName == "Default" || folderName.hasPrefix("Profile ")
                || FileManager.default.fileExists(atPath: profileDir.appendingPathComponent("Preferences").path)
            guard isProfile else { continue }

            for subCache in Self.safeProfileCacheSubpaths {
                let candidate = profileDir.appendingPathComponent(subCache, isDirectory: true)
                guard FileManager.default.fileExists(atPath: candidate.path) else { continue }

                let footprint = APFSFileScanner.measureFootprint(at: candidate)
                guard footprint.allocatedBytes >= max(context.minimumReportableBytes, 512 * 1024) else { continue }

                profileItems.append(
                    CleanupItem(
                        ruleID: id,
                        title: String(localized: "Temporales de \(target.name) (\(folderName))"),
                        humanExplanation: String(localized: "Archivos temporales de páginas web (\(subCache))."),
                        consequenceNote: String(localized: "No cierra sesiones ni borra contraseñas, historial o marcadores."),
                        url: candidate,
                        allocatedBytes: footprint.allocatedBytes,
                        fileCount: footprint.fileCount,
                        category: category,
                        safetyLevel: .safeAuto,
                        associatedBundleIdentifier: target.bundleID
                    )
                )
            }
        }

        return profileItems
    }
}
