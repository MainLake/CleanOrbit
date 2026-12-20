import Foundation

/// Consulta qué app instalada tiene un identificador. En las pruebas se sustituye por un cierre.
public struct InstalledAppLookup: Sendable {
    public struct App: Sendable, Equatable {
        public let name: String
        public let bundleID: String

        public init(name: String, bundleID: String) {
            self.name = name
            self.bundleID = bundleID
        }
    }

    public let find: @Sendable (String) -> App?

    public init(find: @escaping @Sendable (String) -> App?) {
        self.find = find
    }

    /// Pregunta a macOS. Lee el disco: no debe usarse desde el `MainActor`.
    public static let system = InstalledAppLookup { InstalledAppLocator.installedApp(bundleID: $0) }
}
