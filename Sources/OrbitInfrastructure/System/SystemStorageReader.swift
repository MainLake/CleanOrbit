import Foundation
import OrbitDomain

/// Espacio de macOS y Xcode fuera de la carpeta del usuario.
enum SystemStorageReader {
    private static let minimumBytes: Int64 = 500_000_000

    static func insights() -> [StorageInsight] {
        let macOSBytes = ["/", "/System/Volumes/Preboot"].compactMap(VolumeUsage.usedBytes).reduce(0, +)
        let assets = URL(fileURLWithPath: "/System/Library/AssetsV2", isDirectory: true)
        let folders = (try? FileManager.default.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)) ?? []

        func assetBytes(_ matches: (String) -> Bool) -> Int64 {
            folders.filter { matches($0.lastPathComponent) }
                .reduce(0) { $0 + APFSFileScanner.measureFootprint(at: $1).allocatedBytes }
        }

        let all = [
            insight("macos", "macOS", String(localized: "El sistema y sus archivos de arranque. No se puede reducir."), macOSBytes),
            insight(
                "memory", String(localized: "Memoria virtual"),
                String(localized: "macOS la usa cuando falta memoria RAM. Suele bajar al reiniciar el Mac."),
                VolumeUsage.usedBytes(atMountPoint: "/System/Volumes/VM") ?? 0
            ),
            insight(
                "simulators", String(localized: "Simuladores de iOS instalados"),
                String(localized: "Si no pruebas apps en el simulador, quítalos en Xcode > Ajustes > Componentes."),
                assetBytes { $0.hasSuffix("SimulatorRuntime") }
            ),
            insight(
                "documentation", String(localized: "Documentación para programadores"),
                String(localized: "La descarga Xcode para consultarla sin conexión."),
                assetBytes { $0.hasSuffix("AppleDeveloperDocumentation") }
            ),
            insight(
                "intelligence", String(localized: "Siri, dictado e inteligencia de Apple"),
                String(localized: "Modelos que macOS descarga y administra por su cuenta."),
                assetBytes { $0.contains("_UAF_") }
            )
        ]
        return all.filter { $0.allocatedBytes >= minimumBytes }.sorted { $0.allocatedBytes > $1.allocatedBytes }
    }

    private static func insight(_ id: String, _ title: String, _ advice: String, _ bytes: Int64) -> StorageInsight {
        StorageInsight(id: id, kind: .system, title: title, advice: advice, allocatedBytes: bytes, url: nil)
    }
}
