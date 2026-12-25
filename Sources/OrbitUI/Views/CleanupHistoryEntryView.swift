import OrbitDomain
import SwiftUI

/// Tarjeta de una limpieza: resumen, botón "Deshacer" y detalle desplegable.
struct CleanupHistoryEntryView: View {
    let entry: CleanupHistoryEntry
    let restorableIDs: Set<UUID>
    let isBusy: Bool
    let onUndo: () -> Void
    let onRestoreItem: (UUID) -> Void

    var body: some View {
        DisclosureGroup {
            VStack(spacing: 8) {
                ForEach(entry.items) { item in
                    itemRow(item)
                }
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title)
                        .font(.callout.weight(.semibold))
                    Text("\(entry.date.formatted(date: .abbreviated, time: .shortened)) · \(OrbitCountFormatter.string(entry.items.count, "elemento", "elementos"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(OrbitByteFormatter.string(fromBytes: entry.totalBytes))
                    .font(.system(.callout, design: .rounded, weight: .semibold))
                if restorableIDs.isEmpty {
                    Text(finalState)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Deshacer", systemImage: "arrow.uturn.backward", action: onUndo)
                        .buttonStyle(.bordered)
                        .disabled(isBusy)
                }
            }
            .padding(.leading, 6)
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var finalState: LocalizedStringKey {
        switch entry.restoreState {
        case .full: return "Devuelto"
        case .partial: return "Devuelto en parte"
        case .none: return "Ya no se puede deshacer"
        }
    }

    private func itemRow(_ item: CleanupHistoryItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.caption.weight(.medium))
                Text((item.originalURL.path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.originalURL.path)
            }
            Spacer()
            Text(OrbitByteFormatter.string(fromBytes: item.allocatedBytes))
                .font(.caption)
            if restorableIDs.contains(item.id) {
                Button("Devolver") { onRestoreItem(item.id) }
                    .controlSize(.small)
                    .disabled(isBusy)
                    .accessibilityLabel("Devolver \(item.title)")
            } else {
                Text(item.isRestored ? "Devuelto" : "Ya no está en la Papelera")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 6)
    }
}
