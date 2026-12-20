import Foundation
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Space Map con elementos ocultos")
struct SpaceMapHiddenItemsTests {
    @Test("Las carpetas ocultas aparecen y cuentan en el total")
    func includesHiddenFolders() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        let hidden = home.appendingPathComponent(".cache", isDirectory: true)
        try FileManager.default.createDirectory(at: hidden, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try Data(repeating: 1, count: 300_000).write(to: hidden.appendingPathComponent("data.bin"))

        let scanner = APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: home))
        let root = try #require(await scanner.scanDirectory(at: home))
        #expect(root.children.map(\.name) == [".cache"])
        #expect(root.allocatedBytes >= 300_000)
    }
}
