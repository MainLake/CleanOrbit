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

/// Servicio de Papelera nativa y liberación física restringida exclusivamente a ~/.Trash.
public struct WorkspaceTrashService: TrashService, Sendable {
    private let trashPrefix: String

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let homePath = homeDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        self.trashPrefix = homePath + "/.Trash/"
    }

    public func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        await Task.detached(priority: .userInitiated) {
            var records: [TrashedItemRecord] = []
            var failures: [TrashItemFailure] = []
            let fm = FileManager.default

            for url in urls {
                // No sigue enlaces: un comando puede apuntar a una carpeta que ya se movió.
                guard (try? fm.attributesOfItem(atPath: url.path)) != nil else { continue }
                do {
                    var resultingNSURL: NSURL?
                    try fm.trashItem(at: url, resultingItemURL: &resultingNSURL)
                    records.append(
                        TrashedItemRecord(
                            originalURL: url,
                            trashedURL: resultingNSURL as URL?,
                            fileNumber: (resultingNSURL as URL?).flatMap {
                                WorkspaceTrashRestorer.fileNumber(atPath: $0.path)
                            }
                        )
                    )
                } catch let nsError as NSError {
                    failures.append(TrashItemFailure(url: url, humanReason: Self.humanize(error: nsError, url: url)))
                }
            }
            return TrashBatchResult(records: records, failures: failures)
        }.value
    }

    public func permanentlyDeleteFromTrash(urls: [URL]) async -> TrashBatchResult {
        let allowedPrefix = trashPrefix
        return await Task.detached(priority: .userInitiated) {
            var records: [TrashedItemRecord] = []
            var failures: [TrashItemFailure] = []
            let fm = FileManager.default

            for url in urls {
                let normalized = url.resolvingSymlinksInPath().standardizedFileURL.path
                // Seguro físico inquebrantable: removeItem jamás puede ejecutarse fuera de ~/.Trash/
                guard normalized.hasPrefix(allowedPrefix) else {
                    failures.append(
                        TrashItemFailure(
                            url: url,
                            humanReason: String(localized: "Solo se puede borrar para siempre lo que está en la Papelera.")
                        )
                    )
                    continue
                }
                guard fm.fileExists(atPath: normalized) else { continue }
                do {
                    try fm.removeItem(atPath: normalized)
                    records.append(TrashedItemRecord(originalURL: url, trashedURL: nil))
                } catch let nsError as NSError {
                    failures.append(TrashItemFailure(url: url, humanReason: Self.humanize(error: nsError, url: url)))
                }
            }
            return TrashBatchResult(records: records, failures: failures)
        }.value
    }

    private static func humanize(error: NSError, url: URL) -> String {
        let isPermissionError = error.domain == NSCocoaErrorDomain && error.code == NSFileWriteNoPermissionError
        // Un elemento bloqueado también da "sin permiso", pero el Acceso total al disco no lo soluciona.
        if (try? url.resourceValues(forKeys: [.isUserImmutableKey]))?.isUserImmutable == true {
            return String(localized: "Está bloqueado: en Finder, elige Obtener información y desmarca «Bloqueado».")
        }
        if isPermissionError && url.pathComponents.contains("Library") {
            return String(localized: "Para limpiar esta carpeta, activa el Acceso total al disco en Ajustes del Sistema.")
        }
        if isPermissionError {
            return String(localized: "Tu usuario no tiene permiso para moverlo. Puede que sea del administrador del Mac.")
        }
        return error.localizedDescription
    }
}

/// Proveedor y cierre amable de aplicaciones abiertas vía NSWorkspace.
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

    public func terminateGracefully(bundleIdentifier: String) async -> Bool {
        let matches = NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == bundleIdentifier
        }
        guard !matches.isEmpty else { return true }

        for app in matches {
            _ = app.terminate()
        }

        // Esperar hasta ~2.5s a que la app guarde su estado y cierre limpiamente
        for _ in 0..<16 {
            try? await Task.sleep(for: .milliseconds(160))
            let stillOpen = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == bundleIdentifier && !$0.isTerminated
            }
            if !stillOpen { return true }
        }
        return false
    }
}
