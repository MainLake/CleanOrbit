import Foundation
import OrbitDomain

/// Regla (Deep Clean): Herramientas avanzadas y de desarrollo (solo aparece si existen en el Mac).
public struct DeveloperCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.developer_caches"
    public let displayName = "Caché de herramientas avanzadas y desarrollo"
    public let category: CleanupCategory = .developerTools
    public let supportedModes: Set<ScanMode> = [.deepClean]

    private struct DevTarget: Sendable {
        let title: String
        let relativePath: String
        let explanation: String
        let consequence: String
        let safety: SafetyLevel
        let bundleID: String?
    }

    private static let targets: [DevTarget] = [
        DevTarget(
            title: "Compilaciones temporales de Xcode (DerivedData)",
            relativePath: "Library/Developer/Xcode/DerivedData",
            explanation: "Archivos intermedios generados al compilar proyectos en Xcode. Suelen ocupar decenas de gigabytes.",
            consequence: "Tus proyectos y código fuente no se tocan; Xcode solo tardará un poco más al recompilar.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Símbolos antiguos de dispositivos iOS en Xcode",
            relativePath: "Library/Developer/Xcode/iOS DeviceSupport",
            explanation: "Archivos de depuración de versiones pasadas de iOS conectadas por cable.",
            consequence: "Xcode volverá a preparar únicamente la versión actual cuando conectes un dispositivo.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Descargas en caché de Homebrew",
            relativePath: "Library/Caches/Homebrew",
            explanation: "Instaladores antiguos descargados previamente por Homebrew.",
            consequence: "Tus programas instalados con Homebrew seguirán funcionando con normalidad.",
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: "Caché de paquetes SwiftPM",
            relativePath: "Library/Caches/org.swift.swiftpm",
            explanation: "Repositorios temporales descargados al resolver dependencias Swift.",
            consequence: "Se vuelven a descargar automáticamente cuando un proyecto los requiere.",
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: "Caché de paquetes Node.js (npm)",
            relativePath: ".npm/_cacache",
            explanation: "Copias locales de librerías JavaScript de instalaciones previas.",
            consequence: "No afecta tus carpetas node_modules actuales.",
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: "Caché de paquetes Python (pip)",
            relativePath: "Library/Caches/pip",
            explanation: "Paquetes wheel guardados tras instalar librerías de Python.",
            consequence: "Tus entornos virtuales y scripts permanecen intactos.",
            safety: .safeAuto,
            bundleID: nil
        )
    ]

    public init() {}

    public func scan(context: ScanContext) async -> [CleanupItem] {
        var items: [CleanupItem] = []

        for target in Self.targets {
            if Task.isCancelled { break }
            let url = context.homeDirectory.appendingPathComponent(target.relativePath, isDirectory: true)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            let footprint = APFSFileScanner.measureFootprint(at: url)
            guard footprint.allocatedBytes >= context.minimumReportableBytes else { continue }

            items.append(
                CleanupItem(
                    ruleID: id,
                    title: target.title,
                    humanExplanation: target.explanation,
                    consequenceNote: target.consequence,
                    url: url,
                    allocatedBytes: footprint.allocatedBytes,
                    fileCount: footprint.fileCount,
                    category: category,
                    safetyLevel: target.safety,
                    associatedBundleIdentifier: target.bundleID
                )
            )
        }

        return items
    }
}

/// Catálogo oficial extensible de reglas de CleanOrbit.
public enum DefaultRulesCatalog {
    public static func makeAllRules() -> [any ScannerRule] {
        [
            TrashCanRule(),
            UserAppCachesRule(),
            BrowserCachesRule(),
            LogsAndCrashReportsRule(),
            SystemDataSupportCachesRule(),
            ForgottenInstallersRule(),
            LargeOldDownloadsRule(),
            DeveloperCachesRule()
        ]
    }
}
