import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

@Suite("OrbitInfrastructure — Reconocimiento de cachés")
struct CacheRecognitionTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)

    private func write(_ path: String) throws {
        let url = home.appendingPathComponent("Library/Caches/\(path)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 100_000).write(to: url)
    }

    @Test("Marca cachés web estándar y actualizaciones descargadas, pero no carpetas con algo más")
    func recognizesCachesByContent() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try write("com.web.app/Cache.db")
        try write("com.web.app/fsCachedData/1")
        try write("com.update.app/Cache.db")
        try write("com.update.app/update.zip")
        try write("com.update.app/pending/App.zip")
        try write("com.update.app/pending/update-info.json")
        try write("com.mixta.app/Cache.db")
        try write("com.mixta.app/LocalHistory/changes.bin")
        try write("com.pendiente.app/Cache.db")
        try write("com.pendiente.app/pending/borrador.txt")
        try write("ms-playwright/chromium/bin")

        let context = ScanContext(homeDirectory: home, mode: .smartClean, minimumReportableBytes: 1024)
        let items = try await UserAppCachesRule().scan(context: context)
        #expect(items.count == 5)
        #expect(Set(items.filter(\.isSelected).map(\.url.lastPathComponent)) == ["com.web.app", "com.update.app"])
        let playwright = try #require(items.first { $0.url.lastPathComponent == "ms-playwright" })
        #expect(playwright.consequenceNote.contains("playwright install"))
    }

    @Test("La caché de SwiftPM no es un residuo huérfano")
    func swiftPackageManagerIsNotOrphaned() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try write("org.swift.swiftpm/repo.bin")
        try write("com.borrada.app/data.bin")
        let report = await MacAppInventoryScanner(
            homeDirectory: home, runningAppsProvider: NoRunningApps(), applicationRoots: [], isRegisteredApp: { _ in false }
        ).scanInventory()
        #expect(report.orphanedLeftovers.map(\.identifierHint) == ["com.borrada.app"])
    }
}
