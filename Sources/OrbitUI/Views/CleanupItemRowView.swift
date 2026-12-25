import OrbitDomain
import SwiftUI

/// Fila individual explicada sin tecnicismos, con icono real de la app y cierre en 1 clic si está abierta.
public struct CleanupItemRowView: View {
    private let item: CleanupItem
    private let isClosingApp: Bool
    private let onToggle: () -> Void
    private let onCloseRunningApp: () -> Void

    public init(
        item: CleanupItem,
        isClosingApp: Bool = false,
        onToggle: @escaping () -> Void,
        onCloseRunningApp: @escaping () -> Void
    ) {
        self.item = item
        self.isClosingApp = isClosingApp
        self.onToggle = onToggle
        self.onCloseRunningApp = onCloseRunningApp
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .font(.body)
                    .foregroundStyle(item.isSelected ? OrbitTheme.accentCyan : .secondary)
                    .iconHitArea()
            }
            .buttonStyle(.plain)
            .disabled(!item.canToggleSelection)
            .selectionAccessibility(item.title, isSelected: item.isSelected)

            AppIconBadgeView(
                bundleIdentifier: item.associatedBundleIdentifier,
                fileURL: item.associatedBundleIdentifier == nil ? item.url : nil,
                fallbackSymbol: item.category.symbolName,
                size: 30
            )
            .padding(.trailing, 4)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                    SafetyBadgeView(level: item.safetyLevel)
                }

                // En su propia línea: junto al título no cabe en la ventana mínima.
                if item.isInUseBySystem {
                    Label("macOS lo está usando", systemImage: "bolt.horizontal.circle.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(OrbitTheme.reviewAmber)
                } else if let activeApp = item.runningAppName {
                    HStack(spacing: 6) {
                        Label("\(activeApp) abierta", systemImage: "bolt.horizontal.circle.fill")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(OrbitTheme.reviewAmber)
                        Button("Cerrar y marcar", action: onCloseRunningApp)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(isClosingApp)
                        if isClosingApp { ProgressView().controlSize(.mini) }
                    }
                    .lineLimit(1)
                }

                Text(item.humanExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let lastUsedAt = item.lastUsedAt {
                    Text("Último uso: \(lastUsedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Text(item.consequenceNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 5) {
                Text(OrbitByteFormatter.string(fromBytes: item.allocatedBytes))
                    .font(.system(.callout, design: .rounded, weight: .semibold))

                Button {
                    OrbitDesktopActions.revealInFinder(item.url)
                } label: {
                    Label("Ver en Finder", systemImage: "folder")
                        .font(.caption)
                }
                .buttonStyle(.link)
                .help(item.url.path)
                .accessibilityLabel("Ver \(item.title) en Finder")
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        // Toda la fila marca y desmarca, no solo el cuadrito.
        .contentShape(Rectangle())
        .onTapGesture { if item.canToggleSelection { onToggle() } }
    }
}
