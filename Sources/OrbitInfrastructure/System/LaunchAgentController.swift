import Darwin
import Foundation
import OrbitDomain

/// Arranques de la sesión del usuario, a través de `launchctl`.
public struct LaunchAgentController: StartupAgentController, Sendable {
    private static let launchctl = "/bin/launchctl"
    private static var domain: String { "gui/\(getuid())" }

    public init() {}

    @Sendable
    public static func isLoaded(label: String) -> Bool {
        CommandRunner.run(launchctl, ["print", "\(domain)/\(label)"])?.status == 0
    }

    public func stop(_ agent: TerminalTool.StartupAgent) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            _ = CommandRunner.run(Self.launchctl, ["bootout", "\(Self.domain)/\(agent.label)"])
            // macOS da 20 segundos a un programa para cerrarse antes de forzarlo.
            for _ in 0..<80 {
                if !Self.isLoaded(label: agent.label) { return true }
                try? await Task.sleep(for: .milliseconds(300))
            }
            return false
        }.value
    }

    public func start(_ agent: TerminalTool.StartupAgent) async {
        await Task.detached(priority: .userInitiated) {
            _ = CommandRunner.run(Self.launchctl, ["bootstrap", Self.domain, agent.url.path])
        }.value
    }
}
