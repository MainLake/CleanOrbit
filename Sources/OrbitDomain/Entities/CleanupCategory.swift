import Foundation

/// Modo de escaneo ofrecido al usuario.
public enum ScanMode: String, Sendable, CaseIterable, Identifiable {
    /// Limpieza inteligente en 1 clic: rápida y enfocada en elementos 100% regenerables.
    case smartClean
    /// Limpieza profunda: incluye instaladores olvidados, datos pesados de soporte y herramientas avanzadas.
    case deepClean

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartClean:
            return "Smart Clean"
        case .deepClean:
            return "Limpieza Profunda"
        }
    }

    public var subtitle: String {
        switch self {
        case .smartClean:
            return "Basura temporal 100% segura de limpiar en un clic"
        case .deepClean:
            return "Cazador de Datos del Sistema, instaladores olvidados y cachés pesados"
        }
    }
}

/// Categorías comprensibles para usuarios no técnicos.
public enum CleanupCategory: String, Sendable, Codable, CaseIterable, Identifiable {
    case appCaches
    case browserCaches
    case systemLogsAndCrashes
    case oldInstallers
    case largeApplicationData
    case developerTools

    public var id: String { rawValue }

    public var humanTitle: String {
        switch self {
        case .appCaches:
            return "Temporales de aplicaciones"
        case .browserCaches:
            return "Caché web de navegadores"
        case .systemLogsAndCrashes:
            return "Registros antiguos y diagnósticos"
        case .oldInstallers:
            return "Instaladores ya descargados"
        case .largeApplicationData:
            return "Datos pesados en segundo plano"
        case .developerTools:
            return "Herramientas avanzadas y código"
        }
    }

    public var humanSummary: String {
        switch self {
        case .appCaches:
            return "Miniaturas y archivos de carga rápida que las apps vuelven a crear cuando los necesitan."
        case .browserCaches:
            return "Imágenes y páginas guardadas temporalmente. No cierra tus sesiones ni borra contraseñas."
        case .systemLogsAndCrashes:
            return "Historiales técnicos de errores pasados que ya no tienen utilidad para tu día a día."
        case .oldInstallers:
            return "Archivos .dmg y .pkg en Descargas que suelen olvidarse después de instalar un programa."
        case .largeApplicationData:
            return "Carpetas ocultas dentro de Datos del Sistema que acumulan gigabytes silenciosamente."
        case .developerTools:
            return "Compilaciones antiguas y cachés de paquetes (Xcode, Homebrew, npm, pip, cachés locales)."
        }
    }

    public var symbolName: String {
        switch self {
        case .appCaches:
            return "sparkles.rectangle.stack"
        case .browserCaches:
            return "globe"
        case .systemLogsAndCrashes:
            return "doc.text.magnifyingglass"
        case .oldInstallers:
            return "shippingbox"
        case .largeApplicationData:
            return "externaldrive.badge.exclamationmark"
        case .developerTools:
            return "hammer"
        }
    }
}
