import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

private struct NoApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

@Suite("OrbitInfrastructure — Fallos encontrados antes de la 1.0")
struct StableReleaseRegressionTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    @discardableResult
    private func write(_ path: String, bytes: Int = 100_000) throws -> URL {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: bytes).write(to: url)
        return url
    }

    private func makeApp(_ path: String, id: String, name: String) throws {
        let info = ["CFBundleIdentifier": id, "CFBundleName": name, "CFBundlePackageType": "APPL"]
        let url = try write("\(path)/Contents/Info.plist")
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: url)
    }

    @Test("Los datos que comparten dos copias de una app no se ofrecen al desinstalar una de ellas")
    func sharedDataStays() async throws {
        defer { try? fm.removeItem(at: home) }
        try makeApp("Apps/Foo.app", id: "com.acme.foo", name: "Foo")
        try makeApp("Apps/Viejas/Foo 1.app", id: "com.acme.foo", name: "Foo")
        try makeApp("Apps/Bar.app", id: "com.acme.bar", name: "Bar")
        try write("Library/Application Support/Foo/partida")
        try write("Library/Application Support/Bar/partida")

        let report = await MacAppInventoryScanner(
            homeDirectory: home, runningAppsProvider: NoApps(),
            applicationRoots: [home.appendingPathComponent("Apps")], isRegisteredApp: { _ in false }
        ).scanInventory()
        let copies = report.apps.filter { $0.displayName == "Foo" }
        #expect(copies.count == 2)
        #expect(copies.allSatisfy { $0.supportURLs.isEmpty && $0.supportBytes == 0 })
        #expect(report.apps.first { $0.displayName == "Bar" }?.supportURLs.count == 1)
    }

    @Test("Algo descomprimido hoy con archivos antiguos no pasa por olvidado")
    func recentDownloadIsNotOld() async throws {
        defer { try? fm.removeItem(at: home) }
        let file = try write("Downloads/fotos.zip")
        let old = Date().addingTimeInterval(-90 * 86_400)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
        let context = ScanContext(homeDirectory: home, mode: .deepClean, minimumReportableBytes: 1)

        let today = LargeOldDownloadsRule(minimumLargeFileBytes: 1000, minimumAgeDays: 30)
        #expect(try await today.scan(context: context).isEmpty)
        let longAgo = LargeOldDownloadsRule(minimumLargeFileBytes: 1000, minimumAgeDays: 30, addedDate: { _ in old })
        #expect(try await longAgo.scan(context: context).count == 1)
    }

    @Test("Una app que va dentro de otra no se puede quitar")
    func helperInsideAppIsBlocked() {
        let guardian = SystemPathGuard(homeDirectory: home)
        #expect(guardian.validateDeletion(of: URL(fileURLWithPath: "/Applications/XPrueba.app")).isAllowed)
        let helper = URL(fileURLWithPath: "/Applications/XPrueba.app/Contents/Frameworks/X Helper.app")
        #expect(!guardian.manualRemoval(of: helper).isAllowed)
    }

    @Test("El mapa solo llama segura a una caché que se sabe que se regenera")
    func mapLabelsCaches() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Library/Caches/com.acme.web/Cache.db")
        try write("Library/Caches/com.acme.rara/historial")
        let caches = home.appendingPathComponent("Library/Caches", isDirectory: true)
        let root = await APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: home)).scanDirectory(at: caches)
        let levels = Dictionary(uniqueKeysWithValues: (root?.children ?? []).map { ($0.name, $0.safetyLevel) })
        #expect(levels == ["com.acme.web": .safeAuto, "com.acme.rara": .reviewRequired])
    }

    @Test("Cancelar la búsqueda de archivos grandes la detiene")
    func backgroundWorkIsCancelled() async {
        let task = Task {
            await MacStorageInsightsProvider.inBackground { () -> Bool in
                let limit = Date().addingTimeInterval(5)
                while !Task.isCancelled && Date() < limit { usleep(1000) }
                return Task.isCancelled
            }
        }
        task.cancel()
        #expect(await task.value)
    }

    @Test("Deshacer encuentra lo que macOS dejó en la Papelera de iCloud Drive, y nada fuera de una Papelera")
    func restoresFromCloudTrash() async throws {
        defer { try? fm.removeItem(at: home) }
        let cloud = "Library/Mobile Documents/com~apple~CloudDocs"
        let restorer = WorkspaceTrashRestorer(homeDirectory: home)
        func item(_ path: String, to name: String) throws -> CleanupHistoryItem {
            let url = try write(path)
            return CleanupHistoryItem(
                title: name, originalURL: home.appendingPathComponent("Documents/\(name)"), trashedURL: url,
                fileNumber: WorkspaceTrashRestorer.fileNumber(atPath: url.path), allocatedBytes: 1
            )
        }
        let trashed = try item("\(cloud)/.Trash/a.txt", to: "a.txt")
        let outside = try item("\(cloud)/Notas/b.txt", to: "b.txt")
        let result = await restorer.restore([trashed, outside])
        #expect(result.restored.map(\.title) == ["a.txt"])
        #expect(fm.fileExists(atPath: home.appendingPathComponent("Documents/a.txt").path))
        #expect(result.failures.count == 1)
    }
}
