import Foundation
import OrbitDomain
import Testing

private actor FakeCatalog: ReleaseCatalog {
    private let result: Result<[AppRelease], URLError>
    private(set) var requests = 0

    init(_ result: Result<[AppRelease], URLError>) { self.result = result }

    func fetchReleases() throws -> [AppRelease] {
        requests += 1
        return try result.get()
    }
}

@MainActor
private final class MemoryStore: UpdateNoticeStore {
    var isUpdateNoticeEnabled: Bool
    init(_ isEnabled: Bool) { isUpdateNoticeEnabled = isEnabled }
}

@MainActor
@Suite("OrbitDomain — Buscar una versión nueva")
struct CheckForUpdateTests {
    private func release(_ tag: String, isDraft: Bool = false, isPreRelease: Bool = false) -> AppRelease {
        AppRelease(tag: tag, pageURL: URL(fileURLWithPath: "/\(tag)"), isDraft: isDraft, isPreRelease: isPreRelease)
    }

    private func check(_ catalog: FakeCatalog, installed: String? = "0.1.0", isEnabled: Bool = true) async -> AvailableUpdate? {
        await CheckForUpdateUseCase(catalog: catalog, store: MemoryStore(isEnabled), installedVersion: installed).execute()
    }

    @Test("Elige la más nueva aunque no sea la primera")
    func findsNewest() async {
        let catalog = FakeCatalog(.success([release("v0.1.1"), release("v0.2.0"), release("nightly"), release("v0.1.0")]))
        let update = await check(catalog)
        #expect(update?.version == AppVersion("0.2.0"))
        #expect(update?.pageURL == release("v0.2.0").pageURL)
        #expect(await catalog.requests == 1)
    }

    @Test("No avisa si ya se tiene la más nueva")
    func nothingNewer() async {
        #expect(await check(FakeCatalog(.success([release("v0.1.0"), release("v0.1.0-alpha.1")]))) == nil)
        #expect(await check(FakeCatalog(.success([]))) == nil)
    }

    @Test("Una versión de prueba solo se ofrece a quien ya usa una de prueba")
    func preReleases() async {
        let catalog = FakeCatalog(.success([
            release("v1.1.0-beta.2"), release("v1.2.0", isPreRelease: true), release("v1.0.1")
        ]))
        #expect(await check(catalog, installed: "1.0.0")?.version == AppVersion("1.0.1"))
        #expect(await check(catalog, installed: "1.1.0-beta.1")?.version == AppVersion("1.2.0"))
        #expect(await check(FakeCatalog(.success([release("v1.1.0-beta.1")])), installed: "1.0.0") == nil)
    }

    @Test("Ignora los borradores")
    func ignoresDrafts() async {
        let catalog = FakeCatalog(.success([release("v0.3.0", isDraft: true), release("v0.2.0")]))
        #expect(await check(catalog)?.version == AppVersion("0.2.0"))
    }

    @Test("Un error de red no avisa de nada")
    func networkError() async {
        let catalog = FakeCatalog(.failure(URLError(.notConnectedToInternet)))
        #expect(await check(catalog) == nil)
        #expect(await catalog.requests == 1)
    }

    @Test("Con la opción desactivada no consulta")
    func disabledDoesNotRequest() async {
        let catalog = FakeCatalog(.success([release("v9.0.0")]))
        #expect(await check(catalog, isEnabled: false) == nil)
        #expect(await catalog.requests == 0)
    }

    @Test("Sin conocer la versión instalada no consulta", arguments: [nil, "", "desarrollo"])
    func unknownInstalledVersion(installed: String?) async {
        let catalog = FakeCatalog(.success([release("v9.0.0")]))
        #expect(await check(catalog, installed: installed) == nil)
        #expect(await catalog.requests == 0)
    }
}
