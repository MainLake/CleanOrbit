import Foundation
import OrbitDomain

/// Lo que se movió de verdad, con su nombre y su tamaño. Sirve para el historial y para el total anunciado.
extension InstalledAppRecord {
    func historyItems(for records: [TrashedItemRecord]) -> [CleanupHistoryItem] {
        records.map { record in
            let isBundle = record.originalURL == bundleURL
            return CleanupHistoryItem(
                title: isBundle ? displayName : String(localized: "Datos de \(displayName)"),
                record: record,
                allocatedBytes: isBundle ? appBundleBytes : supportSizes[record.originalURL] ?? 0
            )
        }
    }
}

extension [OrphanedLeftover] {
    func historyItems(for records: [TrashedItemRecord]) -> [CleanupHistoryItem] {
        records.map { record in
            let orphan = first { $0.url == record.originalURL }
            return CleanupHistoryItem(
                title: orphan?.suspectedAppName ?? record.originalURL.lastPathComponent,
                record: record, allocatedBytes: orphan?.allocatedBytes ?? 0
            )
        }
    }
}
