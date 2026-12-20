import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Double] = []
    func record(_ value: Double) { lock.withLock { recorded.append(value) } }
    var values: [Double] { lock.withLock { recorded } }
}

@Suite("OrbitInfrastructure — Medición física")
struct FootprintTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)

    private func write(_ path: String, bytes: Int) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: bytes).write(to: url)
    }

    @Test("Cuenta una vez los enlaces duros y no sigue los simbólicos")
    func countsEachBlockOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("medir/a.bin", bytes: 400_000)
        try write("fuera/b.bin", bytes: 900_000)
        let folder = root.appendingPathComponent("medir")
        try FileManager.default.linkItem(at: folder.appendingPathComponent("a.bin"), to: folder.appendingPathComponent("copia.bin"))
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("enlace"), withDestinationURL: root.appendingPathComponent("fuera")
        )

        let footprint = APFSFileScanner.measureFootprint(at: folder)
        #expect(footprint.fileCount == 1)
        #expect((400_000..<500_000).contains(footprint.allocatedBytes))
        #expect(footprint.unreadableFolderCount == 0)
    }

    @Test("Space Map marca como parcial una carpeta con contenido bloqueado a cualquier profundidad")
    func flagsNestedUnreadableFolders() async throws {
        try write("Library/Containers/app/data.bin", bytes: 100_000)
        try write("Library/visible.bin", bytes: 100_000)
        let locked = root.appendingPathComponent("Library/Containers/app").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked)
            try? FileManager.default.removeItem(at: root)
        }

        let scanner = APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: root))
        let node = try #require(await scanner.scanDirectory(at: root))
        #expect(node.children.first?.name == "Library")
        #expect(node.children.first?.unreadableFolderCount == 1)
    }

    @Test("El progreso crece y termina en 1")
    func reportsProgress() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<12 { try write("carpeta\(index % 3)/\(index).bin", bytes: 5_000) }
        let recorder = ProgressRecorder()
        let scanner = APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: root))
        _ = await scanner.scanDirectory(at: root) { recorder.record($0) }

        #expect(recorder.values.last == 1)
        #expect(recorder.values == recorder.values.sorted())
    }
}
