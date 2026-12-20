import Foundation

/// Traduce identificadores técnicos (bundle IDs y nombres internos de carpetas) a nombres amigables para humanos.
public enum FriendlyAppNameResolver {
    private static let knownIdentifiers: [String: String] = [
        "com.spotify.client": "Spotify",
        "com.google.Chrome": "Google Chrome",
        "company.thebrowser.Browser": "Arc Browser",
        "com.brave.Browser": "Brave",
        "com.microsoft.edgemac": "Microsoft Edge",
        "org.mozilla.firefox": "Firefox",
        "com.apple.Safari": "Safari",
        "com.apple.dt.Xcode": "Xcode",
        "com.microsoft.VSCode": "Visual Studio Code",
        "com.todesktop.230313mzl4w4u92": "Cursor",
        "com.tinyspeck.slackmacgap": "Slack",
        "com.hnc.Discord": "Discord",
        "us.zoom.xos": "Zoom",
        "notion.id": "Notion",
        "com.figma.Desktop": "Figma",
        "com.openai.chat": "ChatGPT",
        "com.anthropic.claudefordesktop": "Claude",
        "com.docker.docker": "Docker Desktop",
        "com.raycast.macos": "Raycast",
        "com.linear": "Linear",
        "com.apple.Music": "Apple Music",
        "com.apple.TV": "Apple TV",
        "com.apple.podcasts": "Apple Podcasts"
    ]

    /// Carpetas de Application Support que no usan el bundle ID de su app (claves en minúsculas).
    private static let bundleIDsByFolderName: [String: String] = [
        "slack": "com.tinyspeck.slackmacgap",
        "code": "com.microsoft.VSCode",
        "cursor": "com.todesktop.230313mzl4w4u92",
        "discord": "com.hnc.Discord",
        "spotify": "com.spotify.client",
        "notion": "notion.id",
        "figma": "com.figma.Desktop",
        "claude": "com.anthropic.claudefordesktop",
        "zoom.us": "us.zoom.xos"
    ]

    public static func friendlyName(forFolderName rawName: String) -> (name: String, bundleID: String?) {
        if let bundleID = bundleIDsByFolderName[rawName.lowercased()], let known = knownIdentifiers[bundleID] {
            return (known, bundleID)
        }
        if let known = knownIdentifiers[rawName] {
            return (known, rawName)
        }

        // Si parece un bundle identifier (ej. com.fabricante.MiAplicacion)
        let parts = rawName.split(separator: ".").map(String.init)
        if parts.count >= 3,
           ["com", "org", "io", "net", "app", "dev", "me", "co", "us"].contains(parts[0].lowercased()) {
            let lastSegment = parts.last ?? rawName
            let cleaned = humanizeCamelCase(lastSegment)
            if parts[1].lowercased() == "apple" {
                return ("macOS (\(cleaned))", rawName)
            }
            return (cleaned, rawName)
        }

        return (humanizeCamelCase(rawName), nil)
    }

    private static func humanizeCamelCase(_ text: String) -> String {
        let replaced = text
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")

        guard !replaced.isEmpty else { return text }

        var result = ""
        var previousWasLower = false
        for char in replaced {
            if char.isUppercase && previousWasLower {
                result.append(" ")
            }
            result.append(char)
            previousWasLower = char.isLowercase
        }
        return result.prefix(1).uppercased() + result.dropFirst()
    }
}
