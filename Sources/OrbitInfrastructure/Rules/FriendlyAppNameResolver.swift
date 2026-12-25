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

    /// Marcas cuya escritura no se puede deducir de un identificador en minúsculas.
    private static let brandSpellings: [String: String] = [
        "openai": "OpenAI",
        "github": "GitHub",
        "gitlab": "GitLab",
        "jetbrains": "JetBrains",
        "whatsapp": "WhatsApp"
    ]

    /// Orden de preferencia: tabla fija, app instalada y, si no hay ninguna, el segmento con más sentido.
    /// Si encuentra la app, `bundleID` es el de esa app. Puede leer el disco: no debe llamarse desde el `MainActor`.
    public static func friendlyName(
        forFolderName rawName: String,
        installedApps: InstalledAppLookup = .system
    ) -> (name: String, bundleID: String?) {
        if let bundleID = bundleIDsByFolderName[rawName.lowercased()], let known = knownIdentifiers[bundleID] {
            return (known, bundleID)
        }
        if let known = knownIdentifiers[rawName] {
            return (known, rawName)
        }
        guard let identifier = AppIdentifier(rawName) else {
            return (plainFolderName(rawName), nil)
        }

        for (removedSegments, candidate) in identifier.candidates.enumerated() {
            if let known = knownIdentifiers[candidate] {
                return (known, candidate)
            }
            // Al quitar segmentos no se pregunta por «com.fabricante»: podría ser otra app de la misma empresa.
            let isSpecificEnough = removedSegments == 0 || identifier.segments.count - removedSegments >= 3
            if isSpecificEnough, let app = installedApps.find(candidate) {
                let isSystemProcess = identifier.isFromApple && AppleServiceNames.isTechnical(app.name)
                return (isSystemProcess ? "macOS" : app.name, app.bundleID)
            }
        }

        let segment = identifier.meaningfulSegment
        if identifier.isFromApple {
            if let service = AppleServiceNames.name(forSegment: segment) { return (service, rawName) }
            let isTechnical = AppleServiceNames.isTechnical(segment)
            return (isTechnical ? "macOS" : "macOS (\(humanizeCamelCase(segment)))", rawName)
        }
        return (brandSpellings[segment.lowercased()] ?? humanizeCamelCase(segment), rawName)
    }

    /// Una carpeta sin forma de identificador se deja como la escribió su autor: «GitHub Desktop»,
    /// «qBittorrent» o «ms-playwright». Solo se pone la mayúscula inicial a un nombre sencillo en minúsculas.
    private static func plainFolderName(_ rawName: String) -> String {
        let isWrittenOnPurpose = rawName.contains { $0 == " " || $0 == "-" || $0 == "_" || $0.isUppercase }
        return isWrittenOnPurpose ? rawName : rawName.prefix(1).uppercased() + rawName.dropFirst()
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
