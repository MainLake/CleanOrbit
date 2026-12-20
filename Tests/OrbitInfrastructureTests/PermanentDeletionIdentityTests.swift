import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

/// Todo ocurre en una carpeta personal temporal, con su propia .Trash.
@Suite("OrbitInfrastructure — Borrar para siempre solo lo mismo que se conocía")
struct PermanentDeletionIdentityTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default
    private var service: WorkspaceTrashService { WorkspaceTrashService(homeDirectory: home) }
    private var useCase: ExecuteCleanupUseCase {
        ExecuteCleanupUseCase(
            safetyValidator: SystemPathGuard(homeDirectory: home), trashService: service, runningAppsProvider: NoRunningApps()
        )
    }

    private func url(_ path: String) -> URL { home.appendingPathComponent(path) }

    @discardableResult
    private func write(_ path: String, _ text: String) throws -> URL {
        try fm.createDirectory(at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url(path))
        return url(path)
    }

    private func read(_ path: String) -> String? { try? String(contentsOf: url(path), encoding: .utf8) }
    private func number(_ path: String) -> UInt64? { WorkspaceTrashRestorer.fileNumber(atPath: url(path).path) }

    /// El archivo nuevo se crea antes de quitar el anterior para que no pueda heredar su número.
    private func replace(_ path: String, with text: String) throws {
        try write("nuevo", text)
        try fm.removeItem(at: url(path))
        try fm.moveItem(at: url("nuevo"), to: url(path))
    }

    private func pending(_ path: String, _ fileNumber: UInt64?) -> CleanupExecutionResult {
        CleanupExecutionResult(
            isDryRun: false, cleanedItemIDs: [UUID()], freedBytes: 10,
            pendingTrashItems: [PendingTrashItem(url: url(path), allocatedBytes: 10, fileNumber: fileNumber)],
            skippedReasons: [], failures: []
        )
    }

    @Test("Liberar borra lo que se envió, pero no otro elemento con el mismo nombre")
    func purgeChecksFileNumber() async throws {
        defer { try? fm.removeItem(at: home) }
        try write(".Trash/informe", "mío")
        let sent = number(".Trash/informe")
        try replace(".Trash/informe", with: "del usuario")

        let rejected = await useCase.purgePendingTrash(from: pending(".Trash/informe", sent))
        #expect(rejected.physicallyFreedBytes == 0)
        #expect(rejected.failures.first?.humanReason.contains("Ya no es el mismo elemento") == true)
        #expect(read(".Trash/informe") == "del usuario")

        let accepted = await useCase.purgePendingTrash(from: pending(".Trash/informe", number(".Trash/informe")))
        #expect(accepted.physicallyFreedBytes == 10)
        #expect(accepted.failures.isEmpty)
        #expect(read(".Trash/informe") == nil)
    }

    @Test("Sin número de archivo no se borra nada")
    func unknownNumberIsRejected() async throws {
        defer { try? fm.removeItem(at: home) }
        try write(".Trash/a", "a")
        let result = await useCase.purgePendingTrash(from: pending(".Trash/a", nil))
        #expect(result.failures.count == 1)
        #expect(result.physicallyFreedBytes == 0)
        #expect(read(".Trash/a") == "a")
    }

    @Test("Un enlace de la Papelera se libera sin tocar su destino")
    func deletesLinkNotItsDestination() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Documents/carta", "carta")
        try write(".Trash/otro", "otro")
        for (name, destination) in [("externo", "Documents/carta"), ("interno", ".Trash/otro"), ("roto", "no-existe")] {
            try fm.createSymbolicLink(at: url(".Trash/\(name)"), withDestinationURL: url(destination))
            let result = await useCase.purgePendingTrash(from: pending(".Trash/\(name)", number(".Trash/\(name)")))
            #expect(result.failures.isEmpty)
            #expect(result.physicallyFreedBytes == 10)
            #expect(number(".Trash/\(name)") == nil)
        }
        #expect(read("Documents/carta") == "carta")
        #expect(read(".Trash/otro") == "otro")
    }

    @Test("Ningún rodeo permite borrar fuera de la Papelera")
    func neverLeavesTheTrash() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Documents/carta", "carta")
        try write(".Trash/a/b", "b")
        try fm.createSymbolicLink(at: url(".Trash/carpeta"), withDestinationURL: url("Documents"))
        try fm.createSymbolicLink(at: url("atajo"), withDestinationURL: url(".Trash/a"))

        let pathGuard = SystemPathGuard(homeDirectory: home)
        let outside = [
            ".Trash/carpeta/carta", ".Trash/../Documents/carta", ".Trash/a/..", ".Trash/a/../..", ".Trash", "atajo", "Documents/carta"
        ]
        for path in outside {
            let target = TrashDeletionTarget(url: url(path), expectedFileNumber: number(path))
            let result = await service.permanentlyDeleteFromTrash([target])
            #expect(result.records.isEmpty, "\(path)")
            #expect(result.failures.count == 1, "\(path)")
            #expect(!pathGuard.isInsideUserTrash(url(path)), "\(path)")
        }
        #expect(read("Documents/carta") == "carta")
        #expect(read(".Trash/a/b") == "b")
        #expect(number("atajo") != nil)
    }

    @Test("Lo que ya estaba en la Papelera no se borra si se sustituyó después del análisis")
    func scannedTrashItemMustBeTheSame() async throws {
        defer { try? fm.removeItem(at: home) }
        try write(".Trash/vieja", "vieja")
        try write(".Trash/igual", "igual")
        let scanned = try await TrashCanRule().scan(
            context: ScanContext(homeDirectory: home, mode: .smartClean, minimumReportableBytes: 0)
        )
        #expect(scanned.count == 2)
        // El número debe sobrevivir a las copias que hace el análisis.
        let items = scanned.map { item in
            var copy = item.withRunningApp(name: nil)
            copy.isSelected = true
            return copy
        }
        try replace(".Trash/vieja", with: "del usuario")

        let result = await useCase.execute(items: items, options: CleanupExecutionOptions(allowPermanentDeletion: true))
        #expect(result.historyItems.map(\.originalURL.lastPathComponent) == ["igual"])
        #expect(result.failures.map(\.url.lastPathComponent) == ["vieja"])
        #expect(read(".Trash/vieja") == "del usuario")
        #expect(read(".Trash/igual") == nil)
    }
}
