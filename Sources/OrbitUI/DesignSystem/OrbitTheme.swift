import AppKit
import OrbitDomain
import SwiftUI

/// Paleta, gradientes y utilidades visuales con identidad "Orbit".
public enum OrbitTheme {
    public static let accentCyan = Color(red: 0.16, green: 0.72, blue: 0.96)
    public static let accentIndigo = Color(red: 0.36, green: 0.38, blue: 0.95)
    public static let safeGreen = Color(red: 0.15, green: 0.76, blue: 0.52)
    public static let reviewAmber = Color(red: 0.96, green: 0.64, blue: 0.14)
    public static let protectedSlate = Color.secondary

    public static var orbitGradient: LinearGradient {
        LinearGradient(
            colors: [accentCyan, accentIndigo],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func color(for safety: SafetyLevel) -> Color {
        switch safety {
        case .safeAuto:
            return safeGreen
        case .reviewRequired:
            return reviewAmber
        case .protected:
            return protectedSlate
        }
    }
}

/// Etiqueta visual del semáforo de seguridad comprensible de un vistazo.
public struct SafetyBadgeView: View {
    private let level: SafetyLevel

    public init(level: SafetyLevel) {
        self.level = level
    }

    public var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(OrbitTheme.color(for: level))
                .frame(width: 7, height: 7)
            Text(level.humanBadgeTitle)
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(OrbitTheme.color(for: level).opacity(0.13), in: Capsule())
        .foregroundStyle(OrbitTheme.color(for: level))
        .help(level.humanSafetyPromise)
    }
}

/// Tarjeta compacta de estado real del disco APFS (destaca espacio purgable oculto en discos de 256 GB).
public struct DiskOverviewCardView: View {
    private let overview: DiskOverview

    public init(overview: DiskOverview) {
        self.overview = overview
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(overview.volumeName, systemImage: "internaldrive.fill")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("\(OrbitByteFormatter.string(fromBytes: overview.availableBytes)) libres")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(overview.availableBytes < 25_000_000_000 ? OrbitTheme.reviewAmber : OrbitTheme.safeGreen)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.10))
                    Capsule()
                        .fill(OrbitTheme.orbitGradient)
                        .frame(width: max(8, geo.size.width * overview.usedFraction))
                }
            }
            .frame(height: 7)

            HStack {
                Text("Total: \(OrbitByteFormatter.string(fromBytes: overview.totalCapacityBytes))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                if overview.purgeableBytes > 512_000_000 {
                    Text("+\(OrbitByteFormatter.string(fromBytes: overview.purgeableBytes)) purgables")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(OrbitTheme.accentCyan)
                        .help("macOS retiene este espacio en cachés del sistema o instantáneas locales y puede liberarlo cuando hace falta.")
                }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Integraciones seguras de escritorio (abrir en Finder y abrir Ajustes de Acceso Total al Disco).
@MainActor
public enum OrbitDesktopActions {
    public static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public static func openFullDiskAccessSettings() {
        if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(settingsURL)
        }
    }
}
