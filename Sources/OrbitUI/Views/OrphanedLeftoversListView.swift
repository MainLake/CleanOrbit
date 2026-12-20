import OrbitDomain
import SwiftUI

/// Datos que dejaron aplicaciones que ya no están instaladas.
struct OrphanedLeftoversListView: View {
    let viewModel: UninstallerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Datos que dejaron aplicaciones que ya no están en tu Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.selectedOrphansBytes > 0 {
                    Button {
                        Task { await viewModel.cleanSelectedOrphans() }
                    } label: {
                        Label("Enviar a la Papelera (\(OrbitByteFormatter.string(fromBytes: viewModel.selectedOrphansBytes)))", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.cleanAction)
                }
            }

            if viewModel.orphanedLeftovers.isEmpty {
                Text("No encontramos restos de aplicaciones borradas.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 32)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.orphanedLeftovers) { orphan in
                            HStack(spacing: 12) {
                                Button { viewModel.toggleOrphan(orphan.id) } label: {
                                    Image(systemName: orphan.isSelected ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(orphan.isSelected ? OrbitTheme.accentCyan : .secondary)
                                }
                                .buttonStyle(.plain)
                                .selectionAccessibility(String(localized: "Restos de \(orphan.suspectedAppName)"), isSelected: orphan.isSelected)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Restos de \(orphan.suspectedAppName)").font(.subheadline.weight(.semibold))
                                    Text("\(orphan.locationKind) · \(orphan.identifierHint)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(OrbitByteFormatter.string(fromBytes: orphan.allocatedBytes))
                                    .font(.system(.callout, design: .rounded, weight: .semibold))
                                Button("Ver en Finder") { OrbitDesktopActions.revealInFinder(orphan.url) }
                                    .buttonStyle(.link)
                                    .font(.caption)
                            }
                            .padding(12)
                            .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
    }
}
