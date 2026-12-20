import Foundation
import OrbitDomain

/// Regla (Deep Clean): descargas que guarda el actualizador de Chrome y de los navegadores basados en él.
public struct UpdaterDownloadsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.updater_downloads"
    public let displayName = String(localized: "Descargas de actualizadores")
    public let category: CleanupCategory = .largeApplicationData
    public let supportedModes: Set<ScanMode> = [.deepClean]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let support = context.homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        var items: [CleanupItem] = []

        for vendor in try DirectoryReader.children(of: support) {
            if Task.isCancelled { break }
            let updaters = ((try? DirectoryReader.children(of: vendor)) ?? [])
                .filter { $0.lastPathComponent.hasSuffix("Updater") }
            for updater in updaters {
                let cache = updater.appendingPathComponent("crx_cache", isDirectory: true)
                let footprint = APFSFileScanner.measureFootprint(at: cache)
                guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }
                items.append(
                    CleanupItem(
                        ruleID: id,
                        title: String(localized: "Actualizaciones guardadas de \(vendor.lastPathComponent)"),
                        humanExplanation: String(localized: "Instaladores que quedan después de actualizar el navegador."),
                        consequenceNote: String(localized: "No afecta al navegador. La próxima actualización puede tardar más."),
                        url: cache,
                        allocatedBytes: footprint.allocatedBytes,
                        fileCount: footprint.fileCount,
                        category: category,
                        safetyLevel: .reviewRequired
                    )
                )
            }
        }
        return items
    }
}
