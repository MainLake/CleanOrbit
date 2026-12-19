import AppKit
import SwiftUI

/// Muestra el icono nativo real de macOS de una aplicación o archivo para reconocimiento instantáneo.
public struct AppIconBadgeView: View {
    private let bundleIdentifier: String?
    private let fileURL: URL?
    private let fallbackSymbol: String
    private let size: CGFloat

    public init(
        bundleIdentifier: String? = nil,
        fileURL: URL? = nil,
        fallbackSymbol: String = "app.fill",
        size: CGFloat = 32
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.fileURL = fileURL
        self.fallbackSymbol = fallbackSymbol
        self.size = size
    }

    public var body: some View {
        if let nsImage = resolveNativeIcon() {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .frame(width: size, height: size)
                .background(OrbitTheme.orbitGradient.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.26))
                .foregroundStyle(OrbitTheme.accentCyan)
        }
    }

    private func resolveNativeIcon() -> NSImage? {
        if let bundleIdentifier,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: appURL.path)
        }
        if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            return NSWorkspace.shared.icon(forFile: fileURL.path)
        }
        return nil
    }
}
