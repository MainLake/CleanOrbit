import Foundation

/// Métrica física calculada sobre un directorio o archivo en APFS.
public struct DirectoryFootprint: Sendable, Equatable {
    public let allocatedBytes: Int64
    public let fileCount: Int
    public let latestModificationDate: Date?

    public init(allocatedBytes: Int64, fileCount: Int, latestModificationDate: Date?) {
        self.allocatedBytes = allocatedBytes
        self.fileCount = fileCount
        self.latestModificationDate = latestModificationDate
    }
}

/// Motor de lectura física en APFS que ignora enlaces simbólicos externos y archivos sin descargar en iCloud.
public enum APFSFileScanner {
    private static let resourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey,
        .ubiquitousItemDownloadingStatusKey,
        .contentModificationDateKey
    ]

    public static func measureFootprint(at targetURL: URL) -> DirectoryFootprint {
        let fm = FileManager.default
        guard let rootValues = try? targetURL.resourceValues(forKeys: resourceKeys) else {
            return DirectoryFootprint(allocatedBytes: 0, fileCount: 0, latestModificationDate: nil)
        }

        // Nunca seguir enlaces simbólicos para evitar salir del perímetro seguro.
        if rootValues.isSymbolicLink == true {
            return DirectoryFootprint(allocatedBytes: 0, fileCount: 0, latestModificationDate: nil)
        }

        if rootValues.isRegularFile == true {
            let bytes = physicalBytes(from: rootValues)
            return DirectoryFootprint(
                allocatedBytes: bytes,
                fileCount: bytes > 0 ? 1 : 0,
                latestModificationDate: rootValues.contentModificationDate
            )
        }

        guard rootValues.isDirectory == true,
              let enumerator = fm.enumerator(
                at: targetURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsPackageDescendants],
                errorHandler: { _, _ in true }
              ) else {
            // Si es un paquete (.app, .bundle), enumerar también su interior sin saltar paquetes.
            return measureDeepDirectory(at: targetURL)
        }

        // Para directorios normales o paquetes (.app), medimos todos los bloques reales internos.
        _ = enumerator
        return measureDeepDirectory(at: targetURL)
    }

    private static func measureDeepDirectory(at directoryURL: URL) -> DirectoryFootprint {
        guard let enumerator = FileManager.default.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return DirectoryFootprint(allocatedBytes: 0, fileCount: 0, latestModificationDate: nil)
        }

        var totalBytes: Int64 = 0
        var count = 0
        var latestDate: Date?

        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }
            guard let values = try? fileURL.resourceValues(forKeys: resourceKeys) else {
                continue
            }

            if values.isSymbolicLink == true {
                if values.isDirectory == true {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard values.isRegularFile == true else { continue }

            let bytes = physicalBytes(from: values)
            if bytes > 0 {
                totalBytes += bytes
                count += 1
                if let modDate = values.contentModificationDate {
                    if let currentLatest = latestDate {
                        if modDate > currentLatest { latestDate = modDate }
                    } else {
                        latestDate = modDate
                    }
                }
            }
        }

        return DirectoryFootprint(
            allocatedBytes: totalBytes,
            fileCount: count,
            latestModificationDate: latestDate
        )
    }

    /// Devuelve únicamente los bytes realmente asignados en el disco local (excluye placeholders de iCloud).
    public static func physicalBytes(from values: URLResourceValues) -> Int64 {
        if let status = values.ubiquitousItemDownloadingStatus,
           status == .notDownloaded {
            return 0
        }

        if let totalAllocated = values.totalFileAllocatedSize {
            return Int64(totalAllocated)
        }
        if let allocated = values.fileAllocatedSize {
            return Int64(allocated)
        }
        if let logical = values.fileSize {
            return Int64(logical)
        }
        return 0
    }
}
