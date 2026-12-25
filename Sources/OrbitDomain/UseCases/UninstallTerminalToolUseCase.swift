import Foundation

/// Caso de uso: detiene un programa de terminal, envía sus piezas a la Papelera y lo registra para deshacerlo.
public struct UninstallTerminalToolUseCase: Sendable {
    public enum Outcome: Sendable, Equatable {
        case uninstalled(TerminalTool, pendingURLs: [URL])
        case stillRunning
        case failed(reason: String)
    }

    private let scanner: any TerminalToolScanner
    private let agentController: any StartupAgentController
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let history: CleanupHistoryUseCase
    private let retryDelay: Duration

    public init(
        scanner: any TerminalToolScanner,
        agentController: any StartupAgentController,
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        history: CleanupHistoryUseCase,
        retryDelay: Duration = .milliseconds(500)
    ) {
        self.scanner = scanner
        self.agentController = agentController
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.history = history
        self.retryDelay = retryDelay
    }

    public func execute(folder: URL) async -> Outcome {
        // La lista puede ser antigua: solo se quita lo que se acaba de comprobar.
        guard let tool = await scanner.inspect(folder: folder) else {
            return .failed(reason: String(localized: "Ya no está ahí o no se puede confirmar qué archivos son suyos."))
        }
        if case .blocked(let reason) = safetyValidator.manualRemoval(of: tool.folderURL) {
            return .failed(reason: reason)
        }

        var stopped: [TerminalTool.StartupAgent] = []
        for agent in tool.startupAgents where agent.isLoaded {
            // Se apunta antes: aunque tarde más de lo esperado, la orden de parar ya está dada.
            stopped.append(agent)
            guard await agentController.stop(agent) else {
                await restart(stopped)
                return .stillRunning
            }
        }
        guard await hasClosed(tool) else {
            await restart(stopped)
            return .stillRunning
        }

        // Primero la carpeta: si no se puede mover, lo demás se queda como estaba.
        let folderResult = await trashService.moveToTrash(urls: [tool.folderURL])
        guard !folderResult.records.isEmpty else {
            await restart(stopped)
            return .failed(reason: folderResult.failures.first?.humanReason ?? String(localized: "El archivo ya no está ahí."))
        }
        let links = tool.commandURLs + tool.startupAgents.map(\.url)
        let allowed = links.filter { safetyValidator.validateToolLinkRemoval(of: $0).isAllowed }
        let linkResult = await trashService.moveToTrash(urls: allowed)

        let records = folderResult.records + linkResult.records
        await history.record(title: String(localized: "Desinstalación: \(tool.name)"), items: records.map { record in
            let isFolder = record.originalURL == tool.folderURL
            return CleanupHistoryItem(
                title: isFolder ? tool.name : record.originalURL.lastPathComponent,
                record: record, allocatedBytes: isFolder ? tool.folderBytes : 0
            )
        })
        let moved = Set(linkResult.records.map(\.originalURL))
        return .uninstalled(tool, pendingURLs: links.filter { !moved.contains($0) })
    }

    /// Devuelve la última desinstalación de este programa.
    public func undo(_ tool: TerminalTool) async -> RestoreBatchResult {
        let entry = await history.entries().first { entry in
            entry.items.contains { $0.originalURL == tool.folderURL && !$0.isRestored }
        }
        guard let entry else { return RestoreBatchResult(restored: [], failures: []) }
        return await history.undo(entryID: entry.id)
    }

    /// Un programa tarda un momento en cerrarse después de detener su arranque.
    private func hasClosed(_ tool: TerminalTool) async -> Bool {
        for attempt in 0..<6 {
            if await !scanner.isRunning(folder: tool.folderURL) { return true }
            if attempt < 5 { try? await Task.sleep(for: retryDelay) }
        }
        return false
    }

    private func restart(_ agents: [TerminalTool.StartupAgent]) async {
        for agent in agents { await agentController.start(agent) }
    }
}
