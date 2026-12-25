import OrbitDomain
import SwiftUI

/// Datos que dejaron aplicaciones que ya no están instaladas.
struct OrphanedLeftoversListView: View {
    let viewModel: UninstallerViewModel
    @State private var isConfirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Datos que dejaron aplicaciones que ya no están en tu Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                // Siempre presente: si apareciera al marcar, la lista bajaría bajo el cursor.
                if !viewModel.orphanedLeftovers.isEmpty {
                    Button {
                        isConfirming = true
                    } label: {
                        if viewModel.selectedOrphansCount == 0 {
                            Text("Nada marcado")
                        } else {
                            Label("Enviar a la Papelera (\(OrbitByteFormatter.string(fromBytes: viewModel.selectedOrphansBytes)))", systemImage: "trash")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.cleanAction)
                    .disabled(viewModel.selectedOrphansCount == 0)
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
                                        .iconHitArea()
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
                                    .accessibilityLabel("Ver \(orphan.suspectedAppName) en Finder")
                            }
                            .padding(12)
                            .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                            .onTapGesture { viewModel.toggleOrphan(orphan.id) }
                        }
                    }
                }
            }
        }
        .confirmationDialog("¿Enviar estos restos a la Papelera?", isPresented: $isConfirming) {
            Button("Enviar a la Papelera", role: .destructive) { Task { await viewModel.cleanSelectedOrphans() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            let count = OrbitCountFormatter.string(viewModel.selectedOrphansCount, "elemento", "elementos")
            Text("Has elegido \(count) (\(OrbitByteFormatter.string(fromBytes: viewModel.selectedOrphansBytes))).\n\nEstos restos pueden incluir documentos, partidas guardadas, proyectos o bases de datos que creaste con esas aplicaciones.\n\nIrán a la Papelera. Puedes deshacerlo en Historial mientras no la vacíes.")
        }
    }
}
