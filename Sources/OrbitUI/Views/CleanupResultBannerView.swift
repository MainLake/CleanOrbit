import OrbitDomain
import SwiftUI

/// Banner post-limpieza que resuelve la confusión de la Papelera en Macs de 256 GB:
/// explica cuánto se liberó ya en disco y permite vaciar en 1 clic lo recién enviado a la Papelera.
public struct CleanupResultBannerView: View {
    private let result: CleanupExecutionResult
    private let isBusy: Bool
    private let onEmptyPendingTrash: () -> Void

    public init(
        result: CleanupExecutionResult,
        isBusy: Bool,
        onEmptyPendingTrash: @escaping () -> Void
    ) {
        self.result = result
        self.isBusy = isBusy
        self.onEmptyPendingTrash = onEmptyPendingTrash
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: result.isDryRun ? "eye.circle.fill" : "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(OrbitTheme.safeGreen)

                VStack(alignment: .leading, spacing: 3) {
                    Text(headlineText)
                        .font(.callout.weight(.semibold))

                    if !result.isDryRun && !result.pendingTrashLocations.isEmpty {
                        Text("Por seguridad los enviamos primero a la Papelera. En macOS, el espacio libre aumenta cuando vacías esos archivos de la Papelera.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if !result.isDryRun && !result.pendingTrashLocations.isEmpty {
                    Button(action: onEmptyPendingTrash) {
                        Label(
                            "Liberar \(OrbitByteFormatter.string(fromBytes: result.bytesPendingInTrash)) ahora",
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.accentIndigo)
                    .disabled(isBusy)
                }
            }

            ForEach(result.skippedReasons, id: \.self) { skipped in
                Text("• \(skipped)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(result.failures) { failure in
                Text("• \(failure.url.lastPathComponent): \(failure.humanReason)")
                    .font(.caption)
                    .foregroundStyle(OrbitTheme.reviewAmber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(OrbitTheme.safeGreen.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var headlineText: String {
        if result.isDryRun {
            return "Simulación completada: podrías recuperar \(OrbitByteFormatter.string(fromBytes: result.freedBytes)) sin tocar datos personales."
        }
        if result.pendingTrashLocations.isEmpty {
            return "¡Espacio liberado! \(OrbitByteFormatter.string(fromBytes: result.physicallyFreedBytes)) ya están disponibles en tu disco."
        }
        return "¡Limpieza segura! \(OrbitByteFormatter.string(fromBytes: result.freedBytes)) fueron movidos a tu Papelera."
    }
}
