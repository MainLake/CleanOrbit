import Foundation
import OrbitDomain

/// Regla 1 (Smart Clean): Cachés seguros de aplicaciones en ~/Library/Caches.
public struct UserAppCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.user_app_caches"
    public let displayName = "Archivos temporales de aplicaciones"
    public let category: CleanupCategory = .appCaches
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    /// Carpetas gestionadas por reglas especializadas (navegadores/dev) o servicios críticos de iCloud/sistema.
    private static let excludedNames: Set<String> = [
        "com.apple.Safari",
        "Google",
        "Arc",
        "BraveSoftware",
        "Microsoft Edge",
        "Firefox",
        "Homebrew",
        "pip",
        "org.swift.swiftpm",
        "CloudKit",
        "com.apple.bird",
        "com.apple.icloud.fmfd",
        "com.apple.ap.adprivacyd",
        "GeoServices",
        "FamilyCircle"
    ]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let cachesRoot = context.homeDirectory.appendingPathComponent("Library/Caches", isDirectory: true)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: cachesRoot,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanupItem] = []

        for folderURL in children {
            if Task.isCancelled { break }
            let folderName = folderURL.lastPathComponent
            if Self.excludedNames.contains(folderName) { continue }

            let footprint = APFSFileScanner.measureFootprint(at: folderURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: folderName)
            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "Temporales de \(resolved.name)",
                    humanExplanation: "Archivos de acceso rápido (miniaturas y vistas previas) creados por \(resolved.name).",
                    consequenceNote: "Tus documentos, preferencias y cuentas iniciadas permanecen intactos.",
                    url: folderURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: .safeAuto,
                    associatedBundleIdentifier: resolved.bundleID
                )
            )
        }

        return items
    }
}

/// Regla 2 (Smart Clean): Caché web puro de navegadores (sin tocar sesiones, cookies, historial ni contraseñas).
public struct BrowserCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.browser_caches"
    public let displayName = "Caché web de navegadores"
    public let category: CleanupCategory = .browserCaches
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    private struct BrowserTarget: Sendable {
        let name: String
        let bundleID: String
        let relativeCachePath: String
    }

    private static let targets: [BrowserTarget] = [
        BrowserTarget(name: "Safari", bundleID: "com.apple.Safari", relativeCachePath: "Library/Caches/com.apple.Safari"),
        BrowserTarget(name: "Google Chrome", bundleID: "com.google.Chrome", relativeCachePath: "Library/Caches/Google/Chrome"),
        BrowserTarget(name: "Arc", bundleID: "company.thebrowser.Browser", relativeCachePath: "Library/Caches/Arc"),
        BrowserTarget(name: "Brave", bundleID: "com.brave.Browser", relativeCachePath: "Library/Caches/BraveSoftware/Brave-Browser"),
        BrowserTarget(name: "Microsoft Edge", bundleID: "com.microsoft.edgemac", relativeCachePath: "Library/Caches/Microsoft Edge"),
        BrowserTarget(name: "Firefox", bundleID: "org.mozilla.firefox", relativeCachePath: "Library/Caches/Firefox/Profiles")
    ]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        var items: [CleanupItem] = []

        for target in Self.targets {
            if Task.isCancelled { break }
            let url = context.homeDirectory.appendingPathComponent(target.relativeCachePath, isDirectory: true)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: url)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "Caché web de \(target.name)",
                    humanExplanation: "Imágenes, scripts y recursos de sitios visitados guardados para cargar páginas más rápido.",
                    consequenceNote: "No cierra tus sesiones abiertas ni borra contraseñas, historial o marcadores.",
                    url: url,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: .safeAuto,
                    associatedBundleIdentifier: target.bundleID
                )
            )
        }

        return items
    }
}

/// Regla 3 (Smart Clean): Registros antiguos y reportes de fallos en ~/Library/Logs.
public struct LogsAndCrashReportsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.logs_and_crashes"
    public let displayName = "Registros antiguos y reportes de fallos"
    public let category: CleanupCategory = .systemLogsAndCrashes
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let logsRoot = context.homeDirectory.appendingPathComponent("Library/Logs", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: logsRoot,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [CleanupItem] = []

        for entryURL in entries {
            if Task.isCancelled { break }
            let footprint = APFSFileScanner.measureFootprint(at: entryURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let rawName = entryURL.deletingPathExtension().lastPathComponent
            let isCrashFolder = rawName == "DiagnosticReports"
            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: rawName)

            let title = isCrashFolder
                ? "Reportes antiguos de cierres inesperados"
                : "Registros de diagnóstico de \(resolved.name)"

            let explanation = isCrashFolder
                ? "Informes técnicos de errores pasados que macOS guardó por si un desarrollador los necesitaba."
                : "Bitácoras de texto con eventos antiguos de \(resolved.name)."

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: title,
                    humanExplanation: explanation,
                    consequenceNote: "Limpiarlos es 100% seguro y no afecta el funcionamiento de tus programas.",
                    url: entryURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: .safeAuto,
                    associatedBundleIdentifier: resolved.bundleID
                )
            )
        }

        return items
    }
}
