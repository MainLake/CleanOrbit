import OrbitDomain
import SwiftUI

/// Mapa visual tipo mosaico proporcional (estilo Space Lens) para identificar al instante los mayores consumidores.
public struct SpaceLensBlocksView: View {
    private let nodes: [SpaceNode]
    private let totalBytes: Int64
    private let onSelectNode: (SpaceNode) -> Void

    private static let tileColors: [Color] = [
        OrbitTheme.accentIndigo,
        OrbitTheme.accentCyan,
        Color(red: 0.25, green: 0.56, blue: 0.96),
        Color(red: 0.45, green: 0.34, blue: 0.92),
        Color(red: 0.16, green: 0.68, blue: 0.72),
        Color(red: 0.32, green: 0.48, blue: 0.80)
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
            Text("Vista rápida de mayores consumidores")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            GeometryReader { geo in
                HStack(spacing: 6) {
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { idx, node in
                        let rawShare = CGFloat(node.allocatedBytes) / CGFloat(totalBytes)
                        let clampedWidth = max(92, (geo.size.width - CGFloat(nodes.count - 1) * 6) * rawShare)

                        Button {
                            if node.isDirectory { onSelectNode(node) }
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
                                Text(node.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))
                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .padding(10)
                            .frame(width: clampedWidth, height: 86)
                            .frame(maxWidth: idx == 0 ? .infinity : clampedWidth)
                            .background(
                                Self.tileColors[idx % Self.tileColors.count].gradient,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .help("\(node.name) — \(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))")
                    }
                }
            }
            .frame(height: 86)
        }
    }
}
