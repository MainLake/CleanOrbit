import Foundation
import OrbitDomain

/// Lee la lista pública de versiones en GitHub. Es la única conexión a internet de la app.
public struct GitHubReleaseCatalog: ReleaseCatalog {
    public typealias Loader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private struct Payload: Decodable {
        let tag_name: String
        let html_url: URL
        let draft: Bool
        let prerelease: Bool
    }

    private static let timeout: TimeInterval = 10
    private let load: Loader

    public init() {
        self.init { request in
            let session = URLSession(configuration: Self.makeConfiguration())
            defer { session.finishTasksAndInvalidate() }
            return try await session.data(for: request)
        }
    }

    /// Permite probarlo sin red.
    public init(load: @escaping Loader) {
        self.load = load
    }

    public func fetchReleases() async throws -> [AppRelease] {
        // `/releases/latest` no incluye las de prueba, que sí se ofrecen a quien usa una.
        guard let url = URL(string: "https://api.github.com/repos/MainLake/CleanOrbit/releases") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Sin estos dos valores fijos, macOS enviaría su versión, la de la app y el idioma del usuario.
        request.setValue("CleanOrbit", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")

        let (data, response) = try await load(request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        return try JSONDecoder().decode([Payload].self, from: data)
            .filter { Self.isProjectPage($0.html_url) }
            .map {
                AppRelease(tag: $0.tag_name, pageURL: $0.html_url, isDraft: $0.draft, isPreRelease: $0.prerelease)
            }
    }

    /// Nada se guarda en el disco ni se reutiliza entre consultas.
    static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return configuration
    }

    /// El botón del aviso abre esta dirección, así que solo se aceptan páginas del proyecto.
    private static func isProjectPage(_ url: URL) -> Bool {
        url.scheme == "https" && url.host() == "github.com" && url.path().hasPrefix("/MainLake/CleanOrbit/")
    }
}
