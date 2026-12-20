import SwiftUI

/// Mensaje cuando no queda nada por limpiar.
struct CleanSlateCardView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.largeTitle)
                .foregroundStyle(OrbitTheme.safeGreen)
            Text("No hay nada que limpiar aquí")
                .font(.headline)
            Text("El último análisis no encontró archivos para limpiar.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
    }
}
