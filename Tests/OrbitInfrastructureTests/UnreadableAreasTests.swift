import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

@Suite("OrbitInfrastructure — Carpetas ilegibles")
struct UnreadableAreasTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)

    private func makeFolder(_ path: String, permissions: Int = 0o700) throws {
        try FileManager.default.createDirectory(
            at: home.appendingPathComponent(path), withIntermediateDirectories: true
        )
        try setPermissions(permissions, path)
    }

    private func setPermissions(_ permissions: Int, _ path: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: home.appendingPathComponent(path).path
        )
    }

    private func smartScan() async throws -> ScanReport {
        let useCase = RunScanUseCase(
            rules: DefaultRulesCatalog.makeAllRules(), safetyValidator: SystemPathGuard(homeDirectory: home),
            runningAppsProvider: NoRunningApps(), homeDirectory: home
        )
        var report: ScanReport?
        for await event in useCase.executeStream(mode: .smartClean) {
            if case .finished(let final) = event { report = final }
        }
        return try #require(report)
    }

    @Test("Una carpeta sin permiso se informa; una inexistente no es un error")
    func reportsUnreadableFolder() async throws {
        try makeFolder(".Trash", permissions: 0)
        defer {
            try? setPermissions(0o700, ".Trash")
            try? FileManager.default.removeItem(at: home)
        }
        #expect(try await smartScan().unreadableAreas == [TrashCanRule().displayName])
    }

    @Test("Un navegador ilegible no oculta los cachés de los demás")
    func keepsPartialBrowserResults() async throws {
        let safari = "Library/Caches/com.apple.Safari"
        let chrome = "Library/Caches/Google/Chrome"
        try makeFolder(chrome)
        try Data(repeating: 1, count: 200_000).write(to: home.appendingPathComponent("\(chrome)/data.bin"))
        try makeFolder(safari, permissions: 0)
        defer {
            try? setPermissions(0o700, safari)
            try? FileManager.default.removeItem(at: home)
        }

        let report = try await smartScan()
        #expect(report.unreadableAreas == [BrowserCachesRule().displayName])
        #expect(report.items.map(\.url.lastPathComponent) == ["Chrome"])
    }

    @Test("Space Map indica qué carpetas faltan en el total")
    func spaceMapReportsMissingFolders() async throws {
        try makeFolder("Secreta", permissions: 0)
        defer {
            try? setPermissions(0o700, "Secreta")
            try? FileManager.default.removeItem(at: home)
        }
        let scanner = APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: home))
        let root = try #require(await scanner.scanDirectory(at: home))
        #expect(root.unreadableChildNames == ["Secreta"])
    }
}
