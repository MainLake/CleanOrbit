import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Último uso de un proyecto")
struct ProjectLastUseTests {
    @Test("Cuenta el código y la última compilación, no solo la carpeta generada")
    func usesTheMostRecentActivity() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let old = Date(timeIntervalSinceNow: -90 * 86_400)

        func makeProject(_ name: String) throws -> URL {
            let project = home.appendingPathComponent("dev/\(name)")
            let build = project.appendingPathComponent(".next")
            let source = project.appendingPathComponent("src")
            for folder in [build, source] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
            let files = [build.appendingPathComponent("a.bin"), source.appendingPathComponent("page.ts"), project.appendingPathComponent("package.json")]
            for file in files { try Data(repeating: 1, count: 4096).write(to: file) }
            for url in files + [build, source, project] {
                try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
            }
            return project
        }
        _ = try makeProject("parado")
        let edited = try makeProject("editado")
        try Data("x".utf8).write(to: edited.appendingPathComponent("src/page.ts"))
        let built = try makeProject("compilado")
        try Data("x".utf8).write(to: built.appendingPathComponent(".next/b.bin"))

        let items = try await ProjectArtifactsRule(minimumArtifactBytes: 1).scan(
            context: ScanContext(homeDirectory: home, mode: .deepClean, minimumReportableBytes: 1)
        )
        #expect(items.count == 3)
        #expect(RecoveryStep.projects.suggestedItems(from: items).map { $0.url.deletingLastPathComponent().lastPathComponent } == ["parado"])
    }
}
