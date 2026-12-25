import Foundation

/// Nombres para personas de los servicios internos de Apple, como «appstoreagent».
/// Los que no están aquí y no se entienden salen simplemente como «macOS».
enum AppleServiceNames {
    private static let products: [String: String] = [
        "appstoreagent": "App Store", "appstorecomponentsd": "App Store", "storekitagent": "App Store",
        "assistantd": "Siri", "sirittsd": "Siri", "parsecd": "Siri",
        "amplibraryagent": "Apple Music", "itunescloud": "Apple Music", "itunescloudd": "Apple Music",
        "icloudnotificationagent": "iCloud", "itunes": "iTunes",
        "gamed": "Game Center", "homed": "HomeKit", "homekit": "HomeKit", "passd": "Apple Pay",
        "videoconference": "FaceTime"
    ]

    /// Finales de nombres de procesos y componentes, que no le dicen nada a nadie.
    private static let technicalEndings = ["Agent", "Kit", "Core", "UI"]

    static func name(forSegment segment: String) -> String? {
        let key = segment.lowercased()
        return key == "helpd" ? String(localized: "Ayuda de macOS") : products[key]
    }

    static func isTechnical(_ name: String) -> Bool {
        !name.contains(" ") && (technicalEndings.contains(where: name.hasSuffix) || !name.contains(where: \.isUppercase))
    }
}
