import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Proyectos y espacio sin limpiar")
struct ProjectArtifactsTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    private func write(_ path: String, bytes: Int = 100_000) throws {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: bytes).write(to: url)
    }

    private func isAllowed(_ path: String) -> Bool {
        SystemPathGuard(homeDirectory: home).validateDeletion(of: home.appendingPathComponent(path)).isAllowed
    }

    @Test("Ofrece solo lo que cada proyecto puede regenerar, sin marcarlo")
    func findsRegenerableFolders() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Documents/web/package.json")
        try write("Documents/web/package-lock.json")
        try write("Documents/web/node_modules/a/index.js")
        try write("Documents/web/node_modules/a/package-lock.json")
        try write("Documents/web/node_modules/a/node_modules/b/index.js")
        try write("Documents/web/.next/cache.bin")
        // En un worktree, .git es un archivo: saltarlo no debe saltarse el resto de la carpeta.
        try write("Documents/web/.oculta/worktrees/x/.git")
        for index in 0..<20 { try write("Documents/web/.oculta/worktrees/x/app\(index)/package.json") }
        for index in 0..<20 { try write("Documents/web/.oculta/worktrees/x/app\(index)/.next/cache.bin") }
        try write("Documents/web/.oculta/worktrees/x/package.json")
        try write("Documents/web/.oculta/worktrees/x/.next/cache.bin")
        try write("dev/app/Package.swift")
        try write("dev/app/.build/debug.o")
        // Sin archivo que permita recrearlas:
        try write("Documents/suelto/node_modules/a/index.js")
        try write("Documents/fotos/target/boda.jpg")

        let context = ScanContext(homeDirectory: home, mode: .deepClean)
        let items = try await ProjectArtifactsRule(minimumArtifactBytes: 1).scan(context: context)
        let base = home.resolvingSymlinksInPath().path + "/"
        #expect(items.count == 24)
        let paths = items.map { $0.url.resolvingSymlinksInPath().path.replacingOccurrences(of: base, with: "") }
        #expect(Set(paths.filter { !$0.contains("/x/app") }) == [
            "Documents/web/node_modules", "Documents/web/.next", "Documents/web/.oculta/worktrees/x/.next", "dev/app/.build"
        ])
        #expect(items.allSatisfy { !$0.isSelected })
        #expect(items.allSatisfy { SystemPathGuard(homeDirectory: home).validateDeletion(of: $0.url).isAllowed })
    }

    @Test("El resto de Documentos sigue protegido, también dentro de un proyecto")
    func keepsDocumentsProtected() throws {
        defer { try? fm.removeItem(at: home) }
        try write("Documents/web/package.json")
        try write("Documents/web/package-lock.json")
        try write("Documents/web/node_modules/a/index.js")
        try write("Documents/web/src/index.js")
        try write("Documents/fotos/target/boda.jpg")
        try write(".herramienta/package-lock.json")
        try write(".herramienta/node_modules/a.js")
        try write("Library/App/package-lock.json")
        try write("Library/App/node_modules/a.js")
        try fm.createDirectory(at: home.appendingPathComponent("Documents/enlace"), withIntermediateDirectories: true)
        try write("Documents/enlace/package-lock.json")
        try fm.createSymbolicLink(
            at: home.appendingPathComponent("Documents/enlace/node_modules"),
            withDestinationURL: home.appendingPathComponent("Documents/web/src")
        )

        #expect(isAllowed("Documents/web/node_modules"))
        for path in [
            "Documents", "Documents/web", "Documents/web/src", "Documents/web/package.json", "Documents/web/node_modules/a",
            "Documents/fotos/target", "Documents/enlace/node_modules", ".herramienta/node_modules", "Library/App/node_modules"
        ] {
            #expect(!isAllowed(path), "\(path)")
        }
    }

    @Test("Las descargas del actualizador se ofrecen; el resto de datos del navegador, no")
    func offersUpdaterDownloads() async throws {
        defer { try? fm.removeItem(at: home) }
        let support = "Library/Application Support/Google"
        try write("\(support)/GoogleUpdater/crx_cache/a")
        try write("\(support)/Chrome/Default/Bookmarks")
        let items = try await UpdaterDownloadsRule().scan(context: ScanContext(homeDirectory: home, mode: .deepClean))
        #expect(items.map(\.url.lastPathComponent) == ["crx_cache"])
        #expect(isAllowed("\(support)/GoogleUpdater/crx_cache"))
        #expect(!isAllowed("\(support)/GoogleUpdater"))
        #expect(!isAllowed("\(support)/Chrome/Default"))
    }

    @Test("Muestra archivos personales grandes y no repite lo que ya se ofrece limpiar")
    func explainsLargeFiles() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Desktop/video.mp4", bytes: 400_000)
        try write("Desktop/nota.txt", bytes: 1_000)
        try write("Library/Application Support/Juego/datos.bin", bytes: 400_000)
        let provider = MacStorageInsightsProvider(
            homeDirectory: home, includesSystem: false, minimumFileBytes: 300_000, minimumAppDataBytes: 300_000
        )
        let insights = await provider.findInsights()
        #expect(insights.map(\.title) == ["video.mp4", "Juego"])

        let game = try #require(insights.last)
        func offered(_ path: String, _ bytes: Int64) -> CleanupItem {
            CleanupItem(
                ruleID: "r", title: "", humanExplanation: "", consequenceNote: "", url: home.appendingPathComponent(path),
                allocatedBytes: bytes, fileCount: 1, category: .appCaches, safetyLevel: .reviewRequired
            )
        }
        let cache = offered("Library/Application Support/Juego/Cache", 50_000)
        #expect(game.excluding([cache], minimumBytes: 300_000)?.allocatedBytes == game.allocatedBytes - 50_000)
        #expect(game.excluding([offered("Library/Application Support/Juego", game.allocatedBytes)], minimumBytes: 1) == nil)
        #expect(game.excluding([offered("Library/Application Support", 1)], minimumBytes: 1) == nil)
    }

    @Test("Lee el espacio usado por un volumen")
    func readsVolumeUsage() throws {
        #expect(try #require(VolumeUsage.usedBytes(atMountPoint: "/")) > 1_000_000_000)
        #expect(VolumeUsage.usedBytes(atMountPoint: "/no-existe") == nil)
    }
}
