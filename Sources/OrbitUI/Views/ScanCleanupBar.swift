import OrbitDomain
import SwiftUI

/// Limpiar lo marcado, siempre a la vista aunque la lista sea larga.
struct ScanCleanupBar: View {
    @Bindable var viewModel: CleanScanViewModel

    /// Con la simulación activada la barra se queda: si no, no habría dónde desactivarla.
    private var isVisible: Bool {
        !viewModel.isScanning && viewModel.report != nil && (!viewModel.groupedCategories.isEmpty || viewModel.isDryRunEnabled)
    }

    var body: some View {
        if isVisible {
            HStack(spacing: 12) {
                Toggle(isOn: $viewModel.isDryRunEnabled) {
                    Label("Solo simular", systemImage: "eye")
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Calcula cuánto se liberaría sin mover archivos.")
                Spacer()
                if viewModel.isCleaning { ProgressView().controlSize(.small) }
                cleanButton
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private var cleanButton: some View {
        let bytes = viewModel.report?.selectedBytes ?? 0
        let size = OrbitByteFormatter.string(fromBytes: bytes)
        return Button {
            Task { await viewModel.requestCleanup() }
        } label: {
            if bytes == 0 {
                Text("Nada marcado")
            } else {
                Label(viewModel.isDryRunEnabled ? "Simular \(size)" : "Limpiar \(size)", systemImage: viewModel.isDryRunEnabled ? "eye" : "trash")
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(OrbitTheme.cleanAction)
        .controlSize(.large)
        .disabled(viewModel.isCleaning || bytes == 0)
    }
}
