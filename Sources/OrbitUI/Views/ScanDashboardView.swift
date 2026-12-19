import OrbitDomain
import SwiftUI

/// Pantalla principal de Smart Clean y Limpieza Profunda.
public struct ScanDashboardView: View {
    @Bindable private var viewModel: CleanScanViewModel

    public init(viewModel: CleanScanViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                heroHeaderCard

                if let cleanupResult = viewModel.lastCleanupResult {
                    CleanupResultBannerView(
                        result: cleanupResult,
                        isBusy: viewModel.isCleaning,
                        onEmptyPendingTrash: {
                            Task { await viewModel.emptyPendingTrashNow() }
                        }
                    )
                }

                if !viewModel.groupedCategories.isEmpty {
                    categoriesSection
                } else if viewModel.report != nil && !viewModel.isScanning {
                    cleanSlateCard
                }
            }
            .padding(24)
        }
        .navigationTitle(viewModel.mode.title)
    }

    private var heroHeaderCard: some View {
        HStack(spacing: 32) {
            OrbitalRingView(state: viewModel.ringState)
                .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.mode.title)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(viewModel.mode.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                statusDescription

                HStack(spacing: 12) {
                    primaryActionButtons

                    Toggle(isOn: $viewModel.isDryRunEnabled) {
                        Label("Simular (Dry Run)", systemImage: "shield.lefthalf.filled")
                            .font(.caption.weight(.medium))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .help("Prueba cuánto liberarías sin mover ni un solo archivo.")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(OrbitTheme.orbitGradient.opacity(0.28), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusDescription: some View {
        if viewModel.isScanning {
            Text(viewModel.currentRuleLabel)
                .font(.callout)
                .foregroundStyle(OrbitTheme.accentCyan)
        } else if let report = viewModel.report {
            Text("Encontramos **\(OrbitByteFormatter.string(fromBytes: report.totalDiscoveredBytes))** en \(report.items.count) elementos. Puedes enviarlos a la Papelera y luego liberarlos del disco con un clic.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            Text("Analiza tu Mac en segundos sin procesos ocultos. Solo marcamos por defecto elementos **100% regenerables** que jamás borran tus fotos, documentos ni sesiones.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var primaryActionButtons: some View {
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
                Label(viewModel.report == nil ? "Escanear mi Mac" : "Volver a escanear", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .tint(OrbitTheme.accentIndigo)
            .controlSize(.large)

            if let report = viewModel.report, report.selectedBytes > 0 {
                Button {
                    Task { await viewModel.performCleanup() }
                } label: {
                    Label(
                        viewModel.isDryRunEnabled
                            ? "Simular \(OrbitByteFormatter.string(fromBytes: report.selectedBytes))"
                            : "Limpiar \(OrbitByteFormatter.string(fromBytes: report.selectedBytes))",
                        systemImage: viewModel.isDryRunEnabled ? "eye" : "trash"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(OrbitTheme.safeGreen)
                .controlSize(.large)
                .disabled(viewModel.isCleaning)
            }
        }
    }

    private var categoriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Detalle transparente de lo encontrado")
                    .font(.headline)
                Spacer()
                Button("Seleccionar solo 100% Seguros") {
                    viewModel.selectOnlySafeAuto()
                }
                .buttonStyle(.link)
                .font(.caption.weight(.semibold))
            }

            ForEach(viewModel.groupedCategories, id: \.category) { group in
                CleanupCategorySectionView(
                    category: group.category,
                    items: group.items,
                    totalBytes: group.totalBytes,
                    onToggleItem: { viewModel.toggleItem($0) },
                    onCloseRunningApp: { id in Task { await viewModel.closeRunningAppAndSelect(id) } },
                    onSetAllInCategory: { viewModel.setCategorySelection(group.category, isSelected: $0) }
                )
            }
        }
    }

    private var cleanSlateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.largeTitle)
                .foregroundStyle(OrbitTheme.safeGreen)
            Text("Tu Mac está libre de basura en esta sección")
                .font(.headline)
            Text("No quedan archivos temporales innecesarios pendientes de limpiar.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
    }
}
