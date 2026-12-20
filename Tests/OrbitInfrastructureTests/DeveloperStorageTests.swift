import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Almacenamiento de desarrollo")
struct DeveloperStorageTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private var context: ScanContext { ScanContext(homeDirectory: home, mode: .deepClean) }
    private var pathGuard: SystemPathGuard { SystemPathGuard(homeDirectory: home) }

    private func write(_ path: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 100_000).write(to: url)
    }

    private func isAllowed(_ path: String) -> Bool {
        pathGuard.validateDeletion(of: home.appendingPathComponent(path)).isAllowed
    }

    @Test("Lista cada modelo de IA por separado, sin marcarlo")
    func listsModelsIndividually() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try write(".cache/huggingface/hub/models--autor--voz/blobs/a")
        try write(".cache/huggingface/hub/datasets--autor--textos/blobs/b")
        try write(".cache/huggingface/hub/otra-cosa/c")
        try write(".cache/huggingface/token")

        let items = try await DownloadedModelsRule().scan(context: context)
        #expect(Set(items.map(\.title)) == ["Modelo de IA: voz", "Datos de IA: textos"])
        #expect(items.allSatisfy { !$0.isSelected && pathGuard.validateDeletion(of: $0.url).isAllowed })
        for path in [".cache", ".cache/huggingface", ".cache/huggingface/hub", ".cache/huggingface/token"] {
            #expect(!isAllowed(path))
        }
    }

    @Test("Solo ofrece los datos de simuladores que Xcode no puede abrir")
    func offersOnlyUnavailableSimulators() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let old = UUID(), active = UUID()
        let devices = "Library/Developer/CoreSimulator/Devices"
        for id in [old, active] { try write("\(devices)/\(id.uuidString)/data/app.bin") }

        let rule = UnavailableSimulatorsRule {
            [UnavailableSimulator(id: old, name: "iPhone", systemVersion: "iOS 26.1")]
        }
        let item = try #require(await rule.scan(context: context).first)
        #expect(await rule.scan(context: context).count == 1)
        #expect(item.url.path.hasSuffix("\(old.uuidString)/data"))
        #expect(!item.isSelected)
        #expect(pathGuard.validateDeletion(of: item.url).isAllowed)
        // Space Map no debe ofrecerlo, porque no sabe si el simulador está en uso.
        #expect(pathGuard.classify(url: item.url) == .protected)
        #expect(!isAllowed(devices))
        #expect(!isAllowed("\(devices)/\(old.uuidString)"))
        #expect(!isAllowed("\(devices)/\(old.uuidString)/device.plist"))
    }

    @Test("Interpreta la lista de Xcode y descarta simuladores activos o datos raros")
    func parsesSimulatorListing() {
        let id = UUID()
        let json = """
        {"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-2":[
        {"udid":"\(id.uuidString)","name":"iPhone","state":"Shutdown","isAvailable":false},
        {"udid":"\(UUID().uuidString)","name":"Abierto","state":"Booted","isAvailable":false},
        {"udid":"\(UUID().uuidString)","name":"Disponible","state":"Shutdown","isAvailable":true},
        {"udid":"../../x","name":"Raro","state":"Shutdown","isAvailable":false}]}}
        """
        #expect(SimulatorInventory.parse(Data(json.utf8))
            == [UnavailableSimulator(id: id, name: "iPhone", systemVersion: "iOS 27.2")])
        #expect(SimulatorInventory.parse(Data("no es json".utf8)).isEmpty)
    }

    @Test("Ofrece uv y Puppeteer sin marcar, y omite uv si los proyectos apuntan a su caché")
    func offersPackageCaches() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try write(".cache/uv/archive-v0/a")
        try write(".cache/puppeteer/chrome/b")
        let items = await DeveloperCachesRule().scan(context: context)
        #expect(Set(items.map(\.url.lastPathComponent)) == ["uv", "puppeteer"])
        #expect(items.allSatisfy { !$0.isSelected && pathGuard.validateDeletion(of: $0.url).isAllowed })

        try write(".config/uv/uv.toml")
        try Data("link-mode = \"symlink\"".utf8).write(to: home.appendingPathComponent(".config/uv/uv.toml"))
        #expect(await DeveloperCachesRule().scan(context: context).map(\.url.lastPathComponent) == ["puppeteer"])
    }

    @Test("El almacén de pnpm y el entorno de Codex siguen protegidos: romperían proyectos y apps")
    func keepsSharedStoresProtected() {
        #expect(!isAllowed("Library/pnpm/store"))
        #expect(!isAllowed("Library/pnpm/store/v11/links"))
        #expect(!isAllowed(".cache/codex-runtimes"))
    }
}
