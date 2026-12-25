import OrbitDomain
import SwiftUI

/// Botones principales: analizar, detener y limpiar.
struct ScanActionButtonsView: View {
    let viewModel: CleanScanViewModel

    var body: some View {
        if viewModel.isScanning {
            Button(role: .cancel) {
                viewModel.cancelScan()
            } label: {
                Label("Detener análisis", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        } else {
            Button {
                viewModel.startScan()
            } label: {
                Label(viewModel.report == nil ? "Analizar mi Mac" : "Analizar de nuevo", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .tint(OrbitTheme.accentIndigo)
            .controlSize(.large)
            .disabled(viewModel.isCleaning)

            if let report = viewModel.report, report.selectedBytes > 0 {
                Button {
                    Task { await viewModel.requestCleanup() }
                } label: {
                    Label(
                        viewModel.isDryRunEnabled
                            ? "Simular \(OrbitByteFormatter.string(fromBytes: report.selectedBytes))"
                            : "Limpiar \(OrbitByteFormatter.string(fromBytes: report.selectedBytes))",
                        systemImage: viewModel.isDryRunEnabled ? "eye" : "trash"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbitTheme.cleanAction)
                .controlSize(.large)
                .disabled(viewModel.isCleaning)
            }
        }
    }
}
