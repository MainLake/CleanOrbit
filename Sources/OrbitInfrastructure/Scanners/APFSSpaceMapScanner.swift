import Foundation
import OrbitDomain

/// Escáner jerárquico multinúcleo en paralelo para el módulo visual Space Map.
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
        "Application Support": "Datos internos, complementos y bases locales de tus apps",
        "Containers": "Espacios aislados de aplicaciones descargadas de App Store"
    ]

    public init(safetyValidator: any PathSafetyValidator) {
        self.safetyValidator = safetyValidator
    }

    public func scanDirectory(
        at rootURL: URL,
        maxChildrenPerLevel: Int = 16,
        maxDepth: Int = 1
    ) async -> SpaceNode? {
        let fm = FileManager.default
        var isDirObj: ObjCBool = false
        guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDirObj) else { return nil }

        let name = rootURL.lastPathComponent.isEmpty ? rootURL.path : rootURL.lastPathComponent
        let rootSafety = safetyValidator.classify(url: rootURL)

        guard isDirObj.boolValue else {
            let footprint = APFSFileScanner.measureFootprint(at: rootURL)
            return SpaceNode(
                name: name,
                humanHint: Self.folderHints[name],
                url: rootURL,
                allocatedBytes: footprint.allocatedBytes,
                isDirectory: false,
                safetyLevel: rootSafety
            )
        }

        guard let entries = try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        let validator = safetyValidator

        // Escaneo paralelo en todos los núcleos de Apple Silicon con cancelación cooperativa
        let children = await withTaskGroup(of: SpaceNode?.self, returning: [SpaceNode].self) { group in
            for entry in entries {
                group.addTask {
                    if Task.isCancelled { return nil }
                    let values = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
                    if values?.isSymbolicLink == true { return nil }

                    let isChildDir = values?.isDirectory == true
                    let childName = entry.lastPathComponent
                    let footprint = APFSFileScanner.measureFootprint(at: entry)
                    guard footprint.allocatedBytes > 0 else { return nil }

                    return SpaceNode(
                        name: childName,
                        humanHint: Self.folderHints[childName],
                        url: entry,
                        allocatedBytes: footprint.allocatedBytes,
                        isDirectory: isChildDir,
                        safetyLevel: validator.classify(url: entry)
                    )
                }
            }

            var collected: [SpaceNode] = []
            for await node in group {
                if let node { collected.append(node) }
            }
            return collected.sorted { $0.allocatedBytes > $1.allocatedBytes }
        }

        let totalBytes = children.reduce(0) { $0 + $1.allocatedBytes }
        let visibleChildren = Array(children.prefix(maxChildrenPerLevel))
        _ = maxDepth

        return SpaceNode(
            name: name,
            humanHint: Self.folderHints[name],
            url: rootURL,
            allocatedBytes: totalBytes,
            isDirectory: true,
            safetyLevel: rootSafety,
            children: visibleChildren
        )
    }
}
