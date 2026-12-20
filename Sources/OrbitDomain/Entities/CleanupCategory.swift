import Foundation

/// Modo de escaneo ofrecido al usuario.
public enum ScanMode: String, Sendable, CaseIterable, Identifiable {
    case smartClean
    case deepClean

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartClean: return String(localized: "Limpieza rápida")
        case .deepClean: return String(localized: "Limpieza profunda")
        }
    }

    public var subtitle: String {
        switch self {
        case .smartClean:
            return String(localized: "Archivos temporales y Papelera")
        case .deepClean:
            return String(localized: "Revisa también navegadores, descargas olvidadas y herramientas de programación")
        }
    }
}

/// Categorías comprensibles para usuarios no técnicos.
public enum CleanupCategory: String, Sendable, Codable, CaseIterable, Identifiable {
    case trashCan
    case appCaches
    case browserCaches
    case systemLogsAndCrashes
    case largeApplicationData
    case oldInstallers
    case largeOldFiles
    case developerTools
    case projectArtifacts

    public var id: String { rawValue }

    public var humanTitle: String {
        switch self {
        case .trashCan:
            return String(localized: "Papelera sin vaciar")
        case .appCaches:
            return String(localized: "Temporales de aplicaciones")
        case .browserCaches:
            return String(localized: "Temporales de navegadores")
        case .systemLogsAndCrashes:
            return String(localized: "Registros antiguos y diagnósticos")
        case .largeApplicationData:
            return String(localized: "Datos internos de aplicaciones")
        case .oldInstallers:
            return String(localized: "Instaladores ya descargados")
        case .largeOldFiles:
            return String(localized: "Archivos grandes y antiguos en Descargas")
        case .developerTools:
            return String(localized: "Herramientas de programación")
        case .projectArtifacts:
            return String(localized: "Proyectos: dependencias y compilaciones")
        }
    }

    public var humanSummary: String {
        switch self {
        case .trashCan:
            return String(localized: "Archivos que ya borraste. Ocupan espacio hasta que la vacíes.")
        case .appCaches:
            return String(localized: "Archivos que las apps guardan para cargar más rápido.")
        case .browserCaches:
            return String(localized: "Copias de páginas e imágenes. No cierra sesiones ni borra contraseñas.")
        case .systemLogsAndCrashes:
            return String(localized: "Informes de errores pasados. Solo sirven para investigar un fallo.")
        case .largeApplicationData:
            return String(localized: "Archivos temporales que macOS cuenta como «Datos del sistema».")
        case .oldInstallers:
            return String(localized: "Archivos .dmg y .pkg en Descargas.")
        case .largeOldFiles:
            return String(localized: "Archivos grandes que llevan más de 30 días en Descargas.")
        case .developerTools:
            return String(localized: "Compilaciones, paquetes, simuladores sin uso y modelos de IA.")
        case .projectArtifacts:
            return String(localized: "Archivos que tus proyectos vuelven a generar. No incluye el código.")
        }
    }

    public var symbolName: String {
        switch self {
        case .trashCan: return "trash"
        case .appCaches: return "sparkles.rectangle.stack"
        case .browserCaches: return "globe"
        case .systemLogsAndCrashes: return "doc.text.magnifyingglass"
        case .largeApplicationData: return "externaldrive.badge.exclamationmark"
        case .oldInstallers: return "shippingbox"
        case .largeOldFiles: return "film.stack"
        case .developerTools: return "hammer"
        case .projectArtifacts: return "chevron.left.forwardslash.chevron.right"
        }
    }
}
