import SwiftUI

/// Resultado de enviar un archivo tuyo a la Papelera, fijo al pie para que "Deshacer" se vea desde cualquier fila.
struct PersonalFileFeedbackBar: View {
    let viewModel: StorageInsightsViewModel

    var body: some View {
        if let message = viewModel.feedbackMessage {
            HStack(spacing: 10) {
                FeedbackNoticeView(message: message, isWarning: viewModel.feedbackIsWarning)
                if viewModel.canUndo {
                    Button("Deshacer", systemImage: "arrow.uturn.backward") { Task { await viewModel.undoLast() } }
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .disabled(viewModel.isBusy)
                }
                Button("Cerrar aviso", systemImage: "xmark") { viewModel.dismissFeedback() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}
