import Foundation
import OrbitDomain

/// Escáner jerárquico multinúcleo en paralelo para el mapa del disco.
public struct APFSSpaceMapScanner: SpaceMapScanner, Sendable {
    private let safetyValidator: any PathSafetyValidator

    private static let folderHints: [String: String] = [
        "Library": String(localized: "Datos de tus apps. macOS los cuenta como «Datos del sistema»"),
        "Downloads": String(localized: "Lo que descargas de internet o recibes por AirDrop"),
        "Applications": String(localized: "Aplicaciones instaladas en tu carpeta personal"),
        "Developer": String(localized: "Herramientas, simuladores y proyectos de desarrollo"),
        "Caches": String(localized: "Archivos temporales de tus apps"),
        "Application Support": String(localized: "Datos internos de tus apps"),
        "Containers": String(localized: "Datos de apps, sobre todo de la App Store"),
        ".Trash": String(localized: "Puedes vaciarla desde Limpieza rápida"),
        ".cache": String(localized: "Cachés de herramientas de terminal"),
        ".npm": String(localized: "Paquetes de Node.js"),
        ".docker": String(localized: "Configuración de Docker"),
        ".ollama": String(localized: "Modelos de IA descargados con Ollama")
    ]

    public init(safetyValidator: any PathSafetyValidator) {
        self.safetyValidator = safetyValidator
    }

    public func scanDirectory(
        at rootURL: URL,
        maxChildrenPerLevel: Int = 40,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async -> SpaceNode? {
        let fm = FileManager.default
        var isDirObj: ObjCBool = false
        guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDirObj) else { return nil }

        let name = rootURL.lastPathComponent.isEmpty ? rootURL.path : rootURL.lastPathComponent
        let rootSafety = safetyLevel(of: rootURL)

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
            options: []
        ) else {
            return nil
        }

        var root = MeasuredNode(name: name, isDirectory: true)
        for entry in await Self.measure(entries: entries, childLimit: maxChildrenPerLevel, onProgress: onProgress) {
            root.add(entry)
        }
        root.keepLargestChildren(maxChildrenPerLevel)
        return makeNode(root, url: rootURL)
    }

    /// Una caché solo es «Seguro» si se sabe que la app la vuelve a crear, igual que en Limpieza rápida.
    private func safetyLevel(of url: URL) -> SafetyLevel {
        let level = safetyValidator.classify(url: url)
        guard level == .safeAuto, url.path.contains("/Library/Caches/") else { return level }
        return RegenerableCacheDetector.isRegenerable(url) ? .safeAuto : .reviewRequired
    }

    private func makeNode(_ measured: MeasuredNode, url: URL) -> SpaceNode {
        SpaceNode(
            name: measured.name,
            humanHint: Self.folderHints[measured.name],
            url: url,
            allocatedBytes: measured.bytes,
            isDirectory: measured.isDirectory,
            safetyLevel: safetyLevel(of: url),
            children: measured.children.map { child in
                makeNode(child, url: url.appendingPathComponent(child.name, isDirectory: child.isDirectory))
            },
            unreadableChildNames: measured.unreadableChildNames.sorted(),
            unreadableFolderCount: measured.unreadableFolders
        )
    }

    /// Reparte el trabajo por subcarpetas para que una sola carpeta enorme (~/Library) no ocupe un único núcleo.
    private static func measure(
        entries: [URL],
        childLimit: Int,
        onProgress: @Sendable (Double) -> Void
    ) async -> [MeasuredNode] {
        var measured: [MeasuredNode] = []
        var workUnits: [(entryIndex: Int, isWholeEntry: Bool, url: URL)] = []

        for entry in entries {
            let values = try? entry.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isVolumeKey])
            // Un volumen montado dentro de la carpeta (Xcode monta así los dispositivos y simuladores activos) no ocupa espacio en este disco.
            if values?.isSymbolicLink == true || values?.isVolume == true { continue }
            let index = measured.count
            var node = MeasuredNode(name: entry.lastPathComponent, isDirectory: values?.isDirectory == true)
            if !node.isDirectory {
                workUnits.append((index, true, entry))
            } else if let subentries = try? FileManager.default.contentsOfDirectory(
                at: entry, includingPropertiesForKeys: [.isVolumeKey], options: []
            ) {
                workUnits.append(contentsOf: subentries.filter { !Self.isMountedVolume($0) }.map { (index, false, $0) })
            } else {
                node.isUnreadable = true
                node.unreadableFolders = 1
            }
            measured.append(node)
        }

        await withTaskGroup(of: (Int, Bool, MeasuredNode).self) { group in
            for unit in workUnits {
                group.addTask {
                    (unit.entryIndex, unit.isWholeEntry, DirectoryTreeScanner.measure(at: unit.url, childLimit: childLimit))
                }
            }

            var completed = 0
            var lastPercent = 0
            for await (index, isWholeEntry, node) in group {
                if isWholeEntry { measured[index] = node } else { measured[index].add(node) }
                completed += 1
                let percent = completed * 100 / workUnits.count
                if percent > lastPercent {
                    lastPercent = percent
                    onProgress(Double(percent) / 100)
                }
            }
        }
        for index in measured.indices { measured[index].keepLargestChildren(childLimit) }
        return measured
    }

    private static func isMountedVolume(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true
    }
}
