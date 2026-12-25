import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Versiones en GitHub")
struct UpdateNoticeInfrastructureTests {
    private static let sample = """
    [
      {"id": 2, "tag_name": "v0.2.0", "name": "Borrador", "draft": true, "prerelease": false, "assets": [],
       "html_url": "https://github.com/MainLake/CleanOrbit/releases/tag/untagged-1"},
      {"id": 1, "tag_name": "v0.1.0-alpha.1", "name": null, "draft": false, "prerelease": true, "assets": [],
       "html_url": "https://github.com/MainLake/CleanOrbit/releases/tag/v0.1.0-alpha.1"},
      {"id": 3, "tag_name": "v9.0.0", "draft": false, "prerelease": false,
       "html_url": "https://example.com/MainLake/CleanOrbit/releases/tag/v9.0.0"}
    ]
    """

    private func catalog(
        _ body: String, status: Int = 200, inspect: @escaping @Sendable (URLRequest) -> Void = { _ in }
    ) -> GitHubReleaseCatalog {
        GitHubReleaseCatalog { request in
            inspect(request)
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return (Data(body.utf8), response)
        }
    }

    @Test("Lee etiqueta, borrador y página, y descarta las páginas ajenas al proyecto")
    func decodesSample() async throws {
        let releases = try await catalog(Self.sample).fetchReleases()
        #expect(releases.map(\.tag) == ["v0.2.0", "v0.1.0-alpha.1"])
        #expect(releases.map(\.isDraft) == [true, false])
        #expect(releases.map(\.isPreRelease) == [false, true])
        #expect(releases.last?.pageURL.absoluteString == "https://github.com/MainLake/CleanOrbit/releases/tag/v0.1.0-alpha.1")
    }

    @Test("La petición no lleva datos del usuario, de la app ni del Mac")
    func requestIsAnonymous() async throws {
        _ = try await catalog("[]") { request in
            #expect(request.url?.absoluteString == "https://api.github.com/repos/MainLake/CleanOrbit/releases")
            #expect(request.httpMethod == "GET" && request.httpBody == nil)
            #expect(request.allHTTPHeaderFields == [
                "Accept": "application/vnd.github+json", "User-Agent": "CleanOrbit", "Accept-Language": "en"
            ])
        }.fetchReleases()
    }

    @Test("Una respuesta de error o ilegible es un fallo")
    func rejectsBadResponses() async {
        await #expect(throws: URLError.self) { try await catalog("[]", status: 403).fetchReleases() }
        await #expect(throws: DecodingError.self) { try await catalog("{}").fetchReleases() }
    }

    @Test("La sesión no guarda cookies ni caché y espera poco")
    func sessionKeepsNothing() {
        let configuration = GitHubReleaseCatalog.makeConfiguration()
        #expect(configuration.urlCache == nil && configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies && configuration.timeoutIntervalForResource <= 10)
    }

    @MainActor
    @Test("El aviso está activado hasta que el usuario lo apaga")
    func storesPreference() throws {
        let domain = "org.cleanorbit.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }

        #expect(UserDefaultsUpdateNoticeStore(defaults: defaults).isUpdateNoticeEnabled)
        UserDefaultsUpdateNoticeStore(defaults: defaults).isUpdateNoticeEnabled = false
        #expect(!UserDefaultsUpdateNoticeStore(defaults: defaults).isUpdateNoticeEnabled)
    }
}
