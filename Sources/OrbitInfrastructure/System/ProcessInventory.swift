import Darwin
import Foundation

/// Procesos abiertos que usan un programa guardado en una carpeta.
public enum ProcessInventory {
    /// Rutas de los ejecutables y órdenes completas de los procesos del usuario.
    @Sendable
    public static func runningCommands() -> [String] {
        executablePaths() + commandLines()
    }

    /// Un enlace puede ocultar dónde está el programa: aquí el sistema da la ruta real.
    private static func executablePaths() -> [String] {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        var pids = [pid_t](repeating: 0, count: max(capacity, 64))
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        return pids.prefix(max(0, count)).compactMap { pid in
            var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
            let length = Int(proc_pidpath(pid, &buffer, UInt32(buffer.count)))
            return length > 0 ? String(decoding: buffer.prefix(length), as: UTF8.self) : nil
        }
    }

    /// Detecta también los scripts que abre un intérprete instalado en otra carpeta.
    private static func commandLines() -> [String] {
        guard let result = CommandRunner.run("/bin/ps", ["-xww", "-o", "command="]) else { return [] }
        return String(decoding: result.output, as: UTF8.self).split(separator: "\n").map(String.init)
    }
}
