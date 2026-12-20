import Foundation
import Observation
import OrbitDomain

/// ViewModel del apartado «Programas de terminal».
@MainActor
@Observable
public final class TerminalToolsViewModel {
    public private(set) var tools: [TerminalTool] = []
    public private(set) var isLoading = false
    public private(set) var hasLoaded = false
    /// Programa que se está desinstalando. Solo uno a la vez.
    public private(set) var uninstallingID: TerminalTool.ID?
    public private(set) var feedbackMessage: String?
    public private(set) var feedbackIsWarning = false

    private let scanner: any TerminalToolScanner
    private let uninstallTool: UninstallTerminalToolUseCase
    private let onStorageChanged: @MainActor () async -> Void

    public init(
        scanner: any TerminalToolScanner,
        uninstallTool: UninstallTerminalToolUseCase,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.scanner = scanner
        self.uninstallTool = uninstallTool
        self.onStorageChanged = onStorageChanged
    }

    public func refresh() async {
        guard !isLoading, uninstallingID == nil else { return }
        feedbackMessage = nil
        await load()
    }

    public func reloadIfLoaded() async {
        if hasLoaded { await refresh() }
    }

    public func uninstall(_ tool: TerminalTool) async {
        guard uninstallingID == nil, !isLoading else { return }
        uninstallingID = tool.id
        feedbackMessage = nil
        let outcome = await uninstallTool.execute(folder: tool.folderURL)
        uninstallingID = nil

        switch outcome {
        case .uninstalled(let removed, let pending):
            tools.removeAll { $0.id == tool.id }
            let size = OrbitByteFormatter.string(fromBytes: removed.folderBytes)
            var message = String(localized: "«\(removed.name)» está en la Papelera (\(size)). Puedes deshacerlo en Historial.")
            if !removed.startupAgents.isEmpty {
                message += " " + String(localized: "Si lo deshaces, volverá a arrancar solo cuando inicies sesión.")
            }
            if !pending.isEmpty {
                message += " " + String(localized: "Sin mover: \(OrbitCountFormatter.string(pending.count, "elemento", "elementos")).")
            }
            showFeedback(message, isWarning: !pending.isEmpty)
            await onStorageChanged()
        case .stillRunning:
            showFeedback(String(localized: "«\(tool.name)» sigue en marcha. Ciérralo y vuelve a intentarlo."), isWarning: true)
            await load()
        case .failed(let reason):
            showFeedback(String(localized: "No se desinstaló «\(tool.name)». \(reason)"), isWarning: true)
            await load()
        }
    }

    private func load() async {
        isLoading = true
        tools = await scanner.scan()
        hasLoaded = true
        isLoading = false
    }

    private func showFeedback(_ message: String, isWarning: Bool) {
        feedbackMessage = message
        feedbackIsWarning = isWarning
    }
}
