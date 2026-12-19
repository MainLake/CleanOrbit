import AppKit
import Foundation
import OrbitDomain

/// Proveedor nativo de métricas de volumen APFS y verificación de Acceso Total al Disco (TCC).
public struct MacDiskMetricsProvider: DiskMetricsProvider, Sendable {
    public init() {}

    public func fetchStartupDiskOverview() async throws -> DiskOverview {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeLocalizedNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]
        let values = try rootURL.resourceValues(forKeys: keys)

        let name = values.volumeLocalizedName ?? "Macintosh HD"
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let available = Int64(values.volumeAvailableCapacity ?? 0)
        let availableWithPurgeable = values.volumeAvailableCapacityForImportantUsage ?? available

        return DiskOverview(
            volumeName: name,
            totalCapacityBytes: total,
            availableBytes: available,
            availableIncludingPurgeableBytes: availableWithPurgeable
        )
    }

    public func hasFullDiskAccess() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let protectedProbePaths = [
            home.appendingPathComponent("Library/Safari"),
            home.appendingPathComponent("Library/Messages"),
            URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC")
        ]

        for probe in protectedProbePaths where FileManager.default.fileExists(atPath: probe.path) {
            if (try? FileManager.default.contentsOfDirectory(atPath: probe.path)) != nil {
                return true
            }
        }
        return false
    }
}

/// Servicio de Papelera nativa (Trash-First Policy).
public struct WorkspaceTrashService: TrashService, Sendable {
    public init() {}

    public func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        await Task.detached(priority: .userInitiated) {
            var trashed: [URL] = []
            var failures: [TrashItemFailure] = []
            let fm = FileManager.default

            for url in urls {
                guard fm.fileExists(atPath: url.path) else {
                    continue
                }
                do {
                    try fm.trashItem(at: url, resultingItemURL: nil)
                    trashed.append(url)
                } catch let nsError as NSError {
                    let friendly = Self.humanize(error: nsError)
                    failures.append(TrashItemFailure(url: url, humanReason: friendly))
                }
            }

            return TrashBatchResult(trashedURLs: trashed, failures: failures)
        }.value
    }

    private static func humanize(error: NSError) -> String {
        if error.domain == NSCocoaErrorDomain && error.code == NSFileWriteNoPermissionError {
            return "macOS requiere activar 'Acceso total al disco' en Ajustes del Sistema para limpiar esta carpeta."
        }
        return error.localizedDescription
    }
}

/// Proveedor de aplicaciones abiertas en este momento vía NSWorkspace.
public struct WorkspaceRunningAppsProvider: RunningAppsProvider, Sendable {
    public init() {}

    public func runningApplicationsByBundleID() -> [String: String] {
        var mapping: [String: String] = [:]
        for app in NSWorkspace.shared.runningApplications {
            if let bundleID = app.bundleIdentifier {
                mapping[bundleID] = app.localizedName ?? bundleID
            }
        }
        return mapping
    }
}
