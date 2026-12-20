import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Programas de terminal")
struct TerminalToolScannerTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    private func write(_ path: String, _ text: String = "x") throws {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func writeAgent(_ label: String, program: String) throws {
        try write("Library/LaunchAgents/\(label).plist", "")
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["Label": label, "ProgramArguments": [program, "run"]], format: .xml, options: 0
        )
        try data.write(to: home.appendingPathComponent("Library/LaunchAgents/\(label).plist"))
    }

    private func scan(running: [String] = [], loaded: Set<String> = []) async -> [TerminalTool] {
        await MacTerminalToolScanner(
            homeDirectory: home, safetyValidator: SystemPathGuard(homeDirectory: home),
            runningCommands: { running }, isAgentLoaded: { loaded.contains($0) }
        ).scan()
    }

    @Test("Reúne la carpeta, los comandos, el arranque y la mención en la terminal")
    func gathersPieces() async throws {
        defer { try? fm.removeItem(at: home) }
        try write(".tool/bin/tool")
        try write(".local/bin/tool", "#!/bin/sh\nexec \"$HOME/.tool/bin/tool\" \"$@\"\n")
        try fm.createSymbolicLink(
            at: home.appendingPathComponent(".local/bin/tool-link"), withDestinationURL: home.appendingPathComponent(".tool/bin/tool")
        )
        try writeAgent("dev.tool", program: home.appendingPathComponent(".tool/bin/tool").path)
        try write(".zprofile", "# otra cosa\nexport PATH=\"$HOME/.tool/bin:$PATH\"\n")

        let tool = try #require(await scan(loaded: ["dev.tool"]).first)
        #expect(tool.name == "tool")
        #expect(tool.commandURLs.map(\.lastPathComponent) == ["tool", "tool-link"])
        #expect(tool.startupAgents.map(\.label) == ["dev.tool"])
        #expect(tool.shellMentions == [.init(fileName: ".zprofile", line: 2)])
        #expect(tool.isRunning)
    }

    @Test("No ofrece carpetas sin prueba, compartidas, con claves ni de una app")
    func ignoresUnprovenFolders() async throws {
        defer { try? fm.removeItem(at: home) }
        for path in [".solo/a", ".cargo/bin/a", ".ssh/a", ".toolbox/a", ".dos/a", ".tres/a", ".conapp/X.app/Contents/a"] { try write(path) }
        try write(".local/bin/cargo", "#!/bin/sh\n$HOME/.cargo/bin/a\n")
        try write(".local/bin/ssh", "#!/bin/sh\n$HOME/.ssh/a\n")
        try write(".local/bin/prefijo", "#!/bin/sh\n$HOME/.tool/a\n")
        try write(".local/bin/ambiguo", "#!/bin/sh\n$HOME/.dos/a $HOME/.tres/a\n")
        try write(".local/bin/datos", "$HOME/.solo/a")
        try fm.createSymbolicLink(
            at: home.appendingPathComponent(".local/bin/app"),
            withDestinationURL: home.appendingPathComponent(".conapp/X.app/Contents/a")
        )
        #expect(await scan().isEmpty)
    }

    @Test("Detecta un programa abierto sin arranque automático")
    func detectsRunningProcess() async throws {
        defer { try? fm.removeItem(at: home) }
        try write(".tool/run")
        try write(".local/bin/tool", "#!/bin/sh\n~/.tool/run\n")
        let command = "/usr/bin/python3 " + home.appendingPathComponent(".tool/run/main.py").path
        #expect(await scan(running: [command]).first?.isRunning == true)
        let mention = "/bin/zsh -c sleep 5; echo hola; ls " + home.appendingPathComponent(".tool/run").path
        #expect(await scan(running: [mention]).first?.isRunning == false)
        #expect(await scan(running: ["/usr/bin/python3 /otro/.tool/run"]).first?.isRunning == false)
    }

    @Test("Solo se pueden quitar comandos y arranques sueltos")
    func linkRemovalIsNarrow() {
        let pathGuard = SystemPathGuard(homeDirectory: home)
        func allowed(_ path: String) -> Bool {
            pathGuard.validateToolLinkRemoval(of: home.appendingPathComponent(path)).isAllowed
        }
        #expect(allowed(".local/bin/tool"))
        #expect(allowed("Library/LaunchAgents/dev.tool.plist"))
        for path in [".local/bin", ".local/bin/a/b", "Library/LaunchAgents", "Library/LaunchAgents/com.apple.x.plist",
                     "Library/LaunchAgents/a.txt", "Documents/a", ".zshrc"] {
            #expect(!allowed(path), "\(path)")
        }
        #expect(!pathGuard.validateToolLinkRemoval(of: URL(fileURLWithPath: "/Library/LaunchAgents/a.plist")).isAllowed)
    }

    @Test("El inventario de procesos ve el propio proceso")
    func listsProcesses() {
        #expect(!ProcessInventory.runningCommands().isEmpty)
    }
}
