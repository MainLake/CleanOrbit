import OrbitDomain
import SwiftUI

/// Banner post-limpieza que resuelve la confusión de la Papelera en Macs de 256 GB:
/// explica cuánto se liberó ya en disco y permite vaciar en 1 clic lo recién enviado a la Papelera.
public struct CleanupResultBannerView: View {
    private let result: CleanupExecutionResult
    private let nameOfFailed: (URL) -> String
    private let isBusy: Bool
    @Binding private var isConfirming: Bool
    private let onUndo: (() -> Void)?
    private let onRequestEmpty: () -> Void
    private let onConfirmEmpty: () -> Void

    public init(
        result: CleanupExecutionResult,
        nameOfFailed: @escaping (URL) -> String,
        isBusy: Bool,
        isConfirming: Binding<Bool>,
        onUndo: (() -> Void)?,
        onRequestEmpty: @escaping () -> Void,
        onConfirmEmpty: @escaping () -> Void
    ) {
        self.result = result
        self.nameOfFailed = nameOfFailed
        self.isBusy = isBusy
        self._isConfirming = isConfirming
        self.onUndo = onUndo
        self.onRequestEmpty = onRequestEmpty
        self.onConfirmEmpty = onConfirmEmpty
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: symbolName)
                    .font(.title3)
                    .foregroundStyle(tint)

                VStack(alignment: .leading, spacing: 3) {
                    Text(headlineText)
                        .font(.callout.weight(.semibold))

                    if !result.isDryRun && !result.pendingTrashLocations.isEmpty {
                        Text("Ocupan espacio hasta que los liberes. Antes, comprueba que tus apps funcionan.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if !result.isDryRun && !result.pendingTrashLocations.isEmpty {
                    if let onUndo {
                        Button("Deshacer", systemImage: "arrow.uturn.backward", action: onUndo)
                            .buttonStyle(.bordered)
                            .fixedSize()
                            .disabled(isBusy)
                    }
                    Button(action: onRequestEmpty) {
                        Label(
                            "Liberar \(OrbitByteFormatter.string(fromBytes: result.bytesPendingInTrash))…",
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.accentIndigo)
                    .fixedSize()
                    .disabled(isBusy)
                }
            }

            ForEach(result.skippedReasons, id: \.self) { skipped in
                Text("• \(skipped)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(result.failures) { failure in
                Text("• \(nameOfFailed(failure.url)): \(failure.humanReason)")
                    .font(.caption)
                    .foregroundStyle(OrbitTheme.reviewAmber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .confirmationDialog("¿Borrar para siempre lo que acabas de limpiar?", isPresented: $isConfirming) {
            Button("Borrar para siempre", role: .destructive, action: onConfirmEmpty)
            Button("Cancelar", role: .cancel) {}
        } message: {
            let count = OrbitCountFormatter.string(result.pendingTrashLocations.count, "elemento", "elementos")
            Text("\(count) (\(OrbitByteFormatter.string(fromBytes: result.bytesPendingInTrash))). No se puede deshacer. El resto de tu Papelera no se toca.")
        }
    }

    private var tint: Color {
        result.outcome == .nothingCleaned ? OrbitTheme.reviewAmber : OrbitTheme.safeGreen
    }

    private var symbolName: String {
        switch result.outcome {
        case .simulated: return "eye.circle.fill"
        case .nothingCleaned: return "exclamationmark.circle.fill"
        case .movedToTrash, .freed: return "checkmark.seal.fill"
        }
    }

    private var headlineText: String {
        let total = OrbitByteFormatter.string(fromBytes: result.freedBytes)
        let freed = OrbitByteFormatter.string(fromBytes: result.physicallyFreedBytes)
        switch result.outcome {
        case .simulated:
            return String(localized: "Simulación: se limpiarían \(total).")
        case .nothingCleaned:
            return result.isDryRun
                ? String(localized: "Simulación: no se limpiaría nada.")
                : String(localized: "No se limpió nada.")
        case .freed:
            return String(localized: "Liberados: \(freed).")
        case .movedToTrash:
            return result.physicallyFreedBytes > 0
                ? String(localized: "Limpiados: \(total). Liberados: \(freed).")
                : String(localized: "\(total) en la Papelera.")
        }
    }
}
