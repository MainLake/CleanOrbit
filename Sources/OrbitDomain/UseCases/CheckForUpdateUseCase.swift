/// Busca una versión más nueva que la instalada. Solo informa: no descarga ni instala nada.
public struct CheckForUpdateUseCase: Sendable {
    private let catalog: any ReleaseCatalog
    private let store: any UpdateNoticeStore
    private let installedVersion: AppVersion?

    /// - Parameter installedVersion: `nil` si no se conoce, por ejemplo al ejecutar con `swift run`.
    public init(catalog: any ReleaseCatalog, store: any UpdateNoticeStore, installedVersion: String?) {
        self.catalog = catalog
        self.store = store
        self.installedVersion = installedVersion.flatMap { AppVersion($0) }
    }

    /// `nil` si no hay nada que avisar. Un fallo de red no se comunica: la app funciona igual sin esta consulta.
    public func execute() async -> AvailableUpdate? {
        guard let installedVersion, await store.isUpdateNoticeEnabled,
              let releases = try? await catalog.fetchReleases() else { return nil }

        return releases
            .filter { !$0.isDraft }
            .compactMap { release -> AvailableUpdate? in
                guard let version = AppVersion(release.tag) else { return nil }
                // Las de prueba solo se ofrecen a quien ya usa una de prueba.
                let isForTesting = release.isPreRelease || version.isPreRelease
                if isForTesting && !installedVersion.isPreRelease { return nil }
                return AvailableUpdate(version: version, pageURL: release.pageURL)
            }
            .filter { $0.version > installedVersion }
            .max { $0.version < $1.version }
    }
}
