/// Lista de versiones publicadas, incluidas las preliminares.
public protocol ReleaseCatalog: Sendable {
    func fetchReleases() async throws -> [AppRelease]
}
