import Foundation

/// Relaciona un hallazgo con una app abierta por bundle ID o, si no se conoce, por el nombre de su carpeta.
public enum RunningAppMatcher {
    private static let appDataRoots: Set<String> = ["application support", "caches", "logs"]

    /// Para una carpeta elegida a mano: compara el nombre de cada app con lo que hay tras Caches, Logs o Application Support.
    /// «Caches/Google» y «Caches/Google/Chrome/Default» son de Google Chrome.
    public static func appName(usingDataAt url: URL, runningApps: [String: String]) -> String? {
        let components = url.standardizedFileURL.pathComponents.map { $0.lowercased() }
        guard let library = components.firstIndex(of: "library"), components.indices.contains(library + 2),
              appDataRoots.contains(components[library + 1]) else { return nil }
        let inside = components[(library + 2)...]
        let folder = components[library + 2]
        let spelled = inside.joined(separator: " ")
        func isSameOrInside(_ a: String, _ b: String, separator: String) -> Bool {
            a == b || a.hasPrefix(b + separator) || b.hasPrefix(a + separator)
        }
        let owner = runningApps.sorted { $0.key < $1.key }.first { bundleID, name in
            let isIdentifier = folder.split(separator: ".").count >= 3
            return (isIdentifier && isSameOrInside(folder, bundleID.lowercased(), separator: "."))
                || (name != CleanupItem.systemProcessName && isSameOrInside(spelled, name.lowercased(), separator: " "))
        }
        return owner?.value
    }

    static func match(
        item: CleanupItem,
        runningApps: [String: String]
    ) -> (bundleID: String, name: String)? {
        if let bundleID = item.associatedBundleIdentifier {
            if let name = runningApps[bundleID] { return (bundleID, name) }
            // Procesos auxiliares: "com.empresa.app.ShipIt" pertenece a "com.empresa.app".
            let parent = runningApps.keys
                .filter { bundleID.lowercased().hasPrefix($0.lowercased() + ".") }
                .max { $0.count < $1.count }
            if let parent, let name = runningApps[parent] { return (parent, name) }
            // Al revés: la app está cerrada, pero sigue abierto su auxiliar "com.empresa.app.Helper".
            // Con solo "com.empresa" no basta: podría ser otra app del mismo fabricante.
            if bundleID.split(separator: ".").count >= 3 {
                let child = runningApps.keys
                    .filter { $0.lowercased().hasPrefix(bundleID.lowercased() + ".") }
                    .min { ($0.count, $0) < ($1.count, $1) }
                if let child, let name = runningApps[child] { return (child, name) }
            }
        }

        let components = item.url.standardizedFileURL.pathComponents.map { $0.lowercased() }
        guard let rootIndex = components.firstIndex(where: appDataRoots.contains),
              components.indices.contains(rootIndex + 1) else { return nil }
        let folder = components[rootIndex + 1]
        guard let found = runningApps.first(where: { $0.value.lowercased() == folder }) else { return nil }
        return (found.key, found.value)
    }
}
