import OrbitDomain
import SwiftUI

/// Tarjeta expandible de una categoría de limpieza explicada en lenguaje sencillo.
public struct CleanupCategorySectionView: View {
    private let category: CleanupCategory
    private let items: [CleanupItem]
    private let totalBytes: Int64
    private let closingItemID: UUID?
    private let onToggleItem: (UUID) -> Void
    private let onCloseRunningApp: (UUID) -> Void
    private let onSetAllInCategory: (Bool) -> Void

    @State private var isExpanded = false

    public init(
        category: CleanupCategory,
        items: [CleanupItem],
        totalBytes: Int64,
        closingItemID: UUID? = nil,
        onToggleItem: @escaping (UUID) -> Void,
        onCloseRunningApp: @escaping (UUID) -> Void,
        onSetAllInCategory: @escaping (Bool) -> Void
    ) {
        self.category = category
        self.items = items
        self.totalBytes = totalBytes
        self.closingItemID = closingItemID
        self.onToggleItem = onToggleItem
        self.onCloseRunningApp = onCloseRunningApp
        self.onSetAllInCategory = onSetAllInCategory
    }

    private var selectedBytesInCategory: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.allocatedBytes }
    }

    private var areAllSelectableChecked: Bool {
        let selectable = items.filter { !$0.isAppCurrentlyRunning }
        return !selectable.isEmpty && selectable.allSatisfy(\.isSelected)
    }

    private var selectionSymbol: String {
        // Con algo sin marcar, aunque sea de una app abierta, no se da la categoría por completa.
        if items.allSatisfy(\.isSelected) { return "checkmark.circle.fill" }
        return selectedBytesInCategory > 0 ? "minus.circle.fill" : "circle"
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
                        CleanupItemRowView(
                            item: item,
                            isClosingApp: closingItemID == item.id,
                            onToggle: { onToggleItem(item.id) },
                            onCloseRunningApp: { onCloseRunningApp(item.id) }
                        )
                    }
                }
                .padding(14)
            }
        }
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            Button {
                onSetAllInCategory(!areAllSelectableChecked)
            } label: {
                Image(systemName: selectionSymbol)
                    .font(.title3)
                    .foregroundStyle(selectedBytesInCategory > 0 ? OrbitTheme.accentCyan : .secondary)
                    .iconHitArea()
            }
            .buttonStyle(.plain)
            .help("Marcar o desmarcar esta categoría")
            .selectionAccessibility(category.humanTitle, isSelected: areAllSelectableChecked)

            Image(systemName: category.symbolName)
                .font(.title3)
                .frame(width: 36, height: 36)
                .background(OrbitTheme.orbitGradient.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(OrbitTheme.accentCyan)
                .padding(.trailing, 4)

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
                        .font(.caption)
                        .foregroundStyle(OrbitTheme.safeGreen)
                } else {
                    Text("Nada marcado")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button { withAnimation(.snappy(duration: 0.25)) { isExpanded.toggle() } } label: {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .iconHitArea()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Ocultar detalle de \(category.humanTitle)" : "Ver detalle de \(category.humanTitle)")
        }
        .padding(16)
    }
}
