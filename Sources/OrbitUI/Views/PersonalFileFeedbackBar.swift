import SwiftUI

/// Resultado de enviar un archivo tuyo a la Papelera.
struct PersonalFileFeedbackBar: View {
    let viewModel: StorageInsightsViewModel

    var body: some View {
        FeedbackBar(
            message: viewModel.feedbackMessage,
            isWarning: viewModel.feedbackIsWarning,
            isBusy: viewModel.isBusy,
            onUndo: viewModel.canUndo ? { Task { await viewModel.undoLast() } } : nil,
            onDismiss: viewModel.dismissFeedback
        )
    }
}
