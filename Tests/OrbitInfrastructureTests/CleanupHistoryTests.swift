import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Historial y Deshacer")
struct CleanupHistoryTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    private func write(_ path: String, _ text: String) throws {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ path: String) -> String? {
        try? String(contentsOf: home.appendingPathComponent(path), encoding: .utf8)
    }

    /// Simula el envío a una Papelera temporal, sin tocar la real.
    private func trash(_ path: String, as name: String) throws -> CleanupHistoryItem {
        let destination = home.appendingPathComponent(".Trash/\(name)")
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: home.appendingPathComponent(path), to: destination)
        return CleanupHistoryItem(
            title: name, originalURL: home.appendingPathComponent(path), trashedURL: destination,
            fileNumber: WorkspaceTrashRestorer.fileNumber(atPath: destination.path), allocatedBytes: 10
        )
    }

    private func makeHistory() -> CleanupHistoryUseCase {
        CleanupHistoryUseCase(
            store: FileCleanupHistoryStore(homeDirectory: home), restorer: WorkspaceTrashRestorer(homeDirectory: home)
        )
    }

    @Test("Deshacer devuelve todo a su sitio y sigue registrado al reabrir la app")
    func undoRestoresAndPersists() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Library/A/dentro/hijo", "hijo")
        try write("Library/A/otro", "otro")
        // Primero se limpió lo de dentro y después la carpeta entera.
        let items = [try trash("Library/A/dentro", as: "dentro"), try trash("Library/A", as: "A")]
        let id = try #require(await makeHistory().record(title: "Smart Clean", items: items))

        let reopened = makeHistory()
        #expect(await reopened.restorableItemIDs() == Set(items.map(\.id)))
        let result = await reopened.undo(entryID: id)
        #expect(result.failures.isEmpty)
        #expect(read("Library/A/dentro/hijo") == "hijo")
        #expect(read("Library/A/otro") == "otro")

        let later = makeHistory()
        #expect(await later.entries().first?.items.allSatisfy(\.isRestored) == true)
        #expect(await later.restorableItemIDs().isEmpty)
    }

    @Test("Nunca reemplaza una versión nueva")
    func neverOverwrites() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("cache/db", "antigua")
        let item = try trash("cache", as: "cache")
        try write("cache/db", "nueva")

        let result = await WorkspaceTrashRestorer(homeDirectory: home).restore([item])
        #expect(result.restored.isEmpty)
        #expect(result.failures.first?.humanReason.contains("versión nueva") == true)
        #expect(read("cache/db") == "nueva")
        #expect(read(".Trash/cache/db") == "antigua")
    }

    @Test("No devuelve otro archivo con el mismo nombre, ni nada de fuera de la Papelera")
    func rejectsImpostors() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("uno", "mío")
        let item = try trash("uno", as: "uno")
        // El archivo ajeno se crea antes de borrar el nuestro para que no pueda heredar su número.
        try write("ajeno", "ajeno")
        try fm.removeItem(at: home.appendingPathComponent(".Trash/uno"))
        try fm.moveItem(at: home.appendingPathComponent("ajeno"), to: home.appendingPathComponent(".Trash/uno"))

        try write("Documents/carta", "carta")
        let outside = home.appendingPathComponent("Documents/carta")
        let forged = CleanupHistoryItem(
            title: "carta", originalURL: home.appendingPathComponent("x"), trashedURL: outside,
            fileNumber: WorkspaceTrashRestorer.fileNumber(atPath: outside.path), allocatedBytes: 1
        )

        let restorer = WorkspaceTrashRestorer(homeDirectory: home)
        #expect(await restorer.itemsStillInTrash([item, forged]).isEmpty)
        #expect(await restorer.restore([item, forged]).restored.isEmpty)
        #expect(read("uno") == nil)
        #expect(read(".Trash/uno") == "ajeno")
        #expect(read("Documents/carta") == "carta")
    }

    @Test("Un historial dañado se aparta en vez de perderse")
    func keepsDamagedHistory() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Library/Application Support/CleanOrbit/history.json", "no es json")
        let store = FileCleanupHistoryStore(homeDirectory: home)
        #expect(await store.load().isEmpty)
        try await store.save([])
        let files = try fm.contentsOfDirectory(atPath: home.appendingPathComponent("Library/Application Support/CleanOrbit").path)
        #expect(files.count == 2)
    }
    @Test("Si el historial no se puede escribir, el guardado falla en vez de callarlo")
    func reportsWriteFailure() async throws {
        defer { try? fm.removeItem(at: home) }
        // Un archivo ocupa el lugar de la carpeta donde se guarda.
        try write("Library/Application Support", "estorbo")
        let store = FileCleanupHistoryStore(homeDirectory: home)
        await #expect(throws: (any Error).self) { try await store.save([]) }

        try fm.removeItem(at: home.appendingPathComponent("Library/Application Support"))
        try await store.save([CleanupHistoryEntry(title: "Prueba", items: [])])
        #expect(await store.load().map(\.title) == ["Prueba"])
    }
}
