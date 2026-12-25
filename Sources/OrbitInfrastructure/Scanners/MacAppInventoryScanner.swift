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

            installedRecords = Self.withoutSharedData(installedRecords)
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

    /// Si dos copias de una app usan la misma carpeta, desinstalar una no debe llevarse los datos de la otra.
    private static func withoutSharedData(_ apps: [InstalledAppRecord]) -> [InstalledAppRecord] {
        func key(_ url: URL) -> String { url.standardizedFileURL.path.lowercased() }
        let uses = Dictionary(apps.flatMap(\.supportURLs).map { (key($0), 1) }, uniquingKeysWith: +)
        return apps.map { app in
            let own = app.supportSizes.filter { uses[key($0.key)] == 1 }
            guard own.count < app.supportURLs.count else { return app }
            return InstalledAppRecord(
                displayName: app.displayName, bundleIdentifier: app.bundleIdentifier, version: app.version,
                bundleURL: app.bundleURL, appBundleBytes: app.appBundleBytes,
                supportURLs: app.supportURLs.filter { own[$0] != nil },
                supportBytes: own.values.reduce(0, +), supportSizes: own,
                isSystemOrProtected: app.isSystemOrProtected, isCurrentlyRunning: app.isCurrentlyRunning
            )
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
}
