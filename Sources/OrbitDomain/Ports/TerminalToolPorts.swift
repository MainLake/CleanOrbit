import Foundation

/// Busca programas de terminal. Solo los ofrece si un comando o un arranque demuestra a quién pertenece la carpeta.
public protocol TerminalToolScanner: Sendable {
    func scan() async -> [TerminalTool]
    /// Vuelve a comprobar un programa justo antes de desinstalarlo.
    func inspect(folder: URL) async -> TerminalTool?
    func isRunning(folder: URL) async -> Bool
}

/// Detiene y vuelve a poner en marcha lo que arranca al iniciar sesión.
public protocol StartupAgentController: Sendable {
    /// Devuelve `true` si ya no está en marcha.
    func stop(_ agent: TerminalTool.StartupAgent) async -> Bool
    func start(_ agent: TerminalTool.StartupAgent) async
}
