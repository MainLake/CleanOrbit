import OrbitDomain
import SwiftUI

/// Pantalla principal de Smart Clean y Limpieza Profunda: pensada para limpiar en 1 clic sin miedo.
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
                    cleanupResultBanner(cleanupResult)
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
            Text("Encontramos **\(OrbitByteFormatter.string(fromBytes: report.totalDiscoveredBytes))** en \(report.items.count) grupos. Todo se envía primero a tu **Papelera** para máxima tranquilidad.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            Text("Analiza tu Mac en segundos sin procesos ocultos. Solo seleccionamos por defecto archivos **100% regenerables** que jamás borran tus fotos, documentos ni sesiones.")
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
                Label(
                    viewModel.report == nil ? "Escanear mi Mac" : "Volver a escanear",
                    systemImage: "sparkles"
                )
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
                    onSetAllInCategory: { viewModel.setCategorySelection(group.category, isSelected: $0) }
                )
            }
        }
    }

    private func cleanupResultBanner(_ result: CleanupExecutionResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: result.isDryRun ? "info.circle.fill" : "checkmark.seal.fill")
                    .foregroundStyle(OrbitTheme.safeGreen)
                Text(
                    result.isDryRun
                        ? "Simulación completada: podrías recuperar \(OrbitByteFormatter.string(fromBytes: result.freedBytes)) sin tocar datos personales."
                        : "¡Listo! \(OrbitByteFormatter.string(fromBytes: result.freedBytes)) fueron enviados a la Papelera de forma segura."
                )
                .font(.callout.weight(.semibold))
            }

            ForEach(result.skippedReasons, id: \.self) { skipped in
                Text("• \(skipped)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(result.failures) { failure in
                Text("• \(failure.url.lastPathComponent): \(failure.humanReason)")
                    .font(.caption)
                    .foregroundStyle(OrbitTheme.reviewAmber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(OrbitTheme.safeGreen.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var cleanSlateCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.largeTitle)
                .foregroundStyle(OrbitTheme.safeGreen)
            Text("Tu Mac está libre de basura en esta categoría")
                .font(.headline)
            Text("No encontramos archivos temporales innecesarios que ocupen espacio significativo.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
    }
}
