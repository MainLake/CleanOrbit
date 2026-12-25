import OrbitDomain
import SwiftUI

/// Programas instalados por terminal, con su carpeta, sus comandos y su arranque automático.
struct TerminalToolsListView: View {
    let viewModel: TerminalToolsViewModel
    @State private var pendingTool: TerminalTool?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Programas que se instalan con un comando y guardan sus archivos en una carpeta oculta. Los de Homebrew no salen aquí.")
                .font(.caption)
                .foregroundStyle(.secondary)
            content
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FeedbackBar(
                message: viewModel.feedbackMessage, isWarning: viewModel.feedbackIsWarning, isBusy: viewModel.isUndoing,
                onUndo: viewModel.canUndo ? { Task { await viewModel.undoLast() } } : nil,
                onDismiss: viewModel.dismissFeedback
            )
            .padding(.horizontal, -24)
            .padding(.bottom, -24)
        }
        .task {
            if !viewModel.hasLoaded { await viewModel.refresh() }
        }
        .confirmationDialog(
            "¿Desinstalar este programa?",
            isPresented: Binding(get: { pendingTool != nil }, set: { if !$0 { pendingTool = nil } }),
            presenting: pendingTool
        ) { tool in
            Button("Enviar \(tool.name) a la Papelera (\(OrbitByteFormatter.string(fromBytes: tool.folderBytes)))", role: .destructive) {
                Task { await viewModel.uninstall(tool) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { tool in
            Text(verbatim: TerminalToolText.confirmation(for: tool))
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            ProgressView("Buscando programas de terminal…")
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.tools.isEmpty {
            Text("No encontramos programas de terminal que se puedan desinstalar desde aquí.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.vertical, 32)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.tools) { tool in
                        TerminalToolRowView(
                            tool: tool,
                            isUninstalling: viewModel.uninstallingID == tool.id,
                            isDisabled: viewModel.uninstallingID != nil,
                            onRequestUninstall: { pendingTool = tool }
                        )
                    }
                }
            }
        }
    }
}

/// Textos de un programa de terminal.
enum TerminalToolText {
    static func details(of tool: TerminalTool) -> String {
        var parts = [(tool.folderURL.path as NSString).abbreviatingWithTildeInPath]
        if !tool.commandURLs.isEmpty {
            parts.append(OrbitCountFormatter.string(tool.commandURLs.count, "comando", "comandos"))
        }
        if !tool.startupAgents.isEmpty { parts.append(String(localized: "Arranca al iniciar sesión")) }
        return parts.joined(separator: " · ")
    }

    static func confirmation(for tool: TerminalTool) -> String {
        var paragraphs = [
            String(localized: "Puede guardar ajustes, claves y conversaciones dentro de su carpeta. Si los necesitas, haz antes una copia.")
        ]
        if tool.isRunning || !tool.startupAgents.isEmpty {
            paragraphs.append(String(localized: "CleanOrbit lo detendrá y quitará su arranque automático."))
        }
        let moved = [tool.folderURL] + tool.commandURLs + tool.startupAgents.map(\.url)
        paragraphs.append(moved.map { ($0.path as NSString).abbreviatingWithTildeInPath }.joined(separator: "\n"))
        if let mention = tool.shellMentions.first {
            paragraphs.append(String(localized: "Quedará una referencia en \(mention.fileName), línea \(mention.line). Puedes quitarla tú con un editor de texto."))
        }
        return paragraphs.joined(separator: "\n\n")
    }
}
