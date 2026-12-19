import Foundation
import OrbitDomain

/// Regla especializada en navegadores: limpia tanto ~/Library/Caches como cachés pesados por perfil
/// (Default, Profile 1, Profile 2...) en Chrome, Arc, Brave y Edge sin tocar cookies, sesiones ni contraseñas.
public struct BrowserCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.browser_caches"
    public let displayName = "Caché web de navegadores y perfiles"
    public let category: CleanupCategory = .browserCaches
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    private struct BrowserTarget: Sendable {
        let name: String
        let bundleID: String
        let relativeCachePath: String
        let chromiumUserDataPath: String?
    }

    private static let targets: [BrowserTarget] = [
        BrowserTarget(
            name: "Safari",
            bundleID: "com.apple.Safari",
            relativeCachePath: "Library/Caches/com.apple.Safari",
            chromiumUserDataPath: nil
        ),
        BrowserTarget(
            name: "Google Chrome",
            bundleID: "com.google.Chrome",
            relativeCachePath: "Library/Caches/Google/Chrome",
            chromiumUserDataPath: "Library/Application Support/Google/Chrome"
        ),
        BrowserTarget(
            name: "Arc",
            bundleID: "company.thebrowser.Browser",
            relativeCachePath: "Library/Caches/Arc",
            chromiumUserDataPath: "Library/Application Support/Arc/User Data"
        ),
        BrowserTarget(
            name: "Brave",
            bundleID: "com.brave.Browser",
            relativeCachePath: "Library/Caches/BraveSoftware/Brave-Browser",
            chromiumUserDataPath: "Library/Application Support/BraveSoftware/Brave-Browser"
        ),
        BrowserTarget(
            name: "Microsoft Edge",
            bundleID: "com.microsoft.edgemac",
            relativeCachePath: "Library/Caches/Microsoft Edge",
            chromiumUserDataPath: "Library/Application Support/Microsoft Edge"
        ),
        BrowserTarget(
            name: "Firefox",
            bundleID: "org.mozilla.firefox",
            relativeCachePath: "Library/Caches/Firefox/Profiles",
            chromiumUserDataPath: nil
        )
    ]

    /// Subcarpetas 100% regenerables dentro de cada perfil Chromium.
    private static let safeProfileCacheSubpaths: [String] = [
        "Service Worker/CacheStorage",
        "Service Worker/ScriptCache",
        "Code Cache",
        "GPUCache",
        "DawnWebGPUCache"
    ]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        var items: [CleanupItem] = []

        for target in Self.targets {
            if Task.isCancelled { break }

            // 1. Caché principal en ~/Library/Caches
            let mainCacheURL = context.homeDirectory.appendingPathComponent(target.relativeCachePath, isDirectory: true)
            if FileManager.default.fileExists(atPath: mainCacheURL.path) {
                let footprint = APFSFileScanner.measureFootprint(at: mainCacheURL)
                if footprint.allocatedBytes >= context.minimumReportableBytes {
                    items.append(
                        CleanupItem(
                            ruleID: id,
                            title: "Caché web de \(target.name)",
                            humanExplanation: "Imágenes, scripts y páginas temporales guardadas para acelerar la navegación.",
                            consequenceNote: "No cierra tus sesiones abiertas ni borra contraseñas, historial o marcadores.",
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

            // 2. Cachés ocultos por perfil (Default, Profile 1...) en Application Support
            if let userDataRel = target.chromiumUserDataPath {
                let userDataURL = context.homeDirectory.appendingPathComponent(userDataRel, isDirectory: true)
                items.append(contentsOf: scanChromiumProfiles(at: userDataURL, target: target, context: context))
            }
        }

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
            let isProfile = (folderName == "Default" || folderName.hasPrefix("Profile "))
            guard isProfile else { continue }

            for subCache in Self.safeProfileCacheSubpaths {
                let candidate = profileDir.appendingPathComponent(subCache, isDirectory: true)
                guard FileManager.default.fileExists(atPath: candidate.path) else { continue }

                let footprint = APFSFileScanner.measureFootprint(at: candidate)
                guard footprint.allocatedBytes >= max(context.minimumReportableBytes, 512 * 1024) else { continue }

                profileItems.append(
                    CleanupItem(
                        ruleID: id,
                        title: "Caché offline de \(target.name) (\(folderName))",
                        humanExplanation: "Datos temporales de aplicaciones web (\(subCache)) ocultos en Datos del Sistema.",
                        consequenceNote: "Tus cuentas iniciadas, pestañas, extensiones y contraseñas no se tocan.",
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
