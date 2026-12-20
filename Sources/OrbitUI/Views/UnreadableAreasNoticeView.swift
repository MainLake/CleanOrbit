import SwiftUI

/// Aviso de que el análisis está incompleto porque macOS no permitió leer algunas carpetas.
struct UnreadableAreasNoticeView: View {
    let areas: [String]

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "lock.trianglebadge.exclamationmark")
                .font(.title3)
                .foregroundStyle(OrbitTheme.reviewAmber)
            VStack(alignment: .leading, spacing: 3) {
                Text("No pudimos revisar todo")
                    .font(.callout.weight(.semibold))
                Text("macOS bloqueó: \(areas.joined(separator: ", ")). Activa el Acceso total al disco y vuelve a analizar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Abrir Ajustes") { OrbitDesktopActions.openFullDiskAccessSettings() }
                .controlSize(.small)
        }
        .padding(16)
        .background(OrbitTheme.reviewAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
