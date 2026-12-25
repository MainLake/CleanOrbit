import OrbitDomain
import SwiftUI

/// Fila individual de aplicación instalada con su icono real de macOS y desglose de residuos ocultos.
public struct InstalledAppRowView: View {
    private let app: InstalledAppRecord
    /// Dónde está, si hay otra app con el mismo nombre.
    private let folder: String?
    private let onCloseApp: () -> Void
    private let onRequestUninstall: () -> Void

    public init(
        app: InstalledAppRecord,
        folder: String? = nil,
        onCloseApp: @escaping () -> Void,
        onRequestUninstall: @escaping () -> Void
    ) {
        self.app = app
        self.folder = folder
        self.onCloseApp = onCloseApp
        self.onRequestUninstall = onRequestUninstall
    }

    private var breakdown: String {
        let appSize = OrbitByteFormatter.string(fromBytes: app.appBundleBytes)
        guard !app.supportURLs.isEmpty else { return String(localized: "Aplicación: \(appSize)") }
        return String(localized: "Aplicación: \(appSize) · Sus datos: \(OrbitByteFormatter.string(fromBytes: app.supportBytes))")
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
                Text(breakdown)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let folder {
                    Label { Text(verbatim: folder) } icon: { Image(systemName: "folder") }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            Text(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes))
                .font(.system(.callout, design: .rounded, weight: .bold))

            if app.isSystemOrProtected {
                SafetyBadgeView(level: .protected)
            } else if app.isCurrentlyRunning {
                Button("Cerrar app", action: onCloseApp)
                    .help("Ciérrala para poder desinstalarla")
                    .accessibilityLabel("Cerrar \(app.displayName)")
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Button("Desinstalar…", action: onRequestUninstall)
                    .accessibilityLabel("Desinstalar \(app.displayName)")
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
