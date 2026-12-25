import OrbitDomain
import SwiftUI

/// Historial de limpiezas con opción de devolver cada cosa a su sitio.
public struct CleanupHistoryView: View {
    private let viewModel: CleanupHistoryViewModel
    @Environment(\.controlActiveState) private var controlActiveState

    public init(viewModel: CleanupHistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Historial")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Puedes deshacer una limpieza mientras sus archivos sigan en la Papelera.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ForEach(viewModel.entries) { entry in
                    CleanupHistoryEntryView(
                        entry: entry,
                        restorableIDs: Set(viewModel.restorableItems(in: entry).map(\.id)),
                        isBusy: viewModel.isRestoring,
                        onUndo: { Task { await viewModel.undo(entry) } },
                        onRestoreItem: { id in Task { await viewModel.restore([id], from: entry) } }
                    )
                }

                if viewModel.hasLoaded && viewModel.entries.isEmpty {
                    ContentUnavailableView(
                        "Aún no hay limpiezas",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Lo que limpies a partir de ahora aparecerá aquí.")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FeedbackBar(
                message: viewModel.feedbackMessage, isWarning: viewModel.feedbackIsWarning, onDismiss: viewModel.dismissFeedback
            )
        }
        .navigationTitle("Historial")
        .task {
            // Un aviso de la visita anterior ya no viene a cuento.
            viewModel.dismissFeedback()
            await viewModel.refresh()
        }
        .onChange(of: controlActiveState) { _, state in
            // Al volver de Finder, la Papelera pudo cambiar.
            if state == .key { Task { await viewModel.refresh() } }
        }
    }
}
