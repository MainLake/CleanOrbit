import SwiftUI

/// Aviso breve tras una acción: verde si salió bien, ámbar si algo quedó a medias.
struct FeedbackNoticeView: View {
    let message: String
    let isWarning: Bool

    var body: some View {
        Text(message)
            .font(.caption.weight(.medium))
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                (isWarning ? OrbitTheme.reviewAmber : OrbitTheme.safeGreen).opacity(0.14),
                in: RoundedRectangle(cornerRadius: 10)
            )
    }
}
