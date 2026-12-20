import Foundation

/// Carpeta que las herramientas de programación vuelven a crear a partir del propio proyecto.
/// Solo cuenta si junto a ella está el archivo que permite regenerarla.
enum ProjectArtifact: String, CaseIterable {
    case nodeModules = "node_modules"
    case nextBuild = ".next"
    case swiftBuild = ".build"
    case rustTarget = "target"

    private var requiredSiblings: [String] {
        switch self {
        // Sin el archivo de bloqueo se podrían instalar versiones distintas.
        case .nodeModules: return ["package-lock.json", "pnpm-lock.yaml", "yarn.lock", "bun.lock", "bun.lockb"]
        case .nextBuild: return ["package.json"]
        case .swiftBuild: return ["Package.swift"]
        case .rustTarget: return ["Cargo.toml"]
        }
    }

    /// Reconoce la carpeta mirando el disco. Nunca acepta enlaces, ni nada oculto en la raíz del usuario o en ~/Library.
    static func recognize(_ url: URL, homeDirectory: URL) -> ProjectArtifact? {
        guard let artifact = ProjectArtifact(rawValue: url.lastPathComponent),
              let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true, values.isSymbolicLink != true else { return nil }

        let project = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let homePath = homeDirectory.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard project.path.hasPrefix(homePath) else { return nil }

        let components = project.path.dropFirst(homePath.count).split(separator: "/").map(String.init)
        guard let first = components.first, !first.hasPrefix("."), first.lowercased() != "library",
              !components.contains(where: { ProjectArtifact(rawValue: $0) == .nodeModules }) else { return nil }

        let hasSource = artifact.requiredSiblings.contains {
            FileManager.default.fileExists(atPath: project.appendingPathComponent($0).path)
        }
        return hasSource ? artifact : nil
    }
}
