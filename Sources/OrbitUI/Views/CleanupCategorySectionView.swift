import OrbitDomain
import SwiftUI

/// Tarjeta expandible de una categoría de limpieza explicada en lenguaje sencillo.
public struct CleanupCategorySectionView: View {
    private let category: CleanupCategory
    private let items: [CleanupItem]
    private let totalBytes: Int64
    private let onToggleItem: (UUID) -> Void
    private let onSetAllInCategory: (Bool) -> Void

    @State private var isExpanded = false

    public init(
        category: CleanupCategory,
        items: [CleanupItem],
        totalBytes: Int64,
        onToggleItem: @escaping (UUID) -> Void,
        onSetAllInCategory: @escaping (Bool) -> Void
    ) {
        self.category = category
        self.items = items
        self.totalBytes = totalBytes
        self.onToggleItem = onToggleItem
        self.onSetAllInCategory = onSetAllInCategory
    }

    private var selectedBytesInCategory: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.allocatedBytes }
    }

    private var areAllSelectableChecked: Bool {
        let selectable = items.filter { !$0.isAppCurrentlyRunning }
        return !selectable.isEmpty && selectable.allSatisfy(\.isSelected)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.snappy(duration: 0.25)) {
                        isExpanded.toggle()
                    }
                }

            if isExpanded {
                Divider()
                    .padding(.horizontal, 16)

                VStack(spacing: 8) {
                    ForEach(items) { item in
                        CleanupItemRowView(item: item) {
                            onToggleItem(item.id)
                        }
                    }
                }
                .padding(14)
            }
        }
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var headerRow: some View {
        HStack(spacing: 14) {
            Button {
                onSetAllInCategory(!areAllSelectableChecked)
            } label: {
                Image(systemName: areAllSelectableChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(areAllSelectableChecked ? OrbitTheme.accentCyan : .secondary)
            }
            .buttonStyle(.plain)
            .help("Marcar o desmarcar esta categoría")

            Image(systemName: category.symbolName)
                .font(.title3)
                .frame(width: 36, height: 36)
                .background(OrbitTheme.orbitGradient.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(OrbitTheme.accentCyan)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(category.humanTitle)
                        .font(.headline)
                    Text("\(items.count)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                Text(category.humanSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(OrbitByteFormatter.string(fromBytes: totalBytes))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                if selectedBytesInCategory > 0 {
                    Text("\(OrbitByteFormatter.string(fromBytes: selectedBytesInCategory)) marcados")
                        .font(.caption2)
                        .foregroundStyle(OrbitTheme.safeGreen)
                } else {
                    Text("Opcional")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }
}

/// Fila individual explicada sin tecnicismos, con acceso directo a Finder para máxima transparencia.
private struct CleanupItemRowView: View {
    let item: CleanupItem
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .font(.body)
                    .foregroundStyle(item.isSelected ? OrbitTheme.accentCyan : .secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                    SafetyBadgeView(level: item.safetyLevel)
                    if let activeApp = item.runningAppName {
                        Label("\(activeApp) está abierta", systemImage: "bolt.horizontal.circle.fill")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(OrbitTheme.reviewAmber)
                    }
                }

                Text(item.humanExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(item.consequenceNote)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Text(OrbitByteFormatter.string(fromBytes: item.allocatedBytes))
                    .font(.system(.callout, design: .rounded, weight: .semibold))

                Button {
                    OrbitDesktopActions.revealInFinder(item.url)
                } label: {
                    Label("Ver en Finder", systemImage: "folder")
                        .font(.caption2)
                }
                .buttonStyle(.link)
                .help(item.url.path)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
