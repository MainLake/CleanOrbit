import Foundation

/// Programa instalado por terminal: una carpeta oculta más los comandos y arranques que apuntan a ella.
public struct TerminalTool: Identifiable, Sendable, Equatable {
    /// Archivo de ~/Library/LaunchAgents que abre el programa al iniciar sesión.
    public struct StartupAgent: Sendable, Equatable {
        public let label: String
        public let url: URL
        public let isLoaded: Bool

        public init(label: String, url: URL, isLoaded: Bool) {
            self.label = label
            self.url = url
            self.isLoaded = isLoaded
        }
    }

    /// Línea de configuración de la terminal que menciona el programa. Solo se informa: la quita el usuario.
    public struct ShellMention: Sendable, Equatable {
        public let fileName: String
        public let line: Int

        public init(fileName: String, line: Int) {
            self.fileName = fileName
            self.line = line
        }
    }

    public var id: URL { folderURL }
    public let name: String
    public let folderURL: URL
    public let folderBytes: Int64
    public let commandURLs: [URL]
    public let startupAgents: [StartupAgent]
    public let shellMentions: [ShellMention]
    public let isRunning: Bool

    public init(
        name: String, folderURL: URL, folderBytes: Int64, commandURLs: [URL] = [],
        startupAgents: [StartupAgent] = [], shellMentions: [ShellMention] = [], isRunning: Bool = false
    ) {
        self.name = name
        self.folderURL = folderURL
        self.folderBytes = folderBytes
        self.commandURLs = commandURLs
        self.startupAgents = startupAgents
        self.shellMentions = shellMentions
        self.isRunning = isRunning
    }
}
