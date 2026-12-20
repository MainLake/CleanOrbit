import AppKit
import OrbitDomain
import SwiftUI

/// Paleta, gradientes y utilidades visuales con identidad "Orbit".
public enum OrbitTheme {
    /// Los tonos claros no se leen sobre fondo claro: cada color tiene su versión para cada modo.
    public static let accentCyan = adaptive(light: (0.00, 0.44, 0.68), dark: (0.16, 0.72, 0.96))
    public static let accentIndigo = Color(red: 0.36, green: 0.38, blue: 0.95)
    public static let safeGreen = adaptive(light: (0.04, 0.47, 0.31), dark: (0.20, 0.80, 0.56))
    public static let reviewAmber = adaptive(light: (0.62, 0.35, 0.00), dark: (0.98, 0.70, 0.24))
    /// Fondo del botón de limpiar, legible con texto blanco en ambos modos.
    public static let cleanAction = Color(red: 0.04, green: 0.47, blue: 0.31)
    private static let brandCyan = Color(red: 0.16, green: 0.72, blue: 0.96)
    public static let protectedSlate = Color.secondary

    public static var orbitGradient: LinearGradient {
        LinearGradient(
            colors: [brandCyan, accentIndigo],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private typealias RGB = (red: Double, green: Double, blue: Double)

    private static func adaptive(light: RGB, dark: RGB) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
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

            VStack(alignment: .leading, spacing: 2) {
                Text("de \(OrbitByteFormatter.string(fromBytes: overview.totalCapacityBytes)) en total")
                    .foregroundStyle(.secondary)
                if overview.purgeableBytes > 512_000_000 {
                    Text("macOS puede liberar \(OrbitByteFormatter.string(fromBytes: overview.purgeableBytes)) más")
                        .foregroundStyle(OrbitTheme.accentCyan)
                        .help("Son cachés del sistema e instantáneas locales. macOS las borra cuando falta espacio.")
                }
            }
            .font(.caption2)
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

    /// Abre otra copia y cierra esta: macOS solo aplica algunos permisos al volver a abrir la app.
    public static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        Task {
            guard (try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)) != nil else { return }
            NSApplication.shared.terminate(nil)
        }
    }

    public static func openFullDiskAccessSettings() {
        if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(settingsURL)
        }
    }
}
