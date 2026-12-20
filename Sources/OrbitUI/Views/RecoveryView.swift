import OrbitDomain
import SwiftUI

/// "Recupera espacio": un recorrido de una pregunta por pantalla, de lo que más ocupa a lo que menos.
public struct RecoveryView: View {
    @Bindable private var viewModel: RecoveryViewModel

    public init(viewModel: RecoveryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Group {
            switch viewModel.phase {
            case .intro:
                intro
            case .analyzing:
                analyzing
            case .step(let step):
                RecoveryStepView(viewModel: viewModel, step: step)
                    .id(step)
            case .summary:
                RecoverySummaryView(viewModel: viewModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Recupera espacio")
    }

    private var intro: some View {
        VStack(spacing: 18) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 46))
                .foregroundStyle(OrbitTheme.orbitGradient)
            Text("Recupera espacio")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text("Analizamos el disco y te enseñamos qué ocupa más, empezando por lo más grande. En cada paso eliges qué quitar.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Button("Empezar", systemImage: "arrow.right") { Task { await viewModel.start() } }
                .buttonStyle(.borderedProminent)
                .tint(OrbitTheme.accentIndigo)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(24)
    }

    /// Mientras se buscan los archivos grandes el total aún no es definitivo.
    private var ringState: OrbitalRingView.VisualState {
        .scanning(progress: viewModel.scan.isScanning ? viewModel.scan.scanProgress : 1, liveBytes: viewModel.scan.liveDiscoveredBytes)
    }

    private var analyzing: some View {
        VStack(spacing: 20) {
            OrbitalRingView(state: ringState)
            Text(viewModel.scan.isScanning ? viewModel.scan.currentRuleLabel : String(localized: "Buscando tus archivos más grandes…"))
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Detener") { viewModel.cancelAnalysis() }
                .buttonStyle(.bordered)
        }
        .padding(24)
    }
}
