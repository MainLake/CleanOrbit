import Foundation

/// Simulador registrado cuya versión del sistema ya no está instalada.
public struct UnavailableSimulator: Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let systemVersion: String

    public init(id: UUID, name: String, systemVersion: String) {
        self.id = id
        self.name = name
        self.systemVersion = systemVersion
    }
}

/// Pregunta a Xcode qué simuladores no puede abrir. Ante cualquier duda devuelve una lista vacía.
public enum SimulatorInventory {
    private struct Listing: Decodable {
        struct Device: Decodable {
            let udid: String
            let name: String
            let state: String
            let isAvailable: Bool
        }
        let devices: [String: [Device]]
    }

    @Sendable
    public static func unavailable() -> [UnavailableSimulator] {
        // Se comprueba antes la ruta de Xcode: `xcrun` abriría un instalador en un Mac sin herramientas.
        guard let output = run("/usr/bin/xcode-select", ["-p"]) else { return [] }
        let developerPath = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let simctl = developerPath + "/usr/bin/simctl"
        guard FileManager.default.isExecutableFile(atPath: simctl),
              let listing = run(simctl, ["list", "devices", "unavailable", "-j"]) else { return [] }
        return parse(listing)
    }

    public static func parse(_ json: Data) -> [UnavailableSimulator] {
        guard let listing = try? JSONDecoder().decode(Listing.self, from: json) else { return [] }
        return listing.devices.flatMap { runtime, devices in
            devices.compactMap { device in
                guard !device.isAvailable, device.state == "Shutdown", let id = UUID(uuidString: device.udid) else {
                    return nil
                }
                return UnavailableSimulator(id: id, name: device.name, systemVersion: readableVersion(runtime))
            }
        }
        .sorted { $0.name < $1.name }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-27-2" → "iOS 27.2"
    private static func readableVersion(_ runtime: String) -> String {
        let parts = (runtime.split(separator: ".").last.map(String.init) ?? runtime).split(separator: "-")
        guard let system = parts.first, parts.count > 1 else { return runtime }
        return "\(system) \(parts.dropFirst().joined(separator: "."))"
    }

    /// El servicio de simuladores puede colgarse: `CommandRunner` limita la espera.
    private static func run(_ path: String, _ arguments: [String]) -> Data? {
        guard let result = CommandRunner.run(path, arguments), result.status == 0 else { return nil }
        return result.output
    }
}
