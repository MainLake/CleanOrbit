import Foundation
import OrbitDomain

/// Regla (Deep Clean): dependencias y compilaciones de proyectos de código, que se regeneran desde el proyecto.
public struct ProjectArtifactsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.project_artifacts"
    public let displayName = String(localized: "Dependencias y compilaciones de proyectos")
    public let category: CleanupCategory = .projectArtifacts
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private let minimumArtifactBytes: Int64

    public init(minimumArtifactBytes: Int64 = 50_000_000) {
        self.minimumArtifactBytes = minimumArtifactBytes
    }

    public func scan(context: ScanContext) async throws -> [CleanupItem] {
        var found: [(url: URL, artifact: ProjectArtifact)] = []
        let isComplete = HomeFolderWalker.walk(home: context.homeDirectory, keys: [.isDirectoryKey]) { url in
            let name = url.lastPathComponent
            if name == ".git" { return .skip }
            guard ProjectArtifact(rawValue: name) != nil else { return .descend }
            if let artifact = ProjectArtifact.recognize(url, homeDirectory: context.homeDirectory) {
                found.append((url, artifact))
                return .skip
            }
            return name == ProjectArtifact.nodeModules.rawValue ? .skip : .descend
        }

        let items = await withTaskGroup(of: CleanupItem?.self) { group in
            for (url, artifact) in found {
                group.addTask { makeItem(url: url, artifact: artifact) }
            }
            return await group.reduce(into: [CleanupItem]()) { items, item in
                if let item { items.append(item) }
            }
        }
        if !isComplete { throw ScanAccessError(partialItems: items) }
        return items
    }

    private func makeItem(url: URL, artifact: ProjectArtifact) -> CleanupItem? {
        let footprint = APFSFileScanner.measureFootprint(at: url)
        guard footprint.allocatedBytes >= minimumArtifactBytes else { return nil }

        let text = Self.text(for: artifact)
        let project = url.deletingLastPathComponent()
        let parent = project.deletingLastPathComponent().lastPathComponent
        return CleanupItem(
            ruleID: id,
            title: "\(text.title): \(parent)/\(project.lastPathComponent)",
            humanExplanation: text.explanation,
            consequenceNote: text.consequence,
            url: url,
            allocatedBytes: footprint.allocatedBytes,
            fileCount: footprint.fileCount,
            category: category,
            safetyLevel: .reviewRequired,
            lastUsedAt: ProjectActivity.lastUsed(artifact: url)
        )
    }

    private static func text(for artifact: ProjectArtifact) -> (title: String, explanation: String, consequence: String) {
        switch artifact {
        case .nodeModules:
            return (
                String(localized: "Dependencias"), String(localized: "Paquetes que descargó el proyecto (node_modules)."),
                String(localized: "Cierra antes el servidor del proyecto. Para volver a usarlo, instálalas otra vez con npm, pnpm, yarn o bun.")
            )
        case .nextBuild:
            return (
                String(localized: "Compilación de Next.js"), String(localized: "Archivos que genera Next.js (.next)."),
                String(localized: "Cierra antes el servidor del proyecto. Se vuelve a crear al ejecutarlo.")
            )
        case .swiftBuild:
            return (
                String(localized: "Compilación de Swift"), String(localized: "Archivos generados al compilar (.build)."),
                String(localized: "La próxima compilación tardará más.")
            )
        case .rustTarget:
            return (
                String(localized: "Compilación de Rust"), String(localized: "Archivos generados al compilar (target)."),
                String(localized: "La próxima compilación tardará más.")
            )
        }
    }
}
