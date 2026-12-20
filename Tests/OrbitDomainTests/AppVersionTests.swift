import OrbitDomain
import Testing

@Suite("OrbitDomain — Comparación de versiones")
struct AppVersionTests {
    @Test("Ordena como semver, con o sin prefijo v", arguments: [
        ("0.1.0-alpha.1", "0.1.0"), ("0.1.0", "0.2.0-beta.1"), ("0.9.0", "0.10.0"), ("v0.1.0", "0.1.1"),
        ("0.1.9", "v1.0.0"), ("1.0.0-alpha", "1.0.0-alpha.1"), ("1.0.0-alpha.1", "1.0.0-alpha.beta"),
        ("1.0.0-beta.2", "1.0.0-beta.11"), ("1.0.0-beta.11", "1.0.0-rc.1")
    ])
    func orders(older: String, newer: String) throws {
        let old = try #require(AppVersion(older))
        let new = try #require(AppVersion(newer))
        #expect(old < new && !(new < old) && old != new)
    }

    @Test("El prefijo y los metadatos de compilación no cambian la versión")
    func ignoresPrefixAndBuild() throws {
        let version = try #require(AppVersion("v0.2.0-beta.1+build-7"))
        #expect(version == AppVersion("0.2.0-beta.1"))
        #expect(version.description == "0.2.0-beta.1")
    }

    @Test("Rechaza lo que no es una versión", arguments: [
        "", "v", "nightly", "1.2", "1.2.3.4", "1..3", "1.2.x", "-1.2.3", "1.2.3-", "1.2.3-beta..1",
        "1.2.3-ñ", "01.2.3", "1.2.3-01", "vv1.2.3", " 1.2.3", "99999999999999999999.0.0"
    ])
    func rejectsInvalid(tag: String) {
        #expect(AppVersion(tag) == nil)
    }
}
