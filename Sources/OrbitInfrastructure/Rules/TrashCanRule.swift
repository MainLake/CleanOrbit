import Foundation
import OrbitDomain

/// Regla de Papelera: Muestra cuántos gigabytes siguen ocupando espacio físico dentro de ~/.Trash.
public struct TrashCanRule: ScannerRule, Sendable {
    public let id = "orbit.rule.user_trash"
    public let displayName = "Elementos retenidos en la Papelera"
    public let category: CleanupCategory = .trashCan
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let trashRoot = context.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: trashRoot,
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

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: "En Papelera: \(entryURL.lastPathComponent)",
                    humanExplanation: "Archivo que borraste anteriormente, pero sigue ocupando espacio real en tu Mac hasta vaciarlo.",
                    consequenceNote: "Si lo marcas y limpias, se eliminará definitivamente para liberar ese espacio al instante.",
                    url: entryURL,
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
