import SwiftUI

/// Aviso fijo al pie. No empuja la lista: si lo hiciera, el siguiente clic caería en otra fila.
struct FeedbackBar: View {
    let message: String?
    let isWarning: Bool
    var isBusy = false
    /// `nil` si no hay nada que deshacer.
    var onUndo: (() -> Void)?
    let onDismiss: () -> Void

    var body: some View {
        if let message {
            HStack(spacing: 10) {
                FeedbackNoticeView(message: message, isWarning: isWarning)
                if let onUndo {
                    Button("Deshacer", systemImage: "arrow.uturn.backward", action: onUndo)
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .disabled(isBusy)
                }
                Button(action: onDismiss) { Image(systemName: "xmark").iconHitArea() }
                    .buttonStyle(.borderless)
                    .help("Cerrar aviso")
                    .accessibilityLabel("Cerrar aviso")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}
