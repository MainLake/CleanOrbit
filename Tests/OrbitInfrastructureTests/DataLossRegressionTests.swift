import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private struct RunningAppsStub: RunningAppsProvider {
    var openApps: [String: String] = [:]
    func runningApplicationsByBundleID() -> [String: String] { openApps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

@Suite("OrbitInfrastructure — Regresiones de pérdida de datos")
struct DataLossRegressionTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)

    private func writeCache(_ relativePath: String) throws {
        let folder = home.appendingPathComponent(relativePath, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(repeating: 0x41, count: 1_000_000).write(to: folder.appendingPathComponent("data.bin"))
    }

    private func smartScan(openApps: [String: String] = [:]) async throws -> [CleanupItem] {
        let useCase = RunScanUseCase(
            rules: DefaultRulesCatalog.makeAllRules(),
            safetyValidator: SystemPathGuard(homeDirectory: home),
            runningAppsProvider: RunningAppsStub(openApps: openApps),
            homeDirectory: home
        )
        var items: [CleanupItem]?
        for await event in useCase.executeStream(mode: .smartClean) {
            if case .finished(let report) = event { items = report.items }
        }
        return try #require(items)
    }

    @Test("El guardián bloquea datos personales y las carpetas que los contienen", arguments: [
        "Library/Mobile Documents", "Library/Mobile Documents/com~apple~CloudDocs/Tesis.docx",
        "Library/CloudStorage/Dropbox", "Library/Group Containers",
        "Library/Group Containers/group.com.apple.notes", "Library/Containers/com.apple.Notes",
        "Library/Safari", "Library/Photos", "Library/Application Support",
        "Library/Application Support/Firefox", "Library/Application Support/Google/Chrome/Default/Login Data",
        "Library/Developer/Xcode/Archives", "Library/CarpetaDesconocida",
        "documents/Contrato.pdf", ".zshrc", ".ssh/id_ed25519"
    ])
    func guardBlocksPersonalData(path: String) {
        let validator = SystemPathGuard(homeDirectory: home)
        #expect(!validator.validateDeletion(of: home.appendingPathComponent(path)).isAllowed)
    }

    @Test("El guardián sigue permitiendo lo que limpian las reglas", arguments: [
        "Library/Caches/com.ejemplo.app", "Library/Logs/Ejemplo", "Downloads/Instalador.dmg",
        "Library/Application Support/Slack/Cache", ".npm/_cacache", ".Trash/Viejo.mov",
        "Library/Application Support/Google/Chrome/Profile 2/Service Worker/CacheStorage",
        "Library/Developer/Xcode/DerivedData", "Library/iTunes/iPhone Software Updates"
    ])
    func guardAllowsCleanableContent(path: String) {
        let validator = SystemPathGuard(homeDirectory: home)
        #expect(validator.validateDeletion(of: home.appendingPathComponent(path)).isAllowed)
    }

    @Test("Detecta apps abiertas aunque su carpeta no use el bundle ID")
    func detectsRunningAppsByFolderName() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try writeCache("Library/Application Support/Slack/Cache")
        try writeCache("Library/Application Support/Code/CachedData")
        try writeCache("Library/Application Support/AppRara/GPUCache")

        let items = try await smartScan(openApps: [
            "com.tinyspeck.slackmacgap": "Slack", "com.microsoft.VSCode": "Code", "org.rara.app": "AppRara"
        ])
        #expect(items.count == 3)
        #expect(items.allSatisfy { $0.isAppCurrentlyRunning && !$0.isSelected })
        // El botón "Cerrar y marcar" necesita saber qué app cerrar.
        #expect(items.allSatisfy { $0.associatedBundleIdentifier != nil })
    }

    @Test("Los cachés que no reconocemos se ofrecen desmarcados")
    func unknownCachesRequireReview() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try writeCache("Library/Caches/JetBrains/IntelliJIdea2026.1/LocalHistory")
        try writeCache("Library/Application Support/Spotify/PersistentCache")
        try writeCache("Library/Caches/com.tinyspeck.slackmacgap")

        let selected = try await smartScan().filter(\.isSelected)
        #expect(selected.map(\.url.lastPathComponent) == ["com.tinyspeck.slackmacgap"])
    }
}
