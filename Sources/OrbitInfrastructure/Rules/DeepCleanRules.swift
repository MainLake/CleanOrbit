import Foundation
import OrbitDomain

/// Regla 4 (Deep Clean): Instaladores .dmg y .pkg olvidados en Descargas.
public struct ForgottenInstallersRule: ScannerRule, Sendable {
    public let id = "orbit.rule.forgotten_installers"
    public let displayName = "Instaladores olvidados en Descargas"
    public let category: CleanupCategory = .oldInstallers
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private static let installerExtensions: Set<String> = ["dmg", "pkg"]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let downloadsURL = context.homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: downloadsURL,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanupItem] = []
        let now = Date()

        for fileURL in entries {
            if Task.isCancelled { break }
            let ext = fileURL.pathExtension.lowercased()
            guard Self.installerExtensions.contains(ext) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: fileURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let ageNote: String
            if let modDate = footprint.latestModificationDate {
                let days = max(0, Int(now.timeIntervalSince(modDate) / 86_400))
                ageNote = days == 0 ? "Descargado hoy." : "Guardado en Descargas hace \(days) días."
            } else {
                ageNote = "Guardado en tu carpeta de Descargas."
            }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "Instalador: \(fileURL.lastPathComponent)",
                    humanExplanation: "\(ageNote) Una vez instalada una app en Aplicaciones, el archivo .\(ext) original ya no se necesita.",
                    consequenceNote: "Se enviará a la Papelera por si aún necesitas reinstalarlo.",
                    url: fileURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: 1,
                    category: category,
                    safetyLevel: .reviewRequired
                )
            )
        }

        return items
    }
}

/// Regla 5 (Deep Clean): Cazador de "Datos del Sistema" — cachés ocultos dentro de ~/Library/Application Support
/// (especialmente apps Electron como Slack, Discord, VS Code, Notion, Figma, Spotify y actualizaciones iOS antiguas).
public struct SystemDataSupportCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.application_support_caches"
    public let displayName = "Cachés ocultos en Datos del Sistema"
    public let category: CleanupCategory = .largeApplicationData
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    /// Subcarpetas puramente de caché técnico que apps modernas crean dentro de Application Support.
    private static let safeInternalCacheFolderNames: [String] = [
        "Cache",
        "Code Cache",
        "GPUCache",
        "DawnCache",
        "DawnWebGPUCache",
        "CachedData",
        "CachedExtensionVSIXs",
        "PersistentCache",
        "Service Worker/CacheStorage"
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
            let appFolderName = appFolder.lastPathComponent
            if appFolderName.hasPrefix("com.apple.") || appFolderName == "MobileSync" || appFolderName == "CloudDocs" {
                continue
            }

            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: appFolderName)

            for cacheSubpath in Self.safeInternalCacheFolderNames {
                let candidateURL = appFolder.appendingPathComponent(cacheSubpath, isDirectory: true)
                guard FileManager.default.fileExists(atPath: candidateURL.path) else { continue }

                let footprint = APFSFileScanner.measureFootprint(at: candidateURL)
                guard footprint.allocatedBytes >= max(context.minimumReportableBytes, 512 * 1024) else { continue }

                items.append(
                    CleanupItem(
                        ruleID: id,
                        title: "Caché interno de \(resolved.name) (\(cacheSubpath))",
                        humanExplanation: "Datos temporales que macOS agrupa dentro de la barra gris 'Datos del Sistema'.",
                        consequenceNote: "Se regenera solo al usar \(resolved.name), sin borrar tu configuración ni cuenta.",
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

        // Actualizaciones .ipsw antiguas de iPhone/iPad guardadas por Finder
        if context.mode == .deepClean {
            let iosUpdatesPaths = [
                "Library/iTunes/iPhone Software Updates",
                "Library/iTunes/iPad Software Updates"
            ]
            for relPath in iosUpdatesPaths {
                let updatesURL = context.homeDirectory.appendingPathComponent(relPath, isDirectory: true)
                let footprint = APFSFileScanner.measureFootprint(at: updatesURL)
                if footprint.allocatedBytes >= context.minimumReportableBytes {
                    items.append(
                        CleanupItem(
                            ruleID: id,
                            title: "Actualizaciones antiguas descargadas de iPhone/iPad",
                            humanExplanation: "Instaladores de iOS/iPadOS que Finder guardó tras actualizar un dispositivo por cable.",
                            consequenceNote: "No afecta a tu iPhone ni a tus respaldos.",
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

/// Regla 6 (Deep Clean): Herramientas avanzadas y de desarrollo (solo aparece si existen en el Mac).
public struct DeveloperCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.developer_caches"
    public let displayName = "Caché de herramientas avanzadas y desarrollo"
    public let category: CleanupCategory = .developerTools
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private struct DevTarget: Sendable {
        let title: String
        let relativePath: String
        let explanation: String
        let consequence: String
        let safety: SafetyLevel
        let bundleID: String?
    }

    private static let targets: [DevTarget] = [
        DevTarget(
            title: "Compilaciones temporales de Xcode (DerivedData)",
            relativePath: "Library/Developer/Xcode/DerivedData",
            explanation: "Archivos intermedios generados al compilar proyectos en Xcode. Suelen ocupar decenas de gigabytes.",
            consequence: "Tus proyectos y código fuente no se tocan; Xcode solo tardará un poco más la próxima vez que compiles.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Símbolos antiguos de dispositivos iOS en Xcode",
            relativePath: "Library/Developer/Xcode/iOS DeviceSupport",
            explanation: "Archivos de depuración de versiones pasadas de iOS conectadas por cable.",
            consequence: "Si conectas un iPhone para programar, Xcode volverá a preparar únicamente la versión actual.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Descargas en caché de Homebrew",
            relativePath: "Library/Caches/Homebrew",
            explanation: "Instaladores antiguos descargados previamente por el gestor de paquetes Homebrew.",
            consequence: "Tus programas instalados con Homebrew seguirán funcionando con normalidad.",
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: "Caché de paquetes SwiftPM",
            relativePath: "Library/Caches/org.swift.swiftpm",
            explanation: "Repositorios temporales descargados al compilar paquetes Swift.",
            consequence: "Se vuelven a descargar automáticamente cuando un proyecto los requiere.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Caché de paquetes Node.js (npm)",
            relativePath: ".npm/_cacache",
            explanation: "Copias locales de librerías JavaScript descargadas en instalaciones anteriores.",
            consequence: "No afecta tus carpetas node_modules actuales.",
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: "Caché de paquetes Python (pip)",
            relativePath: "Library/Caches/pip",
            explanation: "Instaladores wheel descargados previamente al instalar librerías de Python.",
            consequence: "Tus entornos virtuales y scripts de Python permanecen intactos.",
            safety: .safeAuto,
            bundleID: nil
        )
    ]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        var items: [CleanupItem] = []

        for target in Self.targets {
            if Task.isCancelled { break }
            let url = context.homeDirectory.appendingPathComponent(target.relativePath, isDirectory: true)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: url)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: target.title,
                    humanExplanation: target.explanation,
                    consequenceNote: target.consequence,
                    url: url,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: target.safety,
                    associatedBundleIdentifier: target.bundleID
                )
            )
        }

        return items
    }
}

/// Catálogo oficial extensible de reglas de CleanOrbit.
public enum DefaultRulesCatalog {
    public static func makeAllRules() -> [any ScannerRule] {
        [
            UserAppCachesRule(),
            BrowserCachesRule(),
            LogsAndCrashReportsRule(),
            SystemDataSupportCachesRule(),
            ForgottenInstallersRule(),
            DeveloperCachesRule()
        ]
    }
}
