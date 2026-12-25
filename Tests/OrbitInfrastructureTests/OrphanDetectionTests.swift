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

        let folders = [
            "com.suite.editor", "com.abierta.app", "com.externa.app", "com.externa.app.ShipIt",
            "com.externa.otra", "com.borrada.app"
        ]
        for id in folders {
            let folder = home.appendingPathComponent("Library/Application Support/\(id)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 100_000).write(to: folder.appendingPathComponent("data.bin"))
        }

        let report = await MacAppInventoryScanner(
            homeDirectory: home, runningAppsProvider: OneRunningApp(),
            applicationRoots: [apps], isRegisteredApp: { $0 == "com.externa.app" }
        ).scanInventory()

        #expect(report.apps.map(\.bundleIdentifier) == ["com.suite.editor"])
        // El auxiliar .ShipIt es de la app instalada fuera; «com.externa.otra» solo comparte fabricante.
        #expect(Set(report.orphanedLeftovers.map(\.identifierHint)) == ["com.borrada.app", "com.externa.otra"])
    }
}
