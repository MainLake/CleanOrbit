import Foundation
import OrbitDomain

/// Regla: Instaladores .dmg y .pkg olvidados en Descargas.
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
                    humanExplanation: "\(ageNote) Una vez instalada la app en Aplicaciones, el archivo .\(ext) original ya no hace falta.",
                    consequenceNote: "Se enviará primero a la Papelera por si aún necesitas reinstalarlo.",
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

/// Regla (Deep Clean): Archivos muy grandes y antiguos olvidados en Descargas (videos, zips, ISOs > 100 MB y > 30 días).
public struct LargeOldDownloadsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.large_old_downloads"
    public let displayName = "Archivos pesados antiguos en Descargas"
    public let category: CleanupCategory = .largeOldFiles
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private let minimumLargeFileBytes: Int64
    private let minimumAgeDays: Int

    public init(minimumLargeFileBytes: Int64 = 100 * 1024 * 1024, minimumAgeDays: Int = 30) {
        self.minimumLargeFileBytes = minimumLargeFileBytes
        self.minimumAgeDays = minimumAgeDays
    }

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
            // Evitar duplicar instaladores .dmg/.pkg que ya reporta ForgottenInstallersRule
            if ext == "dmg" || ext == "pkg" { continue }

            let footprint = APFSFileScanner.measureFootprint(at: fileURL)
            guard footprint.allocatedBytes >= minimumLargeFileBytes,
                  let modDate = footprint.latestModificationDate else { continue }

            let ageDays = Int(now.timeIntervalSince(modDate) / 86_400)
            guard ageDays >= minimumAgeDays else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "Descarga antigua: \(fileURL.lastPathComponent)",
                    humanExplanation: "Archivo pesado sin modificar desde hace \(ageDays) días en tu carpeta de Descargas.",
                    consequenceNote: "Desmarcado por seguridad: márcalo solo si confirmas que ya no necesitas este archivo.",
                    url: fileURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: .reviewRequired
                )
            )
        }

        return items
    }
}
