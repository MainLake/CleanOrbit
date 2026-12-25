import Foundation
import OrbitDomain
import SwiftUI

/// Tus archivos más grandes. Cada uno se envía por separado y con su propia confirmación.
struct PersonalFilesListView: View {
    @Bindable var viewModel: StorageInsightsViewModel
    let files: [StorageInsight]
    let canTrash: Bool
    /// Recibe la entrada del historial de cada archivo enviado a la Papelera.
    let onTrashed: (UUID?) async -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(files) { file in
                HStack(spacing: 12) {
                    AppIconBadgeView(bundleIdentifier: nil, fileURL: file.url, fallbackSymbol: "doc", size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(file.advice).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(OrbitByteFormatter.string(fromBytes: file.allocatedBytes))
                        .font(.system(.callout, design: .rounded, weight: .semibold))
                    if let url = file.url {
                        Button("Ver en Finder") { OrbitDesktopActions.revealInFinder(url) }
                            .accessibilityLabel("Ver \(file.title) en Finder")
                    }
                    Button("A la Papelera…", systemImage: "trash") { viewModel.pendingConfirmation = file }
                        .disabled(viewModel.isBusy || !canTrash)
                        .accessibilityLabel("Enviar \(file.title) a la Papelera")
                }
                .padding(10)
                .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .personalFileConfirmation(viewModel, onTrashed: onTrashed)
    }
}

extension View {
    /// Confirmación, archivo por archivo, antes de enviar algo tuyo a la Papelera.
    func personalFileConfirmation(
        _ viewModel: StorageInsightsViewModel, onTrashed: @escaping (UUID?) async -> Void = { _ in }
    ) -> some View {
        confirmationDialog(
            "¿Enviar este archivo a la Papelera?",
            isPresented: Binding(
                get: { viewModel.pendingConfirmation != nil },
                set: { if !$0 { viewModel.pendingConfirmation = nil } }
            ),
            presenting: viewModel.pendingConfirmation
        ) { file in
            Button("Enviar a la Papelera", role: .destructive) {
                Task { await onTrashed(await viewModel.moveToTrash(file)) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { file in
            Text("\(file.title) (\(OrbitByteFormatter.string(fromBytes: file.allocatedBytes)))\n\(file.advice)\n\nPodrás recuperarlo mientras siga en la Papelera.")
        }
    }
}
