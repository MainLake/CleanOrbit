import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Cachés de navegadores")
struct BrowserCoverageTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let safariData = "Library/Containers/com.apple.Safari/Data/Library"

    private func write(_ path: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 700_000).write(to: url)
    }

    @Test("Encuentra la caché web del contenedor de Safari y nada más de él")
    func findsSafariContainerCache() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try write("\(safariData)/Caches/com.apple.Safari/WebKitCache/blob")
        try write("\(safariData)/Caches/com.apple.Safari/TabSnapshots/tab")
        try write("\(safariData)/WebKit/WebsiteData/db")

        let items = try await BrowserCachesRule().scan(context: ScanContext(homeDirectory: home, mode: .smartClean))
        let item = try #require(items.first)
        #expect(items.count == 1)
        #expect(item.url.lastPathComponent == "WebKitCache")
        #expect(item.associatedBundleIdentifier == "com.apple.Safari")

        let pathGuard = SystemPathGuard(homeDirectory: home)
        #expect(pathGuard.validateDeletion(of: item.url).isAllowed)
        for blocked in ["", "/Cookies", "/WebKit", "/Caches", "/Caches/com.apple.Safari", "/Caches/com.apple.Safari/TabSnapshots"] {
            #expect(!pathGuard.validateDeletion(of: home.appendingPathComponent(safariData + blocked)).isAllowed)
        }
    }

    @Test("Reconoce perfiles Chromium con nombre propio sin tocar sus datos")
    func findsNamedChromiumProfiles() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let root = "Library/Application Support/Citro Labs/ego lite"
        try write("\(root)/Trabajo/Preferences")
        try write("\(root)/Trabajo/Cookies")
        try write("\(root)/Trabajo/GPUCache/data")
        try write("\(root)/NoEsPerfil/GPUCache/data")

        let items = try await BrowserCachesRule().scan(context: ScanContext(homeDirectory: home, mode: .smartClean))
        #expect(items.map(\.url.path).map { String($0.suffix(16)) } == ["Trabajo/GPUCache"])
        let pathGuard = SystemPathGuard(homeDirectory: home)
        #expect(items.allSatisfy { pathGuard.validateDeletion(of: $0.url).isAllowed })
    }
}
