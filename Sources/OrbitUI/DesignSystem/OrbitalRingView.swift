import OrbitDomain
import SwiftUI

/// Anillo orbital central que da personalidad visual a CleanOrbit y comunica estado de un vistazo.
public struct OrbitalRingView: View {
    public enum VisualState: Equatable {
        case idle
        case scanning(progress: Double, liveBytes: Int64)
        case ready(selectedBytes: Int64, totalBytes: Int64)
        case cleaned(freedBytes: Int64, wasDryRun: Bool)
    }

    private let state: VisualState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var orbitAngle: Double = 0

    public init(state: VisualState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            // Halo exterior sutil
            Circle()
                .stroke(Color.primary.opacity(0.06), lineWidth: 16)

            // Pista orbital decorativa
            Circle()
                .stroke(
                    style: StrokeStyle(lineWidth: 1.5, dash: [4, 7])
                )
                .foregroundStyle(OrbitTheme.accentCyan.opacity(0.30))
                .padding(-14)

            // Arco principal reactivo
            Circle()
                .trim(from: 0, to: ringTrim)
                .stroke(
                    ringGradient,
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.55), value: ringTrim)

            // Satélite en órbita durante el escaneo
            if case .scanning = state {
                GeometryReader { proxy in
                    let radius = min(proxy.size.width, proxy.size.height) / 2 + 14
                    Circle()
                        .fill(OrbitTheme.accentCyan)
                        .frame(width: 9, height: 9)
                        .shadow(color: OrbitTheme.accentCyan.opacity(0.8), radius: 6)
                        .position(
                            x: proxy.size.width / 2 + cos(orbitAngle * .pi / 180) * radius,
                            y: proxy.size.height / 2 + sin(orbitAngle * .pi / 180) * radius
                        )
                }
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.linear(duration: 3.0).repeatForever(autoreverses: false)) {
                        orbitAngle = 360
                    }
                }
            }

            // Contenido central en lenguaje claro
            centerLabel
                .padding(.horizontal, 18)
        }
        .frame(width: 196, height: 196)
        .accessibilityElement(children: .combine)
    }

    private var ringTrim: CGFloat {
        switch state {
        case .idle:
            return 0.18
        case .scanning(let progress, _):
            return max(0.12, min(1.0, progress))
        case .ready(let selected, let total):
            guard total > 0 else { return 1.0 }
            return max(0.08, min(1.0, CGFloat(selected) / CGFloat(total)))
        case .cleaned:
            return 1.0
        }
    }

    private var ringGradient: LinearGradient {
        switch state {
        case .cleaned:
            return LinearGradient(
                colors: [OrbitTheme.safeGreen, OrbitTheme.accentCyan],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        default:
            return OrbitTheme.orbitGradient
        }
    }

    @ViewBuilder
    private var centerLabel: some View {
        switch state {
        case .idle:
            VStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(OrbitTheme.accentCyan)
                Text("Todo listo")
                    .font(.system(.headline, design: .rounded))
                Text("Analiza para empezar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .scanning(_, let liveBytes):
            VStack(spacing: 4) {
                Text(OrbitByteFormatter.string(fromBytes: liveBytes))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("encontrados")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(OrbitTheme.accentCyan)
            }

        case .ready(let selectedBytes, let totalBytes):
            VStack(spacing: 3) {
                if totalBytes == 0 {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title)
                        .foregroundStyle(OrbitTheme.safeGreen)
                    Text("Todo limpio")
                        .font(.system(.headline, design: .rounded))
                } else {
                    Text(OrbitByteFormatter.string(fromBytes: selectedBytes > 0 ? selectedBytes : totalBytes))
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text(selectedBytes > 0 ? "listos para limpiar" : "por revisar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        case .cleaned(let freedBytes, let wasDryRun):
            VStack(spacing: 4) {
                Image(systemName: wasDryRun ? "eye.circle.fill" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(OrbitTheme.safeGreen)
                Text(OrbitByteFormatter.string(fromBytes: freedBytes))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(wasDryRun ? "simulados" : "limpiados")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
