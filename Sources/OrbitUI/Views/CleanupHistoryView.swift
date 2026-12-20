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

                if let message = viewModel.feedbackMessage {
                    FeedbackNoticeView(message: message, isWarning: viewModel.feedbackIsWarning)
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
                    .padding(.top, 60)
                }
            }
            .padding(24)
        }
        .navigationTitle("Historial")
        .task { await viewModel.refresh() }
        .onChange(of: controlActiveState) { _, state in
            // Al volver de Finder, la Papelera pudo cambiar.
            if state == .key { Task { await viewModel.refresh() } }
        }
    }
}
