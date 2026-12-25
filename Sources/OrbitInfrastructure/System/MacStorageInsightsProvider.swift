import Foundation
import OrbitDomain

/// Reúne los archivos personales grandes, los datos de apps y el espacio del sistema. Solo lee.
public struct MacStorageInsightsProvider: StorageInsightsProvider, Sendable {
    private static let maximumPersonalFiles = 12

    private let homeDirectory: URL
    private let includesSystem: Bool
    private let minimumFileBytes: Int64
    private let minimumAppDataBytes: Int64

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        includesSystem: Bool = true,
        minimumFileBytes: Int64 = 200_000_000,
        minimumAppDataBytes: Int64 = 1_000_000_000
    ) {
        self.homeDirectory = homeDirectory
        self.includesSystem = includesSystem
        self.minimumFileBytes = minimumFileBytes
        self.minimumAppDataBytes = minimumAppDataBytes
    }

    public func findInsights() async -> [StorageInsight] {
        async let files = Self.inBackground { largePersonalFiles() }
        async let apps = largeAppData()
        async let system = Self.inBackground { includesSystem ? SystemStorageReader.insights() : [] }
        return await files + apps + system
    }

    /// `Task.detached` no hereda la cancelación: sin esto, Detener esperaría a recorrer toda la carpeta personal.
    static func inBackground<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        let task = Task.detached(priority: .userInitiated) { work() }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func largePersonalFiles() -> [StorageInsight] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentModificationDateKey]
        var found: [StorageInsight] = []
        _ = HomeFolderWalker.walk(home: homeDirectory, keys: Array(keys)) { url in
            if url.lastPathComponent == ".git" || ProjectArtifact(rawValue: url.lastPathComponent) != nil { return .skip }
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let bytes = values.totalFileAllocatedSize, Int64(bytes) >= minimumFileBytes else { return .descend }

            // Preguntar a iCloud es lento: solo se hace para los archivos grandes, nunca en todo el recorrido.
            let isInICloud = (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true
            let folder = FileManager.default.displayName(atPath: url.deletingLastPathComponent().path)
            let date = values.contentModificationDate?.formatted(date: .abbreviated, time: .omitted) ?? String(localized: "fecha desconocida")
            found.append(
                StorageInsight(
                    id: url.path, kind: .personalFile, title: url.lastPathComponent,
                    advice: String(localized: "En \(HomeFolderName.localized(folder)) · \(date)") + (isInICloud ? String(localized: " · También se quitaría de iCloud") : ""),
                    allocatedBytes: Int64(bytes), url: url
                )
            )
            return .descend
        }
        return Array(found.sorted { $0.allocatedBytes > $1.allocatedBytes }.prefix(Self.maximumPersonalFiles))
    }

    private func largeAppData() async -> [StorageInsight] {
        let fm = FileManager.default
        func children(_ path: String, hidden: Bool = false) -> [URL] {
            let folder = path.isEmpty ? homeDirectory : homeDirectory.appendingPathComponent(path, isDirectory: true)
            let all = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            return all.filter { $0.lastPathComponent.hasPrefix(".") == hidden }
        }
        // La Papelera y .cache se tratan aparte: una tiene su regla y la otra se desglosa.
        let hiddenFolders = children("", hidden: true).filter { ![".Trash", ".cache"].contains($0.lastPathComponent) }
        let pnpm = homeDirectory.appendingPathComponent("Library/pnpm", isDirectory: true)
        let candidates = children("Library/Application Support") + children("Library/Containers")
            + children(".cache") + hiddenFolders + [pnpm]

        let found = await withTaskGroup(of: StorageInsight?.self) { group in
            for url in candidates {
                group.addTask(priority: .userInitiated) { appDataInsight(for: url, isPnpmStore: url == pnpm) }
            }
            return await group.reduce(into: [StorageInsight]()) { found, insight in
                if let insight { found.append(insight) }
            }
        }
        return found.sorted { $0.allocatedBytes > $1.allocatedBytes }
    }

    private func appDataInsight(for url: URL, isPnpmStore: Bool) -> StorageInsight? {
        let bytes = APFSFileScanner.measureFootprint(at: url).allocatedBytes
        guard bytes >= minimumAppDataBytes else { return nil }

        let name = url.lastPathComponent
        let isTool = name.hasPrefix(".") || url.deletingLastPathComponent().lastPathComponent == ".cache"
        let title: String
        let advice: String
        if isPnpmStore {
            title = String(localized: "Almacén de pnpm")
            advice = String(localized: "Lo comparten tus proyectos, no borres la carpeta. «pnpm store prune» quita lo que ninguno usa.")
        } else if isTool {
            title = name
            advice = String(localized: "Datos de una herramienta de terminal. Se reducen desde la propia herramienta.")
        } else {
            title = FriendlyAppNameResolver.friendlyName(forFolderName: name).name
            advice = String(localized: "Puede incluir contenido tuyo. Se reduce desde la app.")
        }
        return StorageInsight(id: url.path, kind: .appData, title: title, advice: advice, allocatedBytes: bytes, url: url)
    }
}
