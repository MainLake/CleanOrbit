import OrbitDomain
import SwiftUI

/// Botones del paso: limpiar lo marcado y seguir, siempre en el mismo sitio.
struct RecoveryStepBar: View {
    let viewModel: RecoveryViewModel
    let step: RecoveryStep

    var body: some View {
        let selected = viewModel.selectedBytes(in: step)
        let isLast = viewModel.steps.last == step
        HStack(spacing: 12) {
            Button("Atrás") { viewModel.goBack() }
                .disabled(viewModel.steps.first == step || viewModel.isBusy)
            Spacer()
            if viewModel.isBusy { ProgressView().controlSize(.small) }
            if selected > 0 {
                Button(cleanTitle(selected)) { Task { await viewModel.requestCleanup(of: step) } }
                    .buttonStyle(.borderedProminent)
                    .tint(step == .trash ? .red : OrbitTheme.cleanAction)
                    .disabled(viewModel.isBusy)
            }
            Button(isLast ? "Ver resultado" : "Siguiente") { Task { await viewModel.advance() } }
                .disabled(viewModel.isBusy)
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func cleanTitle(_ bytes: Int64) -> String {
        let size = OrbitByteFormatter.string(fromBytes: bytes)
        if viewModel.scan.isDryRunEnabled { return "Simular \(size)" }
        return step == .trash ? String(localized: "Borrar \(size)…") : String(localized: "Enviar \(size) a la Papelera")
    }
}

/// Qué pasó con lo último que se limpió en este paso, con los motivos de lo que no se pudo.
struct RecoveryCleanupFeedbackBar: View {
    let scan: CleanScanViewModel

    var body: some View {
        if let result = scan.lastCleanupResult {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    FeedbackNoticeView(message: message(for: result), isWarning: result.outcome == .nothingCleaned)
                    if scan.canUndoLastCleanup {
                        Button("Deshacer", systemImage: "arrow.uturn.backward") { Task { await scan.undoLastCleanup() } }
                            .buttonStyle(.bordered)
                            .fixedSize()
                            .disabled(scan.isCleaning)
                    }
                }
                let problems = result.skippedReasons + result.failures.map { "\($0.url.lastPathComponent): \($0.humanReason)" }
                ForEach(problems.prefix(4), id: \.self) { problem in
                    Text("• \(problem)").font(.caption).foregroundStyle(.secondary)
                }
                if problems.count > 4 {
                    Text("Y \(problems.count - 4) más.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(.bar)
        } else if let message = scan.undoMessage {
            FeedbackNoticeView(message: message, isWarning: scan.undoIsWarning)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(.bar)
        }
    }

    private func message(for result: CleanupExecutionResult) -> String {
        let size = OrbitByteFormatter.string(fromBytes: result.freedBytes)
        switch result.outcome {
        case .simulated: return String(localized: "Simulación: se limpiarían \(size).")
        case .nothingCleaned: return String(localized: "No se limpió nada.")
        case .movedToTrash: return String(localized: "\(size) en la Papelera. Podrás vaciarla al final.")
        case .freed: return String(localized: "Liberados: \(size).")
        }
    }
}
