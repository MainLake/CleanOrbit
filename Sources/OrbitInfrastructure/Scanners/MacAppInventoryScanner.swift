import Foundation
import OrbitDomain

/// Escáner del Desinstalador Completo y detector de residuos huérfanos en Application Support, Containers, Caches y Saved State.
public struct MacAppInventoryScanner: AppInventoryScanner, Sendable {
    private let homeDirectory: URL
    private let runningAppsProvider: any RunningAppsProvider
    private let applicationRoots: [URL]
    private let isRegisteredApp: @Sendable (String) -> Bool

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        runningAppsProvider: any RunningAppsProvider,
        applicationRoots: [URL]? = nil,
        isRegisteredApp: (@Sendable (String) -> Bool)? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.runningAppsProvider = runningAppsProvider
        self.applicationRoots = applicationRoots ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            homeDirectory.appendingPathComponent("Applications", isDirectory: true)
        ]
        self.isRegisteredApp = isRegisteredApp ?? { InstalledAppLocator.isRegisteredWithSystem(bundleID: $0) }
    }

    public func scanInventory() async -> AppInventoryReport {
        let home = homeDirectory
        let runningMap = runningAppsProvider.runningApplicationsByBundleID()

        let appRoots = applicationRoots
        let isRegisteredApp = isRegisteredApp

        return await Task.detached(priority: .userInitiated) {
            var installedRecords: [InstalledAppRecord] = []
            // Una app abierta está instalada, aunque viva fuera de las carpetas habituales.
            var installedBundleIDs = Set(runningMap.keys.map { $0.lowercased() })
            var installedNormalizedNames = Set<String>()

            for root in appRoots {
                for appURL in InstalledAppLocator.appURLs(in: root) {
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
                    let supportSizes = Dictionary(uniqueKeysWithValues: relatedURLs.map { ($0, APFSFileScanner.measureFootprint(at: $0).allocatedBytes) })

                    installedRecords.append(
                        InstalledAppRecord(
                            displayName: displayName,
                            bundleIdentifier: bundleID,
                            version: version,
                            bundleURL: appURL,
                            appBundleBytes: appFootprint.allocatedBytes,
                            supportURLs: relatedURLs,
                            supportBytes: supportSizes.values.reduce(0, +), supportSizes: supportSizes,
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
                installedNames: installedNormalizedNames,
                isRegisteredApp: isRegisteredApp
            )
            return AppInventoryReport(apps: installedRecords, orphanedLeftovers: orphans)
        }.value
    }

    /// Herramientas de línea de comandos: guardan datos, pero nunca aparecen como una app instalada.
    private static let toolPrefixes = ["org.swift."]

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
        installedNames: Set<String>,
        isRegisteredApp: (String) -> Bool
    ) -> [OrphanedLeftover] {
        let targets: [(relPath: String, kindLabel: String)] = [
            ("Library/Application Support", String(localized: "Datos")),
            ("Library/Containers", String(localized: "Datos y ajustes")),
            ("Library/Caches", String(localized: "Temporales")),
            ("Library/Saved Application State", String(localized: "Estado guardado de ventana"))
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
                      !lowerID.hasPrefix("com.apple."),
                      !Self.toolPrefixes.contains(where: lowerID.hasPrefix) else { continue }

                let matchesInstalled = installedBundleIDs.contains {
                    lowerID == $0 || lowerID.hasPrefix($0 + ".") || $0.hasPrefix(lowerID + ".")
                }
                if matchesInstalled || isRegisteredApp(cleanID) { continue }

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
