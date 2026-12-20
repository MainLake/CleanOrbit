import Foundation

/// Ejecuta una herramienta del sistema con un tiempo máximo.
enum CommandRunner {
    struct Result {
        let status: Int32
        let output: Data
    }

    static func run(_ path: String, _ arguments: [String], timeout seconds: Double = 10) -> Result? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }

        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        return Result(status: process.terminationStatus, output: data)
    }
}
