import Foundation
import OrbitDomain

/// Regla (Deep Clean): Herramientas avanzadas y de desarrollo (solo aparece si existen en el Mac).
public struct DeveloperCachesRule: ScannerRule, Sendable {
    public let id = "orbit.rule.developer_caches"
    public let displayName = String(localized: "Herramientas de programación")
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
            title: String(localized: "Compilaciones temporales de Xcode (DerivedData)"),
            relativePath: "Library/Developer/Xcode/DerivedData",
            explanation: String(localized: "Archivos que Xcode genera al compilar."),
            consequence: String(localized: "La próxima compilación tardará más. No afecta a tu código."),
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: String(localized: "Datos de depuración de dispositivos iOS"),
            relativePath: "Library/Developer/Xcode/iOS DeviceSupport",
            explanation: String(localized: "Xcode los guarda por cada versión de iOS que has conectado por cable."),
            consequence: String(localized: "Xcode los vuelve a crear cuando conectas el dispositivo."),
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: String(localized: "Descargas de Homebrew"),
            relativePath: "Library/Caches/Homebrew",
            explanation: String(localized: "Instaladores que Homebrew ya usó."),
            consequence: String(localized: "No afecta a los programas instalados con Homebrew."),
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: String(localized: "Caché de paquetes SwiftPM"),
            relativePath: "Library/Caches/org.swift.swiftpm",
            explanation: String(localized: "Dependencias de proyectos Swift."),
            consequence: String(localized: "Se descargan otra vez cuando un proyecto las necesita."),
            safety: .reviewRequired,
            bundleID: "com.apple.dt.Xcode"
        ),
        DevTarget(
            title: String(localized: "Caché de paquetes Node.js (npm)"),
            relativePath: ".npm/_cacache",
            explanation: String(localized: "Copias de librerías de JavaScript que ya instalaste."),
            consequence: String(localized: "No afecta a tus carpetas node_modules."),
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: String(localized: "Caché de paquetes Python (pip)"),
            relativePath: "Library/Caches/pip",
            explanation: String(localized: "Copias de librerías de Python que ya instalaste."),
            consequence: String(localized: "No afecta a tus entornos virtuales."),
            safety: .safeAuto,
            bundleID: nil
        ),
        DevTarget(
            title: String(localized: "Caché de paquetes Python (uv)"),
            relativePath: ".cache/uv",
            explanation: String(localized: "Paquetes y entornos que descargan uv y uvx."),
            consequence: String(localized: "Cierra antes los programas que iniciaste con uvx. Si tus proyectos comparten estos archivos, se liberará menos."),
            safety: .reviewRequired,
            bundleID: nil
        ),
        DevTarget(
            title: String(localized: "Navegadores de Puppeteer"),
            relativePath: ".cache/puppeteer",
            explanation: String(localized: "Versiones de Chrome descargadas para automatizar páginas web."),
            consequence: String(localized: "Para recuperarlas, ejecuta «npx puppeteer browsers install»."),
            safety: .reviewRequired,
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

            if target.relativePath == ".cache/uv" && Self.uvLinksProjectsToCache(home: context.homeDirectory) { continue }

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

    /// Con `link-mode = "symlink"`, los proyectos apuntan a la caché de uv y borrarla los rompería.
    private static func uvLinksProjectsToCache(home: URL) -> Bool {
        let settings = home.appendingPathComponent(".config/uv/uv.toml")
        return (try? String(contentsOf: settings, encoding: .utf8))?.contains("symlink") == true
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
            DeveloperCachesRule(),
            UnavailableSimulatorsRule(),
            DownloadedModelsRule(),
            ProjectArtifactsRule(),
            UpdaterDownloadsRule()
        ]
    }
}
