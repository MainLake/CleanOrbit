import Foundation
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Motivo de los fallos de la Papelera")
struct TrashFailureReasonTests {
    @Test("Un elemento bloqueado se explica como bloqueado y no se mueve")
    func explainsLockedItems() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("CleanOrbitTests-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: url)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: url.path)
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: url.path)
            try? FileManager.default.removeItem(at: url)
        }

        let result = await WorkspaceTrashService().moveToTrash(urls: [url])
        #expect(result.trashedURLs.isEmpty)
        #expect(FileManager.default.fileExists(atPath: url.path))
        let reason = try #require(result.failures.first?.humanReason)
        #expect(reason.contains("bloqueado"))
        #expect(!reason.contains("Acceso total"))
    }
}
