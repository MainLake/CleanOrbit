import OrbitDomain
import SwiftUI

/// Fila del mapa del disco con tamaño relativo y acciones.
struct SpaceNodeRowView: View {
    let node: SpaceNode
    let parentTotalBytes: Int64
    /// `nil` mientras se comprueba.
    let removal: ManualRemoval?
    let onDrillDown: () -> Void
    let onMoveToTrash: () -> Void

    var body: some View {
        let fraction = min(1.0, max(0.02, Double(node.allocatedBytes) / Double(parentTotalBytes)))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AppIconBadgeView(fileURL: node.url, fallbackSymbol: node.isDirectory ? "folder.fill" : "doc.fill", size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(node.displayName).font(.subheadline.weight(.semibold))
                        if let removal { SafetyBadgeView(level: badgeLevel(removal)) }
                    }
                    if let hint = hint {
                        Text(hint).font(.caption).foregroundStyle(.secondary)
                    }
                    if node.unreadableFolderCount > 0 {
                        Text("Total parcial. macOS bloqueó \(OrbitCountFormatter.string(node.unreadableFolderCount, "carpeta", "carpetas")).")
                            .font(.caption)
                            .foregroundStyle(OrbitTheme.reviewAmber)
                    }
                }
                Spacer()
                Text(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))
                    .font(.system(.callout, design: .rounded, weight: .bold))

                HStack(spacing: 0) {
                    Button { OrbitDesktopActions.revealInFinder(node.url) } label: {
                        Image(systemName: "folder").iconHitArea()
                    }
                    .buttonStyle(.borderless)
                    .help("Ver en Finder")
                    .accessibilityLabel("Ver \(node.displayName) en Finder")

                    if removal?.isAllowed == true {
                        Button(role: .destructive, action: onMoveToTrash) { Image(systemName: "trash").iconHitArea() }
                            .buttonStyle(.borderless)
                            .help("Enviar a la Papelera")
                            .accessibilityLabel("Enviar \(node.displayName) a la Papelera")
                    }

                    if node.isDirectory {
                        Button(action: onDrillDown) { Image(systemName: "chevron.right").iconHitArea() }
                            .buttonStyle(.borderless)
                            .help("Abrir esta carpeta")
                            .accessibilityLabel("Abrir \(node.displayName)")
                    }
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule().fill(OrbitTheme.orbitGradient).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 5)
        }
        .padding(12)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if node.isDirectory { onDrillDown() } }
    }

    private var hint: String? {
        if let known = node.humanHint { return known }
        if case .blocked(let reason) = removal { return reason }
        return nil
    }

    private func badgeLevel(_ removal: ManualRemoval) -> SafetyLevel {
        guard removal.isAllowed else { return .protected }
        return node.safetyLevel == .protected ? .reviewRequired : node.safetyLevel
    }
}
