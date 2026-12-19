import Foundation

/// Modo de escaneo ofrecido al usuario.
public enum ScanMode: String, Sendable, CaseIterable, Identifiable {
    case smartClean
    case deepClean

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartClean: return "Smart Clean"
        case .deepClean: return "Limpieza Profunda"
        }
    }

    public var subtitle: String {
        switch self {
        case .smartClean:
            return "Basura temporal 100% segura y Papelera en un clic"
        case .deepClean:
            return "Cazador de Datos del Sistema, perfiles de navegador, archivos grandes y desarrollo"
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

    public var id: String { rawValue }

    public var humanTitle: String {
        switch self {
        case .trashCan:
            return "Papelera sin vaciar"
        case .appCaches:
            return "Temporales de aplicaciones"
        case .browserCaches:
            return "Caché web de navegadores"
        case .systemLogsAndCrashes:
            return "Registros antiguos y diagnósticos"
        case .largeApplicationData:
            return "Datos ocultos en 'Datos del Sistema'"
        case .oldInstallers:
            return "Instaladores ya descargados"
        case .largeOldFiles:
            return "Archivos pesados antiguos en Descargas"
        case .developerTools:
            return "Herramientas avanzadas y código"
        }
    }

    public var humanSummary: String {
        switch self {
        case .trashCan:
            return "Elementos que ya borraste antes pero siguen ocupando gigabytes reales hasta vaciarse."
        case .appCaches:
            return "Miniaturas y archivos de carga rápida que las apps recrean solas cuando los necesitan."
        case .browserCaches:
            return "Imágenes y cachés de todos tus perfiles web. No cierra sesiones ni borra contraseñas."
        case .systemLogsAndCrashes:
            return "Historiales técnicos de errores pasados que ya no tienen utilidad en tu día a día."
        case .largeApplicationData:
            return "Cachés internos ocultos dentro de Application Support que inflan la barra gris de macOS."
        case .oldInstallers:
            return "Archivos .dmg y .pkg en Descargas que suelen olvidarse tras instalar una aplicación."
        case .largeOldFiles:
            return "Videos, comprimidos o archivos de gran tamaño olvidados en Descargas por más de 30 días."
        case .developerTools:
            return "Compilaciones temporales y cachés de paquetes (Xcode, Homebrew, npm, pip, SwiftPM)."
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
        }
    }
}
