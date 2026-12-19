import Foundation
import OrbitDomain

/// Escáner jerárquico rápido para el módulo visual Space Map.
public struct APFSSpaceMapScanner: SpaceMapScanner, Sendable {
    private let safetyValidator: any PathSafetyValidator

    private static let folderHints: [String: String] = [
        "Library": "Datos ocultos de aplicaciones, cachés y soporte ('Datos del Sistema')",
        "Downloads": "Archivos e instaladores descargados de internet o AirDrop",
        "Applications": "Aplicaciones instaladas en tu carpeta personal",
        "Documents": "Tus documentos personales (protegidos por CleanOrbit)",
        "Desktop": "Archivos en tu Escritorio (protegidos por CleanOrbit)",
        "Pictures": "Fototecas e imágenes personales (protegidas)",
        "Movies": "Videos y proyectos multimedia personales (protegidos)",
        "Music": "Biblioteca musical y audio personal (protegida)",
        "Developer": "Herramientas, simuladores y proyectos de desarrollo",
        "Caches": "Archivos temporales regenerables de tus aplicaciones",
        "Application Support": "Datos internos, complementos y bases locales de tus apps"
    ]

    public init(safetyValidator: any PathSafetyValidator) {
        self.safetyValidator = safetyValidator
    }

    public func scanDirectory(
        at rootURL: URL,
        maxChildrenPerLevel: Int = 14,
        maxDepth: Int = 2
    ) async -> SpaceNode? {
        let validator = safetyValidator
        return await Task.detached(priority: .userInitiated) {
            Self.buildNode(
                at: rootURL,
                currentDepth: 0,
                maxDepth: maxDepth,
                maxChildren: maxChildrenPerLevel,
                validator: validator
            )
        }.value
    }

    private static func buildNode(
        at url: URL,
        currentDepth: Int,
        maxDepth: Int,
        maxChildren: Int,
        validator: any PathSafetyValidator
    ) -> SpaceNode? {
        if Task.isCancelled { return nil }
        let fm = FileManager.default
        var isDirObj: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDirObj) else { return nil }
        let isDirectory = isDirObj.boolValue

        let name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        let hint = folderHints[name]
        let safety = validator.classify(url: url)

        if !isDirectory || currentDepth >= maxDepth {
            let footprint = APFSFileScanner.measureFootprint(at: url)
            guard footprint.allocatedBytes > 0 else { return nil }
            return SpaceNode(
                name: name,
                humanHint: hint,
                url: url,
                allocatedBytes: footprint.allocatedBytes,
                isDirectory: isDirectory,
                safetyLevel: safety
            )
        }

        guard let entries = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return nil
        }

        var childNodes: [SpaceNode] = []
        for entry in entries {
            if Task.isCancelled { break }
            let values = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }

            if let child = buildNode(
                at: entry,
                currentDepth: currentDepth + 1,
                maxDepth: maxDepth,
                maxChildren: maxChildren,
                validator: validator
            ) {
                childNodes.append(child)
            }
        }

        childNodes.sort { $0.allocatedBytes > $1.allocatedBytes }
        let totalBytes = childNodes.reduce(0) { $0 + $1.allocatedBytes }
        let topChildren = Array(childNodes.prefix(maxChildren))

        return SpaceNode(
            name: name,
            humanHint: hint,
            url: url,
            allocatedBytes: totalBytes,
            isDirectory: true,
            safetyLevel: safety,
            children: topChildren
        )
    }
}
