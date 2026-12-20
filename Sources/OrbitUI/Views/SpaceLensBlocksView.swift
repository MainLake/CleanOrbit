import OrbitDomain
import SwiftUI

/// Mapa visual tipo mosaico proporcional para identificar al instante los mayores consumidores.
public struct SpaceLensBlocksView: View {
    private let nodes: [SpaceNode]
    private let totalBytes: Int64
    private let onSelectNode: (SpaceNode) -> Void

    private static let tileColors: [Color] = [
        // Lo bastante oscuros para leer el texto blanco.
        OrbitTheme.accentIndigo,
        Color(red: 0.03, green: 0.45, blue: 0.68),
        Color(red: 0.14, green: 0.41, blue: 0.82),
        Color(red: 0.45, green: 0.34, blue: 0.86),
        Color(red: 0.04, green: 0.46, blue: 0.50),
        Color(red: 0.28, green: 0.42, blue: 0.70)
    ]

    public init(
        nodes: [SpaceNode],
        totalBytes: Int64,
        onSelectNode: @escaping (SpaceNode) -> Void
    ) {
        self.nodes = Array(nodes.prefix(6))
        self.totalBytes = max(1, totalBytes)
        self.onSelectNode = onSelectNode
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lo que más ocupa")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            GeometryReader { geo in
                let widths = ProportionalTileLayout.widths(
                    weights: nodes.map { Double($0.allocatedBytes) }, totalWidth: geo.size.width, spacing: 6, minimum: 92
                )
                HStack(spacing: 6) {
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                        let rawShare = CGFloat(node.allocatedBytes) / CGFloat(totalBytes)

                        Button {
                            if node.isDirectory { onSelectNode(node) } else { OrbitDesktopActions.revealInFinder(node.url) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    AppIconBadgeView(fileURL: node.url, fallbackSymbol: "folder.fill", size: 22)
                                    Spacer()
                                    Text("\(Int(round(Double(rawShare) * 100)))%")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white.opacity(0.9))
                                }
                                Spacer()
                                Text(node.displayName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))
                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .padding(10)
                            .frame(width: widths[idx], height: 86)
                            .background(
                                Self.tileColors[idx % Self.tileColors.count].gradient,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(node.displayName), \(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))")
                        .help("\(node.displayName): \(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))")
                    }
                }
            }
            .frame(height: 86)
        }
    }
}
