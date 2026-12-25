import Foundation
import OrbitDomain
import Testing

private actor Events {
    private(set) var log: [String] = []
    func add(_ event: String) { log.append(event) }
}

private struct ToolScanner: TerminalToolScanner {
    let tool: TerminalTool?
    let running: Bool
    func scan() async -> [TerminalTool] { tool.map { [$0] } ?? [] }
    func inspect(folder: URL) async -> TerminalTool? { tool }
    func isRunning(folder: URL) async -> Bool { running }
}

private struct AgentController: StartupAgentController {
    let events: Events
    let stops: Bool
    func stop(_ agent: TerminalTool.StartupAgent) async -> Bool { await events.add("stop"); return stops }
    func start(_ agent: TerminalTool.StartupAgent) async { await events.add("start") }
}

private struct Validator: PathSafetyValidator {
    var removal = ManualRemoval.toolData
    func validateDeletion(of url: URL) -> PathValidationResult { .blocked(reason: "no") }
    func validateToolLinkRemoval(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func manualRemoval(of url: URL) -> ManualRemoval { removal }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct Trash: TrashService {
    let events: Events
    var failing: String?
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        for url in urls where url.lastPathComponent != failing { await events.add(url.lastPathComponent) }
        return TrashBatchResult(
            records: urls.filter { $0.lastPathComponent != failing }.map {
                TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/t/" + $0.lastPathComponent))
            },
            failures: urls.filter { $0.lastPathComponent == failing }.map { TrashItemFailure(url: $0, humanReason: "Sin permiso") }
        )
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private struct Store: CleanupHistoryStore {
    func load() async -> [CleanupHistoryEntry] { [] }
    func save(_ entries: [CleanupHistoryEntry]) async {}
}

private struct Restorer: TrashRestorer {
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) async -> Set<UUID> { [] }
    func restore(_ items: [CleanupHistoryItem]) async -> RestoreBatchResult { RestoreBatchResult(restored: items, failures: []) }
}

@Suite("OrbitDomain — Desinstalar un programa de terminal")
struct UninstallTerminalToolTests {
    private let events = Events()
    private let history = CleanupHistoryUseCase(store: Store(), restorer: Restorer())
    private let tool = TerminalTool(
        name: "tool", folderURL: URL(fileURLWithPath: "/h/.tool"), folderBytes: 10,
        commandURLs: [URL(fileURLWithPath: "/h/.local/bin/tool")],
        startupAgents: [.init(label: "dev.tool", url: URL(fileURLWithPath: "/h/Library/LaunchAgents/dev.tool.plist"), isLoaded: true)]
    )

    private func run(
        found: Bool = true, running: Bool = false, stops: Bool = true, failing: String? = nil, removal: ManualRemoval = .toolData
    ) async -> UninstallTerminalToolUseCase.Outcome {
        await useCase(found: found, running: running, stops: stops, failing: failing, removal: removal).execute(folder: tool.folderURL)
    }

    private func useCase(
        found: Bool = true, running: Bool = false, stops: Bool = true, failing: String? = nil, removal: ManualRemoval = .toolData
    ) -> UninstallTerminalToolUseCase {
        UninstallTerminalToolUseCase(
            scanner: ToolScanner(tool: found ? tool : nil, running: running),
            agentController: AgentController(events: events, stops: stops),
            safetyValidator: Validator(removal: removal), trashService: Trash(events: events, failing: failing),
            history: history, retryDelay: .zero
        )
    }

    @Test("Lo detiene, mueve primero la carpeta y lo registra junto")
    func uninstalls() async throws {
        #expect(await run() == .uninstalled(tool, pendingURLs: []))
        #expect(await events.log == ["stop", ".tool", "tool", "dev.tool.plist"])
        let entry = try #require(await history.entries().first)
        #expect(entry.items.map(\.allocatedBytes) == [10, 0, 0])
    }

    @Test("Si sigue en marcha no mueve nada y vuelve a activar el arranque")
    func keepsRunningTool() async {
        #expect(await run(running: true) == .stillRunning)
        #expect(await events.log == ["stop", "start"])
        #expect(await history.entries().isEmpty)
    }

    @Test("Si el arranque no se detiene no mueve nada")
    func keepsStubbornAgent() async {
        #expect(await run(stops: false) == .stillRunning)
        #expect(await events.log == ["stop", "start"])
    }

    @Test("Si la carpeta no se puede mover, lo demás queda como estaba")
    func failedFolder() async {
        #expect(await run(failing: ".tool") == .failed(reason: "Sin permiso"))
        #expect(await events.log == ["stop", "start"])
    }

    @Test("Informa de las piezas que no se movieron")
    func reportsPending() async {
        #expect(await run(failing: "dev.tool.plist") == .uninstalled(tool, pendingURLs: tool.startupAgents.map(\.url)))
    }

    @Test("No toca un programa que ya no se reconoce o está protegido")
    func refuses() async {
        guard case .failed = await run(found: false) else { Issue.record("Debía fallar"); return }
        #expect(await run(removal: .blocked(reason: "Claves")) == .failed(reason: "Claves"))
        #expect(await events.log.isEmpty)
    }

    @Test("Deshacer devuelve la carpeta y sus enlaces, y solo una vez")
    func undoRestoresEverything() async {
        #expect(await run() == .uninstalled(tool, pendingURLs: []))
        let entry = await history.entries().first
        let result = await useCase().undo(tool)
        #expect(result.restored.count == entry?.items.count)
        #expect(await useCase().undo(tool).restored.isEmpty)
    }
}
