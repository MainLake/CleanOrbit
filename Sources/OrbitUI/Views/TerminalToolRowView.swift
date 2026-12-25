import OrbitDomain
import SwiftUI

/// Fila de un programa de terminal.
struct TerminalToolRowView: View {
    let tool: TerminalTool
    let isUninstalling: Bool
    let isDisabled: Bool
    let onRequestUninstall: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "terminal")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 38)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(verbatim: tool.name).font(.subheadline.weight(.semibold))
                    if tool.isRunning {
                        Text("En marcha")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(OrbitTheme.reviewAmber.opacity(0.16), in: Capsule())
                            .foregroundStyle(OrbitTheme.reviewAmber)
                    }
                }
                Text(verbatim: TerminalToolText.details(of: tool))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(OrbitByteFormatter.string(fromBytes: tool.folderBytes))
                .font(.system(.callout, design: .rounded, weight: .bold))
            Button { OrbitDesktopActions.revealInFinder(tool.folderURL) } label: { Image(systemName: "folder").iconHitArea() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Ver en Finder")
                .accessibilityLabel("Ver \(tool.name) en Finder")
            if isUninstalling {
                ProgressView().controlSize(.small)
            } else {
                Button("Desinstalar…", action: onRequestUninstall)
                    .accessibilityLabel("Desinstalar \(tool.name)")
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isDisabled)
            }
        }
        .padding(14)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }
}
