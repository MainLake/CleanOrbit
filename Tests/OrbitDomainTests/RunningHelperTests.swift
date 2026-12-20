import Foundation
import OrbitDomain
import Testing

private struct AllowEverything: PathSafetyValidator {
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.safeAuto) }
    func classify(url: URL) -> SafetyLevel { .safeAuto }
}

private struct RunningApps: RunningAppsProvider {
    let activeApps: [String: String]
    func runningApplicationsByBundleID() -> [String: String] { activeApps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct FixedRule: ScannerRule {
    let id = "test.rule"
    let displayName = "Regla de prueba"
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean]
    let itemsToReturn: [CleanupItem]

    func scan(context: ScanContext) async -> [CleanupItem] { itemsToReturn }
}

@Suite("OrbitDomain — Apps abiertas por sus procesos auxiliares")
struct RunningHelperTests {
    private func scan(bundleID: String, running: [String: String]) async throws -> CleanupItem {
        let item = CleanupItem(
            ruleID: "test.rule", title: "Temporales", humanExplanation: "Caché", consequenceNote: "Seguro",
            url: URL(fileURLWithPath: "/tmp/orbit-test/Library/Caches/\(bundleID)"),
            allocatedBytes: 10_000_000, fileCount: 3,
            category: .appCaches, safetyLevel: .safeAuto, associatedBundleIdentifier: bundleID
        )
        let useCase = RunScanUseCase(
            rules: [FixedRule(itemsToReturn: [item])], safetyValidator: AllowEverything(),
            runningAppsProvider: RunningApps(activeApps: running), homeDirectory: URL(fileURLWithPath: "/tmp/orbit-test")
        )
        var report: ScanReport?
        for await event in useCase.executeStream(mode: .smartClean) {
            if case .finished(let finished) = event { report = finished }
        }
        return try #require(report?.items.first)
    }

    @Test("Si solo sigue abierto un auxiliar de la app, sus datos no se marcan")
    func helperStillRunning() async throws {
        let item = try await scan(bundleID: "com.acme.notes", running: ["com.acme.notes.Helper": "Notas Helper"])
        #expect(item.runningAppName == "Notas Helper")
        #expect(item.associatedBundleIdentifier == "com.acme.notes.Helper")
        #expect(!item.isSelected)
    }

    @Test("Los datos de un auxiliar siguen atribuyéndose a su app abierta")
    func parentStillRunning() async throws {
        let item = try await scan(bundleID: "com.acme.notes.ShipIt", running: ["com.acme.notes": "Notas"])
        #expect(item.runningAppName == "Notas")
    }

    @Test("Otra app del mismo fabricante no cuenta como abierta", arguments: [
        ("com.acme", "com.acme.editor"), ("com.acme.notes", "com.acme.notesplus"), ("com.acme.notes", "com.acme.editor")
    ])
    func sameVendorOnly(bundleID: String, running: String) async throws {
        let item = try await scan(bundleID: bundleID, running: [running: "Otra app"])
        #expect(item.runningAppName == nil)
        #expect(item.isSelected)
    }
}
