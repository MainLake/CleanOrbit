import OrbitDomain
import SwiftUI

/// Lo que CleanOrbit no limpia por su cuenta: qué es, cómo reducirlo y, si es un archivo tuyo, enviarlo a la Papelera.
struct StorageInsightsSectionView: View {
    @Bindable var viewModel: StorageInsightsViewModel
    let insights: [StorageInsight]
    /// En falso durante una simulación.
    let canTrash: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("También ocupa espacio")
                    .font(.headline)
                Text("Son archivos tuyos o los administra otra app, así que no vienen marcados.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if viewModel.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Buscando archivos grandes y datos del sistema…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(StorageInsight.Kind.allCases) { kind in
                let matching = insights.filter { $0.kind == kind }
                if !matching.isEmpty { group(kind, matching) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .personalFileConfirmation(viewModel)
    }

    private func group(_ kind: StorageInsight.Kind, _ items: [StorageInsight]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind.title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(OrbitByteFormatter.string(fromBytes: items.reduce(0) { $0 + $1.allocatedBytes }))
                    .font(.system(.callout, design: .rounded, weight: .semibold))
            }
            ForEach(items) { item in
                Divider()
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(item.advice)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let url = item.url {
                        Button("Ver en Finder") { OrbitDesktopActions.revealInFinder(url) }
                            .buttonStyle(.link)
                            .font(.caption)
                            .accessibilityLabel("Ver \(item.title) en Finder")
                    }
                    Text(OrbitByteFormatter.string(fromBytes: item.allocatedBytes))
                        .font(.system(.callout, design: .rounded, weight: .medium))
                        .frame(minWidth: 72, alignment: .trailing)
                    if kind == .personalFile {
                        Button { viewModel.pendingConfirmation = item } label: { Image(systemName: "trash").iconHitArea() }
                            .buttonStyle(.borderless)
                            .disabled(viewModel.isBusy || !canTrash)
                            .help("Enviar a la Papelera")
                            .accessibilityLabel("Enviar \(item.title) a la Papelera")
                    }
                }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
