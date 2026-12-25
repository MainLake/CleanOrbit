import Foundation

/// Versión publicada en la página del proyecto.
public struct AppRelease: Equatable, Sendable {
    public let tag: String
    public let pageURL: URL
    public let isDraft: Bool
    /// Marcada como versión de prueba en la página del proyecto.
    public let isPreRelease: Bool

    public init(tag: String, pageURL: URL, isDraft: Bool, isPreRelease: Bool = false) {
        self.tag = tag
        self.pageURL = pageURL
        self.isDraft = isDraft
        self.isPreRelease = isPreRelease
    }
}

/// Versión más nueva que la instalada.
public struct AvailableUpdate: Equatable, Sendable {
    public let version: AppVersion
    public let pageURL: URL

    public init(version: AppVersion, pageURL: URL) {
        self.version = version
        self.pageURL = pageURL
    }
}
