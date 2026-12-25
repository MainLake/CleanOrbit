import OrbitDomain
import SwiftUI

/// Aviso discreto de que hay una versión nueva. Solo lleva a su página: no descarga nada.
struct UpdateNoticeView: View {
    let update: AvailableUpdate
    let onDismiss: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("CleanOrbit \(update.version.description) ya está disponible.")
                    .font(.caption.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.caption).iconHitArea(24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Ocultar este aviso")
                .accessibilityLabel("Ocultar este aviso")
            }
            Button("Ver la versión nueva") { openURL(update.pageURL) }
                .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OrbitTheme.accentCyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
