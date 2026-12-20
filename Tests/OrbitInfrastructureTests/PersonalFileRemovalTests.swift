import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

private struct RejectingTrash: TrashService {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        Issue.record("No debía moverse nada")
        return TrashBatchResult(records: [], failures: [])
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

@Suite("OrbitInfrastructure — Archivos personales elegidos por el usuario")
struct PersonalFileRemovalTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    private func write(_ path: String) throws {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
    }

    @Test("Acepta un archivo suelto y rechaza carpetas, enlaces, datos internos y fototecas")
    func acceptsOnlyLooseFiles() throws {
        defer { try? fm.removeItem(at: home) }
        let blocked = [
            "Library/Keychains/login.db", "Library/Application Support/App/datos", ".ssh/id", "Documents/.oculto/a",
            "Pictures/Fotos.photoslibrary/originals/boda.jpg", "Desktop/App.app/Contents/binario"
        ]
        for path in blocked + ["Desktop/video.mp4"] { try write(path) }
        try fm.createSymbolicLink(
            at: home.appendingPathComponent("Desktop/enlace.mp4"), withDestinationURL: home.appendingPathComponent("Desktop/video.mp4")
        )

        let pathGuard = SystemPathGuard(homeDirectory: home)
        func isAllowed(_ path: String) -> Bool {
            pathGuard.validatePersonalFileRemoval(of: home.appendingPathComponent(path)).isAllowed
        }
        #expect(isAllowed("Desktop/video.mp4"))
        for path in blocked + ["Desktop", "Desktop/enlace.mp4", "Desktop/no-existe.mp4", "../fuera.mp4"] {
            #expect(!isAllowed(path), "\(path)")
        }
        // El permiso general no cambia: ni las reglas ni Space Map pueden tocarlo.
        #expect(!pathGuard.validateDeletion(of: home.appendingPathComponent("Desktop/video.mp4")).isAllowed)
        #expect(pathGuard.classify(url: home.appendingPathComponent("Desktop/video.mp4")) == .protected)
    }

    @Test("No mueve nada que no sea un archivo personal, aunque se lo pidan")
    func refusesOtherKinds() async throws {
        defer { try? fm.removeItem(at: home) }
        try write("Library/Application Support/App/datos")
        try write("Desktop/video.mp4")
        let useCase = TrashPersonalFileUseCase(
            safetyValidator: SystemPathGuard(homeDirectory: home), trashService: RejectingTrash(),
            history: CleanupHistoryUseCase(
                store: FileCleanupHistoryStore(homeDirectory: home), restorer: WorkspaceTrashRestorer(homeDirectory: home)
            )
        )
        for (kind, path) in [(StorageInsight.Kind.personalFile, "Library/Application Support/App/datos"), (.appData, "Desktop/video.mp4")] {
            let insight = StorageInsight(
                id: path, kind: kind, title: "t", advice: "", allocatedBytes: 1, url: home.appendingPathComponent(path)
            )
            guard case .failed = await useCase.execute(insight) else {
                Issue.record("Debía rechazar \(path)")
                continue
            }
        }
    }
}
