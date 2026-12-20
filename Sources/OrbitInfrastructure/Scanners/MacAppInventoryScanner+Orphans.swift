import Foundation
import OrbitDomain

/// Detección de restos de apps que ya no están en el Mac.
extension MacAppInventoryScanner {
    /// Herramientas de línea de comandos: guardan datos, pero nunca aparecen como una app instalada.
    private static let toolPrefixes = ["org.swift."]


    static func detectOrphanedLeftovers(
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
                if matchesInstalled || Self.ownerCandidates(of: cleanID).contains(where: isRegisteredApp) { continue }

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

    /// El identificador y sus versiones sin los segmentos del final: «com.acme.app.ShipIt» pertenece a «com.acme.app».
    /// No baja de tres segmentos, para no atribuirlo a otra app del mismo fabricante.
    private static func ownerCandidates(of identifier: String) -> [String] {
        let segments = identifier.split(separator: ".")
        guard segments.count >= 3 else { return [identifier] }
        return (3...segments.count).reversed().map { segments.prefix($0).joined(separator: ".") }
    }
}
