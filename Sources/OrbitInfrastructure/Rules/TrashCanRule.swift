import Foundation
import OrbitDomain

/// Regla de Papelera: Muestra cuántos gigabytes siguen ocupando espacio físico dentro de ~/.Trash.
public struct TrashCanRule: ScannerRule, Sendable {
    public let id = "orbit.rule.user_trash"
    public let displayName = String(localized: "Papelera")
    public let category: CleanupCategory = .trashCan
    public let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]

    public init() {}

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        let trashRoot = context.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        let entries = try DirectoryReader.children(of: trashRoot)

        var items: [CleanupItem] = []

        for entryURL in entries {
            if Task.isCancelled { break }
            // Antes de medir: si lo sustituyen mientras tanto, el número ya no coincidirá y no se borrará.
            let fileNumber = WorkspaceTrashRestorer.fileNumber(atPath: entryURL.path)
            let footprint = APFSFileScanner.measureFootprint(at: entryURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: String(localized: "En la Papelera: \(entryURL.lastPathComponent)"),
                    humanExplanation: String(localized: "Ya lo habías borrado."),
                    consequenceNote: String(localized: "Si lo limpias, se borra para siempre."),
                    url: entryURL,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: .reviewRequired,
                    trashedFileNumber: fileNumber
                )
            )
        }

        return items
    }
}
