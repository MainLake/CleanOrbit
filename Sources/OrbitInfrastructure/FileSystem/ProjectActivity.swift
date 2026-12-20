import Foundation

/// Cuándo se trabajó por última vez en un proyecto, mirando su código y lo que generó.
enum ProjectActivity {
    private static let maximumEntries = 20_000

    /// nil si no se puede saber con certeza: mejor no opinar que dar por abandonado un proyecto vivo.
    static func lastUsed(artifact: URL) -> Date? {
        let project = artifact.deletingLastPathComponent()
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        var isComplete = true
        guard let enumerator = FileManager.default.enumerator(
            at: project, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in
                isComplete = false
                return true
            }
        ) else { return nil }

        var dates = generatedDates(in: artifact)
        var visited = 0
        for case let url as URL in enumerator {
            visited += 1
            if visited > maximumEntries || Task.isCancelled { return nil }
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isRegularFile == true {
                if let date = values?.contentModificationDate { dates.append(date) }
            } else if ProjectArtifact(rawValue: url.lastPathComponent) != nil {
                enumerator.skipDescendants()
            }
        }
        return isComplete ? dates.max() : nil
    }

    /// Instalar o compilar también es usar el proyecto, aunque el código no cambie.
    private static func generatedDates(in artifact: URL) -> [Date] {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: artifact, includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        return ([artifact] + children).compactMap {
            (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
    }
}
