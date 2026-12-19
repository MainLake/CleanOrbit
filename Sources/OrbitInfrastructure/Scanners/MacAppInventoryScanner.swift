import Foundation
import OrbitDomain

/// Escáner del Desinstalador Completo y detector de residuos huérfanos en Application Support, Containers, Caches y Saved State.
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
                    let relatedURLs = Self.findRelatedSupportURLs(bundleID: bundleID, appName: displayName, homeDirectory: home)
                    let supportBytes = relatedURLs.reduce(Int64(0)) { $0 + APFSFileScanner.measureFootprint(at: $1).allocatedBytes }

                    installedRecords.append(
                        InstalledAppRecord(
                            displayName: displayName,
                            bundleIdentifier: bundleID,
                            version: version,
                            bundleURL: appURL,
                            appBundleBytes: appFootprint.allocatedBytes,
                            supportURLs: relatedURLs,
                            supportBytes: supportBytes,
                            isSystemOrProtected: bundleID.hasPrefix("com.apple.") || appURL.path.hasPrefix("/System/"),
                            isCurrentlyRunning: runningMap[bundleID] != nil
                        )
                    )
                }
            }

            Self.collectSystemBundleIDs(into: &installedBundleIDs)
            installedRecords.sort { $0.totalFootprintBytes > $1.totalFootprintBytes }

            let orphans = Self.detectOrphanedLeftovers(
                homeDirectory: home,
                installedBundleIDs: installedBundleIDs,
                installedNames: installedNormalizedNames
            )
            return AppInventoryReport(apps: installedRecords, orphanedLeftovers: orphans)
        }.value
    }

    private static func collectSystemBundleIDs(into set: inout Set<String>) {
        let systemDirs = ["/System/Applications", "/System/Applications/Utilities"]
        for path in systemDirs {
            guard let urls = try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: path),
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for url in urls where url.pathExtension == "app" {
                if let id = Bundle(url: url)?.bundleIdentifier {
                    set.insert(id.lowercased())
                }
            }
        }
    }

    private static func findRelatedSupportURLs(bundleID: String, appName: String, homeDirectory: URL) -> [URL] {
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
        return candidates.filter {
            FileManager.default.fileExists(atPath: $0.path) && seen.insert($0.standardizedFileURL.path).inserted
        }
    }

    private static func detectOrphanedLeftovers(
        homeDirectory: URL,
        installedBundleIDs: Set<String>,
        installedNames: Set<String>
    ) -> [OrphanedLeftover] {
        let targets: [(relPath: String, kindLabel: String)] = [
            ("Library/Application Support", "Datos de soporte huérfanos"),
            ("Library/Containers", "Contenedor huérfano"),
            ("Library/Caches", "Caché huérfano"),
            ("Library/Saved Application State", "Estado guardado de ventana")
        ]
        let validTLDs: Set<String> = ["com", "org", "io", "net", "app", "us", "co", "dev", "me"]

        var leftovers: [OrphanedLeftover] = []
        for target in targets {
            let dirURL = homeDirectory.appendingPathComponent(target.relPath, isDirectory: true)
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: dirURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ) else { continue }

            for itemURL in items {
                if Task.isCancelled { break }
                let cleanID = itemURL.lastPathComponent.replacingOccurrences(of: ".savedState", with: "")
                let lowerID = cleanID.lowercased()
                let segments = lowerID.split(separator: ".")

                // Solo considerar identificadores reverse-DNS de terceros (evita falsos positivos en carpetas genéricas)
                guard segments.count >= 3,
                      validTLDs.contains(String(segments[0])),
                      !lowerID.hasPrefix("com.apple.") else { continue }

                let matchesInstalled = installedBundleIDs.contains {
                    lowerID == $0 || lowerID.hasPrefix($0 + ".") || $0.hasPrefix(lowerID + ".")
                }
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
                        allocatedBytes: footprint.allocatedBytes
                    )
                )
            }
        }
        return leftovers.sorted { $0.allocatedBytes > $1.allocatedBytes }
    }
}
