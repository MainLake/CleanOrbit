import OrbitDomain
import SwiftUI

/// Fila individual de aplicación instalada con su icono real de macOS y desglose de residuos ocultos.
public struct InstalledAppRowView: View {
    private let app: InstalledAppRecord
    private let onCloseApp: () -> Void
    private let onRequestUninstall: () -> Void

    public init(
        app: InstalledAppRecord,
        onCloseApp: @escaping () -> Void,
        onRequestUninstall: @escaping () -> Void
    ) {
        self.app = app
        self.onCloseApp = onCloseApp
        self.onRequestUninstall = onRequestUninstall
    }

    public var body: some View {
        HStack(spacing: 14) {
            AppIconBadgeView(fileURL: app.bundleURL, fallbackSymbol: "app.badge.checkmark", size: 38)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(app.displayName)
                        .font(.subheadline.weight(.semibold))
                    if let version = app.version {
                        Text("v\(version)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if app.isCurrentlyRunning {
                        Text("Abierta")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(OrbitTheme.reviewAmber.opacity(0.16), in: Capsule())
                            .foregroundStyle(OrbitTheme.reviewAmber)
                    }
                }
                Text("App: \(OrbitByteFormatter.string(fromBytes: app.appBundleBytes)) · Datos ocultos en Library: \(OrbitByteFormatter.string(fromBytes: app.supportBytes)) (\(app.supportURLs.count) rutas)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes))
                .font(.system(.callout, design: .rounded, weight: .bold))

            if app.isSystemOrProtected {
                SafetyBadgeView(level: .protected)
            } else if app.isCurrentlyRunning {
                Button("Cerrar app", action: onCloseApp)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Button("Desinstalar limpia", action: onRequestUninstall)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(14)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
