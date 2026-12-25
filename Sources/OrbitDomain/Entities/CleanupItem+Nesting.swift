import Foundation

/// Elementos que están dentro de otros, como el `node_modules` de un proyecto olvidado en Descargas.
extension CleanupItem {
    private var pathPrefix: String { url.standardizedFileURL.path + "/" }

    public func isInside(_ other: CleanupItem) -> Bool {
        pathPrefix != other.pathPrefix && pathPrefix.hasPrefix(other.pathPrefix)
    }

    /// Descuenta de cada carpeta lo que ya aparece por separado, para que el total no lo sume dos veces.
    static func withoutDoubleCounting(_ items: [CleanupItem]) -> [CleanupItem] {
        items.compactMap { item -> CleanupItem? in
            let nested = items.filter { $0.isInside(item) }
            guard !nested.isEmpty else { return item }
            let outermost = nested.filter { candidate in !nested.contains { candidate.isInside($0) } }
            let remaining = item.allocatedBytes - outermost.reduce(0) { $0 + $1.allocatedBytes }
            return remaining > 0 ? item.withAllocatedBytes(remaining) : nil
        }
        .sorted { $0.allocatedBytes > $1.allocatedBytes }
    }

    private func withAllocatedBytes(_ bytes: Int64) -> CleanupItem {
        var copy = CleanupItem(
            id: id, ruleID: ruleID, title: title, humanExplanation: humanExplanation, consequenceNote: consequenceNote,
            url: url, allocatedBytes: bytes, fileCount: fileCount, category: category, safetyLevel: safetyLevel,
            associatedBundleIdentifier: associatedBundleIdentifier, runningAppName: runningAppName,
            lastUsedAt: lastUsedAt, trashedFileNumber: trashedFileNumber
        )
        copy.isSelected = isSelected
        return copy
    }
}
