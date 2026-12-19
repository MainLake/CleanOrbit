import Foundation
import OrbitDomain

/// Escáner del Desinstalador Completo y detector de residuos huérfanos de apps ya borradas.
public struct MacAppInventoryScanner: AppInventoryScanner, Sendable {
    private let homeDirectory: URL
    private let runningAppsProvider: any RunningAppsProvider

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        runningAppsProvider: any RunningAppsProvider
    ) {
        self.homeDirectory = homeDirectory
        self.runningAppsProvider = runningAppsProvider
    }

    public func scanInventory() async -> AppInventoryReport {
        let home = homeDirectory
        let runningMap = runningAppsProvider.runningApplicationsByBundleID()

        return await Task.detached(priority: .userInitiated) {
            let appRoots = [
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                home.appendingPathComponent("Applications", isDirectory: true)
            ]

            var installedRecords: [InstalledAppRecord] = []
            var installedBundleIDs = Set<String>()
            var installedNormalizedNames = Set<String>()

            for root in appRoots {
                guard let urls = try? FileManager.default.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for appURL in urls where appURL.pathExtension.lowercased() == "app" {
                    if Task.isCancelled { break }
                    guard let bundle = Bundle(url: appURL),
                          let bundleID = bundle.bundleIdentifier else { continue }

                    let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                        ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                        ?? appURL.deletingPathExtension().lastPathComponent
                    let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

                    installedBundleIDs.insert(bundleID.lowercased())
                    installedNormalizedNames.insert(displayName.lowercased())
                    installedNormalizedNames.insert(appURL.deletingPathExtension().lastPathComponent.lowercased())

                    let appFootprint = APFSFileScanner.measureFootprint(at: appURL)
                    let relatedURLs = Self.findRelatedSupportURLs(
                        bundleID: bundleID,
                        appName: displayName,
                        homeDirectory: home
                    )
                    let supportBytes = relatedURLs.reduce(Int64(0)) { acc, url in
                        acc + APFSFileScanner.measureFootprint(at: url).allocatedBytes
                    }

                    let isAppleOrSystem = bundleID.hasPrefix("com.apple.") || appURL.path.hasPrefix("/System/")
                    let isRunning = runningMap[bundleID] != nil

                    installedRecords.append(
                        InstalledAppRecord(
                            displayName: displayName,
                            bundleIdentifier: bundleID,
                            version: version,
                            bundleURL: appURL,
                            appBundleBytes: appFootprint.allocatedBytes,
                            supportURLs: relatedURLs,
                            supportBytes: supportBytes,
                            isSystemOrProtected: isAppleOrSystem,
                            isCurrentlyRunning: isRunning
                        )
                    )
                }
            }

            // También registrar apps del sistema en /System/Applications para no marcarlas falsamente como huérfanas.
            if let sysApps = try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: "/System/Applications"),
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                for sysURL in sysApps where sysURL.pathExtension == "app" {
                    if let b = Bundle(url: sysURL), let id = b.bundleIdentifier {
                        installedBundleIDs.insert(id.lowercased())
                    }
                }
            }

            installedRecords.sort { $0.totalFootprintBytes > $1.totalFootprintBytes }

            let orphans = Self.detectOrphanedLeftovers(
                homeDirectory: home,
                installedBundleIDs: installedBundleIDs,
                installedNames: installedNormalizedNames
            )

            return AppInventoryReport(apps: installedRecords, orphanedLeftovers: orphans)
        }.value
    }

    private static func findRelatedSupportURLs(
        bundleID: String,
        appName: String,
        homeDirectory: URL
    ) -> [URL] {
        let fm = FileManager.default
        let candidates: [URL] = [
            homeDirectory.appendingPathComponent("Library/Application Support/\(appName)"),
            homeDirectory.appendingPathComponent("Library/Application Support/\(bundleID)"),
            homeDirectory.appendingPathComponent("Library/Caches/\(bundleID)"),
            homeDirectory.appendingPathComponent("Library/Caches/\(appName)"),
            homeDirectory.appendingPathComponent("Library/Containers/\(bundleID)"),
            homeDirectory.appendingPathComponent("Library/Preferences/\(bundleID).plist"),
            homeDirectory.appendingPathComponent("Library/Saved Application State/\(bundleID).savedState"),
            homeDirectory.appendingPathComponent("Library/Logs/\(appName)")
        ]

        var seen = Set<String>()
        var existing: [URL] = []
        for url in candidates where fm.fileExists(atPath: url.path) {
            let norm = url.standardizedFileURL.path
            if seen.insert(norm).inserted {
                existing.append(url)
            }
        }
        return existing
    }

    private static func detectOrphanedLeftovers(
        homeDirectory: URL,
        installedBundleIDs: Set<String>,
        installedNames: Set<String>
    ) -> [OrphanedLeftover] {
        let inspectionTargets: [(relPath: String, kindLabel: String)] = [
            ("Library/Saved Application State", "Estado guardado de ventana"),
            ("Library/Caches", "Caché huérfano")
        ]

        var leftovers: [OrphanedLeftover] = []

        for target in inspectionTargets {
            let dirURL = homeDirectory.appendingPathComponent(target.relPath, isDirectory: true)
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for itemURL in items {
                if Task.isCancelled { break }
                let rawName = itemURL.lastPathComponent
                let cleanID = rawName.replacingOccurrences(of: ".savedState", with: "")
                let lowerID = cleanID.lowercased()

                // Solo evaluar identificadores claros tipo reverse-DNS de terceros (com.vendor.app)
                let segments = lowerID.split(separator: ".")
                guard segments.count >= 3,
                      ["com", "org", "io", "net", "app", "us", "co"].contains(String(segments[0])),
                      !lowerID.hasPrefix("com.apple.") else {
                    continue
                }

                // Verificar que no coincida con ninguna app instalada (ni como prefijo helper/updater)
                let matchesInstalled = installedBundleIDs.contains(where: { installed in
                    lowerID == installed || lowerID.hasPrefix(installed + ".") || installed.hasPrefix(lowerID + ".")
                })
                if matchesInstalled { continue }

                let friendly = FriendlyAppNameResolver.friendlyName(forFolderName: cleanID).name
                if installedNames.contains(friendly.lowercased()) { continue }

                let footprint = APFSFileScanner.measureFootprint(at: itemURL)
                guard footprint.allocatedBytes >= 64 * 1024 else { continue }

                leftovers.append(
                    OrphanedLeftover(
                        suspectedAppName: friendly,
                        identifierHint: cleanID,
                        locationKind: target.kindLabel,
                        url: itemURL,
                        allocatedBytes: footprint.allocatedBytes,
                        isSelected: false
                    )
                )
            }
        }

        return leftovers.sorted { $0.allocatedBytes > $1.allocatedBytes }
    }
}
