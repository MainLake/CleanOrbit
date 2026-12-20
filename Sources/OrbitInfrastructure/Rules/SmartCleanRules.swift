import Foundation
import OrbitDomain

/// Regla (Limpieza rápida): Cachés seguros de aplicaciones en ~/Library/Caches.
public struct UserAppCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.user_app_caches"
    public let displayName = String(localized: "Archivos temporales de aplicaciones")
    public let category: CleanupCategory = .appCaches
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    private static let excludedNames: Set<String> = [
        "com.apple.Safari", "Citro Labs", "Google", "Arc", "BraveSoftware",
        "Microsoft Edge", "Firefox", "Homebrew", "pip",
        "org.swift.swiftpm", "CloudKit", "com.apple.bird",
        "com.apple.icloud.fmfd", "com.apple.ap.adprivacyd",
        "GeoServices", "FamilyCircle"
    ]

    private static let reviewNotes: [String: String] = [
        "ms-playwright": String(localized: "Navegadores para pruebas automáticas. Para recuperarlos, ejecuta «npx playwright install».")
    ]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let cachesRoot = context.homeDirectory.appendingPathComponent("Library/Caches", isDirectory: true)
        let children = try DirectoryReader.children(of: cachesRoot)

        var items: [CleanupItem] = []
        var foundUnreadableFolder = false

        for folderURL in children {
            if Task.isCancelled { break }
            let folderName = folderURL.lastPathComponent
            if Self.excludedNames.contains(folderName) { continue }

            let footprint = APFSFileScanner.measureFootprint(at: folderURL)
            if footprint.unreadableFolderCount > 0 && !folderName.hasPrefix("com.apple.") { foundUnreadableFolder = true }
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: folderName)
            let isKnownRegenerable = RegenerableCacheDetector.isRegenerable(folderURL)
            items.append(
                CleanupItem(
                    ruleID: id,
                    title: String(localized: "Temporales de \(resolved.name)"),
                    humanExplanation: String(localized: "Archivos que \(resolved.name) guarda para cargar más rápido."),
                    consequenceNote: isKnownRegenerable
                        ? String(localized: "No borra documentos, ajustes ni sesiones.")
                        : Self.reviewNotes[folderName]
                            ?? String(localized: "Sin marcar: algunas apps guardan aquí datos que no se recuperan, como historiales."),
                    url: folderURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: isKnownRegenerable ? .safeAuto : .reviewRequired,
                    associatedBundleIdentifier: resolved.bundleID
                )
            )
        }

        if foundUnreadableFolder { throw ScanAccessError(partialItems: items) }
        return items
    }
}

/// Regla (Limpieza rápida): Registros antiguos y reportes de fallos en ~/Library/Logs.
public struct LogsAndCrashReportsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.logs_and_crashes"
    public let displayName = String(localized: "Registros antiguos y reportes de fallos")
    public let category: CleanupCategory = .systemLogsAndCrashes
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let logsRoot = context.homeDirectory.appendingPathComponent("Library/Logs", isDirectory: true)
        let entries = try DirectoryReader.children(of: logsRoot)

        var items: [CleanupItem] = []

        for entryURL in entries {
            if Task.isCancelled { break }
            let footprint = APFSFileScanner.measureFootprint(at: entryURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let rawName = entryURL.deletingPathExtension().lastPathComponent
            let isCrashFolder = rawName == "DiagnosticReports"
            let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: rawName)

            let title = isCrashFolder
                ? String(localized: "Reportes antiguos de cierres inesperados")
                : String(localized: "Registros de diagnóstico de \(resolved.name)")

            let explanation = isCrashFolder
                ? String(localized: "Informes que macOS guarda cuando una app se cierra por un error.")
                : String(localized: "Archivos de texto con la actividad de \(resolved.name).")

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: title,
                    humanExplanation: explanation,
                    consequenceNote: String(localized: "Borrarlos no afecta a tus apps."),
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
