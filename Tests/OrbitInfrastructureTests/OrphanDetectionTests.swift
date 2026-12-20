import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private struct OneRunningApp: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { ["com.abierta.app": "Abierta"] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

@Suite("OrbitInfrastructure — Residuos huérfanos")
struct OrphanDetectionTests {
    @Test("Solo son huérfanos los datos de apps que no están en ninguna parte")
    func ignoresAppsInstalledElsewhere() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        let apps = home.appendingPathComponent("Apps", isDirectory: true)
        let contents = apps.appendingPathComponent("Suite/Editor.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let info = ["CFBundleIdentifier": "com.suite.editor", "CFBundleName": "Editor", "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))

        for id in ["com.suite.editor", "com.abierta.app", "com.externa.app", "com.borrada.app"] {
            let folder = home.appendingPathComponent("Library/Application Support/\(id)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 100_000).write(to: folder.appendingPathComponent("data.bin"))
        }

        let report = await MacAppInventoryScanner(
            homeDirectory: home, runningAppsProvider: OneRunningApp(),
            applicationRoots: [apps], isRegisteredApp: { $0 == "com.externa.app" }
        ).scanInventory()

        #expect(report.apps.map(\.bundleIdentifier) == ["com.suite.editor"])
        #expect(report.orphanedLeftovers.map(\.identifierHint) == ["com.borrada.app"])
    }
}
