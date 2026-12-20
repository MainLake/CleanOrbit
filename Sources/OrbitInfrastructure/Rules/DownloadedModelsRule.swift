import Foundation
import OrbitDomain

/// Regla (Deep Clean): modelos y datos de IA descargados de Hugging Face, uno por uno.
/// Nunca se marcan solos: volver a descargarlos puede tardar y algunos exigen una cuenta con permiso.
public struct DownloadedModelsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.downloaded_models"
    public let displayName = String(localized: "Modelos de IA descargados")
    public let category: CleanupCategory = .developerTools
    public let supportedModes: Set<ScanMode> = [.deepClean]

    /// Hugging Face nombra cada descarga como "models--autor--nombre".
    private static let kinds: [(prefix: String, title: String)] = [
        ("models--", String(localized: "Modelo de IA")), ("datasets--", String(localized: "Datos de IA")), ("spaces--", String(localized: "Proyecto de IA"))
    ]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let hub = context.homeDirectory.appendingPathComponent(".cache/huggingface/hub", isDirectory: true)
        var items: [CleanupItem] = []

        for folder in try DirectoryReader.children(of: hub) {
            if Task.isCancelled { break }
            let folderName = folder.lastPathComponent
            guard let kind = Self.kinds.first(where: { folderName.hasPrefix($0.prefix) }) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: folder)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            let repository = folderName.dropFirst(kind.prefix.count).replacingOccurrences(of: "--", with: "/")
            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "\(kind.title): \(repository.split(separator: "/").last.map(String.init) ?? repository)",
                    humanExplanation: String(localized: "Un programa de tu Mac lo descargó de Hugging Face (\(repository))."),
                    consequenceNote: String(localized: "Si un programa lo necesita, lo descargará otra vez. Consérvalo si lo usas sin internet."),
                    url: folder,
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
