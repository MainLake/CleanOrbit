import Foundation
import OrbitDomain

/// Regla (Deep Clean): datos de simuladores que Xcode ya no puede abrir porque se quitó su versión de iOS.
/// Solo ofrece la carpeta `data`; la ficha del simulador se conserva para no dejar a Xcode con un registro roto.
public struct UnavailableSimulatorsRule: ScannerRule, Sendable {
    public let id = "orbit.rule.unavailable_simulators"
    public let displayName = String(localized: "Simuladores que Xcode ya no puede usar")
    public let category: CleanupCategory = .developerTools
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private let findUnavailable: @Sendable () -> [UnavailableSimulator]

    public init(findUnavailable: @escaping @Sendable () -> [UnavailableSimulator] = SimulatorInventory.unavailable) {
        self.findUnavailable = findUnavailable
    }

    public func scan(context: ScanContext) async -> [CleanupItem] {
        let devices = context.homeDirectory
            .appendingPathComponent("Library/Developer/CoreSimulator/Devices", isDirectory: true)
        guard FileManager.default.fileExists(atPath: devices.path) else { return [] }

        return findUnavailable().compactMap { simulator in
            let dataURL = devices.appendingPathComponent("\(simulator.id.uuidString)/data", isDirectory: true)
            let footprint = APFSFileScanner.measureFootprint(at: dataURL)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { return nil }

            return CleanupItem(
                ruleID: id,
                title: String(localized: "Simulador sin uso: \(simulator.name) (\(simulator.systemVersion))"),
                humanExplanation: String(localized: "Xcode no puede abrirlo porque falta \(simulator.systemVersion). Sus datos siguen en tu Mac."),
                consequenceNote: String(localized: "Se borran las apps y los datos que instalaste en él. No afecta a tus proyectos ni a otros simuladores."),
                url: dataURL,
                allocatedBytes: footprint.allocatedBytes,
                fileCount: footprint.fileCount,
                category: category,
                safetyLevel: .reviewRequired
            )
        }
    }
}
