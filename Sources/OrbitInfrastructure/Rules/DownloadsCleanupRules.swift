import Foundation
import OrbitDomain

/// Cuándo llegó algo a la carpeta. Descomprimir o copiar conserva la fecha original de los archivos,
/// así que por sí sola haría pasar por olvidado algo de hoy.
enum DownloadAge {
    static func addedDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate
    }

    static func latest(modified: Date?, added: Date?) -> Date? {
        [modified, added].compactMap { $0 }.max()
    }
}

/// Regla: Instaladores .dmg y .pkg olvidados en Descargas.
public struct ForgottenInstallersRule: ScannerRule, Sendable {
    public let id = "orbit.rule.forgotten_installers"
    public let displayName = String(localized: "Instaladores olvidados en Descargas")
    public let category: CleanupCategory = .oldInstallers
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private static let installerExtensions: Set<String> = ["dmg", "pkg"]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let downloadsURL = context.homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        let entries = try DirectoryReader.children(of: downloadsURL)

        var items: [CleanupItem] = []
        let now = Date()

        for fileURL in entries {
            if Task.isCancelled { break }
            let ext = fileURL.pathExtension.lowercased()
            guard Self.installerExtensions.contains(ext) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: fileURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let ageNote: String
            if let modDate = DownloadAge.latest(modified: footprint.latestModificationDate, added: DownloadAge.addedDate(of: fileURL)) {
                let days = max(0, Int(now.timeIntervalSince(modDate) / 86_400))
                ageNote = days == 0 ? String(localized: "Descargado hoy.") : String(localized: "En Descargas desde hace \(OrbitCountFormatter.string(days, "día", "días")).")
            } else {
                ageNote = String(localized: "En tu carpeta Descargas.")
            }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: String(localized: "Instalador: \(fileURL.lastPathComponent)"),
                    humanExplanation: String(localized: "\(ageNote) Si ya instalaste la app, no necesitas el archivo .\(ext)."),
                    consequenceNote: String(localized: "Irá a la Papelera."),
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
    public let displayName = String(localized: "Archivos grandes y antiguos en Descargas")
    public let category: CleanupCategory = .largeOldFiles
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private let minimumLargeFileBytes: Int64
    private let minimumAgeDays: Int
    private let addedDate: @Sendable (URL) -> Date?

    public init(minimumLargeFileBytes: Int64 = 100 * 1024 * 1024, minimumAgeDays: Int = 30) {
        self.init(minimumLargeFileBytes: minimumLargeFileBytes, minimumAgeDays: minimumAgeDays, addedDate: DownloadAge.addedDate)
    }

    /// Permite probarlo con fechas que macOS no deja cambiar.
    init(minimumLargeFileBytes: Int64, minimumAgeDays: Int, addedDate: @escaping @Sendable (URL) -> Date?) {
        self.minimumLargeFileBytes = minimumLargeFileBytes
        self.minimumAgeDays = minimumAgeDays
        self.addedDate = addedDate
    }

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let downloadsURL = context.homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        let entries = try DirectoryReader.children(of: downloadsURL)

        var items: [CleanupItem] = []
        let now = Date()

        for fileURL in entries {
            if Task.isCancelled { break }
            let ext = fileURL.pathExtension.lowercased()
            // Evitar duplicar instaladores .dmg/.pkg que ya reporta ForgottenInstallersRule
            if ext == "dmg" || ext == "pkg" { continue }

            let footprint = APFSFileScanner.measureFootprint(at: fileURL)
            guard footprint.allocatedBytes >= minimumLargeFileBytes,
                  let modDate = DownloadAge.latest(modified: footprint.latestModificationDate, added: addedDate(fileURL)) else { continue }

            let ageDays = Int(now.timeIntervalSince(modDate) / 86_400)
            guard ageDays >= minimumAgeDays else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: String(localized: "Descarga antigua: \(fileURL.lastPathComponent)"),
                    humanExplanation: String(localized: "Sin cambios desde hace \(OrbitCountFormatter.string(ageDays, "día", "días"))."),
                    consequenceNote: String(localized: "Comprueba que no lo necesitas antes de marcarlo."),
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
