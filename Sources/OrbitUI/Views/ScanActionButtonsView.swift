import SwiftUI

/// Botón de la cabecera: analizar o detener.
struct ScanActionButtonsView: View {
    let viewModel: CleanScanViewModel

    var body: some View {
        Group {
            if viewModel.isScanning {
                Button("Detener análisis", systemImage: "xmark.circle", role: .cancel) { viewModel.cancelScan() }
                    .buttonStyle(.bordered)
            } else if viewModel.report == nil {
                Button("Analizar mi Mac", systemImage: "sparkles") { viewModel.startScan() }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.accentIndigo)
                    .keyboardShortcut(.defaultAction)
            } else {
                // Con resultados a la vista, lo principal es limpiar.
                Button("Analizar de nuevo", systemImage: "arrow.clockwise") { viewModel.startScan() }
                    .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
        .disabled(viewModel.isCleaning)
    }
}
