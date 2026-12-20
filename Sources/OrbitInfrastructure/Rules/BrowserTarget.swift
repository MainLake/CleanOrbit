import Foundation

/// Dónde guarda cada navegador su caché.
struct BrowserTarget: Sendable {
    let name: String
    let bundleID: String
    let cachePaths: [String]
    let chromiumUserDataPath: String?

    static let all: [BrowserTarget] = [
        BrowserTarget(
            name: "Safari",
            bundleID: "com.apple.Safari",
            cachePaths: [
                "Library/Caches/com.apple.Safari",
                // Safari actual: solo la caché web. El resto del contenedor guarda historial, cookies y datos de sitios.
                "Library/Containers/com.apple.Safari/Data/Library/Caches/com.apple.Safari/WebKitCache"
            ],
            chromiumUserDataPath: nil
        ),
        BrowserTarget(
            name: "Google Chrome",
            bundleID: "com.google.Chrome",
            cachePaths: ["Library/Caches/Google/Chrome"],
            chromiumUserDataPath: "Library/Application Support/Google/Chrome"
        ),
        BrowserTarget(
            name: "Arc",
            bundleID: "company.thebrowser.Browser",
            cachePaths: ["Library/Caches/Arc"],
            chromiumUserDataPath: "Library/Application Support/Arc/User Data"
        ),
        BrowserTarget(
            name: "Brave",
            bundleID: "com.brave.Browser",
            cachePaths: ["Library/Caches/BraveSoftware/Brave-Browser"],
            chromiumUserDataPath: "Library/Application Support/BraveSoftware/Brave-Browser"
        ),
        BrowserTarget(
            name: "Microsoft Edge",
            bundleID: "com.microsoft.edgemac",
            cachePaths: ["Library/Caches/Microsoft Edge"],
            chromiumUserDataPath: "Library/Application Support/Microsoft Edge"
        ),
        BrowserTarget(
            name: "ego lite",
            bundleID: "com.citrolabs.ego.lite",
            cachePaths: ["Library/Caches/Citro Labs/ego lite"],
            chromiumUserDataPath: "Library/Application Support/Citro Labs/ego lite"
        ),
        BrowserTarget(
            name: "Firefox",
            bundleID: "org.mozilla.firefox",
            cachePaths: ["Library/Caches/Firefox/Profiles"],
            chromiumUserDataPath: nil
        )
    ]
}
