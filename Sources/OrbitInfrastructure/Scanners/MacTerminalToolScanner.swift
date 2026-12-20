import Foundation
import OrbitDomain

/// Reúne cada carpeta oculta con los comandos y arranques que apuntan a ella. Sin esa prueba, no la ofrece.
public struct MacTerminalToolScanner: TerminalToolScanner, Sendable {
    private let homeDirectory: URL
    private let safetyValidator: any PathSafetyValidator
    private let runningCommands: @Sendable () -> [String]
    private let isAgentLoaded: @Sendable (String) -> Bool

    /// Las usan muchos programas a la vez: quitarlas rompería otros.
    private static let sharedFolders: Set<String> = [
        ".npm", ".cache", ".venvs", ".virtualenvs", ".cargo", ".rustup", ".nvm", ".pyenv", ".rbenv", ".asdf",
        ".sdkman", ".volta", ".bun", ".deno", ".docker", ".oh-my-zsh", "uv", "pipx", "mise", "fnm", "pnpm"
    ]

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        safetyValidator: any PathSafetyValidator,
        runningCommands: @escaping @Sendable () -> [String] = ProcessInventory.runningCommands,
        isAgentLoaded: @escaping @Sendable (String) -> Bool = LaunchAgentController.isLoaded
    ) {
        self.homeDirectory = homeDirectory
        self.safetyValidator = safetyValidator
        self.runningCommands = runningCommands
        self.isAgentLoaded = isAgentLoaded
    }

    public func scan() async -> [TerminalTool] {
        await Task.detached(priority: .userInitiated) {
            let commands = runningCommands()
            return tools(runningCommands: commands).sorted { $0.folderBytes > $1.folderBytes }
        }.value
    }

    public func inspect(folder: URL) async -> TerminalTool? {
        await Task.detached(priority: .userInitiated) {
            tools(runningCommands: runningCommands(), only: folder).first
        }.value
    }

    public func isRunning(folder: URL) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            Self.isUsed(folder, by: runningCommands(), reader: ToolReferenceReader(homeDirectory: homeDirectory))
        }.value
    }

    private func tools(runningCommands: [String], only: URL? = nil) -> [TerminalTool] {
        let reader = ToolReferenceReader(homeDirectory: homeDirectory)
        let candidates = candidateFolders()
        var commands: [URL: [URL]] = [:]
        var agents: [URL: [TerminalTool.StartupAgent]] = [:]

        /// Solo cuenta si apunta a una única carpeta.
        func owner(of text: String) -> URL? {
            let owners = candidates.filter { reader.mentions($0, in: text) }
            return owners.count == 1 ? owners.first : nil
        }
        for folder in ToolReferenceReader.commandFolders {
            for url in ToolReferenceReader.children(of: homeDirectory.appendingPathComponent(folder, isDirectory: true)) {
                if let text = reader.commandReference(at: url), let folder = owner(of: text) {
                    commands[folder, default: []].append(url)
                }
            }
        }
        for url in ToolReferenceReader.children(
            of: homeDirectory.appendingPathComponent(ToolReferenceReader.agentsFolder, isDirectory: true)
        ) {
            if let agent = reader.agentReference(at: url), let folder = owner(of: agent.text) {
                agents[folder, default: []].append(
                    .init(label: agent.label, url: url, isLoaded: isAgentLoaded(agent.label))
                )
            }
        }

        let wanted = only?.standardizedFileURL.path
        return candidates.compactMap { folder in
            if let wanted, folder.standardizedFileURL.path != wanted { return nil }
            let ownCommands = commands[folder] ?? []
            let ownAgents = agents[folder] ?? []
            guard !ownCommands.isEmpty || !ownAgents.isEmpty else { return nil }
            let name = folder.lastPathComponent
            return TerminalTool(
                name: name.hasPrefix(".") ? String(name.dropFirst()) : name,
                folderURL: folder,
                folderBytes: APFSFileScanner.measureFootprint(at: folder).allocatedBytes,
                commandURLs: ownCommands.sorted { $0.path < $1.path },
                startupAgents: ownAgents,
                shellMentions: reader.shellMentions(of: folder).map { .init(fileName: $0.file, line: $0.line) },
                isRunning: ownAgents.contains(where: \.isLoaded) || Self.isUsed(folder, by: runningCommands, reader: reader)
            )
        }
    }

    private func candidateFolders() -> [URL] {
        let share = homeDirectory.appendingPathComponent(".local/share", isDirectory: true)
        let hidden = ToolReferenceReader.children(of: homeDirectory).filter { $0.lastPathComponent.hasPrefix(".") }
        return (hidden + ToolReferenceReader.children(of: share)).filter { url in
            !Self.sharedFolders.contains(url.lastPathComponent)
                && (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                && safetyValidator.manualRemoval(of: url) == .toolData
        }
    }

    private static func isUsed(_ folder: URL, by commands: [String], reader: ToolReferenceReader) -> Bool {
        commands.contains { reader.isExecuted(folder, by: $0) }
    }
}
