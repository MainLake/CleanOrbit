import Foundation

/// Un paso del recorrido "Recupera espacio": una sola pregunta sobre un tipo de archivo.
public enum RecoveryStep: String, Sendable, CaseIterable, Identifiable {
    case personalFiles
    case projects
    case tools
    case downloads
    case temporary
    case trash

    /// A partir de aquí un proyecto se considera sin usar.
    public static let unusedInterval: TimeInterval = 30 * 24 * 60 * 60

    public var id: String { rawValue }

    /// Vacío en los archivos personales: esos se eligen y confirman uno a uno.
    public var categories: Set<CleanupCategory> {
        switch self {
        case .personalFiles: return []
        case .projects: return [.projectArtifacts]
        case .tools: return [.developerTools]
        case .downloads: return [.largeOldFiles, .oldInstallers]
        case .temporary: return [.appCaches, .browserCaches, .systemLogsAndCrashes, .largeApplicationData]
        case .trash: return [.trashCan]
        }
    }

    public var title: String {
        switch self {
        case .personalFiles: return String(localized: "Tus archivos grandes")
        case .projects: return String(localized: "Proyectos de código")
        case .tools: return String(localized: "Herramientas de programación")
        case .downloads: return String(localized: "Olvidado en Descargas")
        case .temporary: return String(localized: "Temporales de apps")
        case .trash: return String(localized: "Papelera")
        }
    }

    public var question: String {
        switch self {
        case .personalFiles: return String(localized: "¿Qué archivos grandes ya no necesitas?")
        case .projects: return String(localized: "¿Qué proyectos no estás usando?")
        case .tools: return String(localized: "¿Qué puedes volver a descargar si hace falta?")
        case .downloads: return String(localized: "¿Qué quieres quitar de Descargas?")
        case .temporary: return String(localized: "¿Qué temporales quieres borrar?")
        case .trash: return String(localized: "¿Qué quieres borrar de la Papelera?")
        }
    }

    public var explanation: String {
        switch self {
        case .personalFiles: return String(localized: "Una vez borrados no se vuelven a crear. Si dudas, ábrelos en Finder.")
        case .projects: return String(localized: "Se quitan dependencias y compilaciones, que puedes volver a generar. El código se queda.")
        case .tools: return String(localized: "Cachés, simuladores y modelos. Algunos tardan en descargarse otra vez; está indicado en cada uno.")
        case .downloads: return String(localized: "Instaladores y archivos pesados con más de 30 días.")
        case .temporary: return String(localized: "Las apps vuelven a crear lo que está marcado. Revisa el resto antes de marcarlo.")
        case .trash: return String(localized: "Lo que borres aquí no se puede recuperar.")
        }
    }

    public var symbolName: String {
        switch self {
        case .personalFiles: return "film.stack"
        case .projects: return "chevron.left.forwardslash.chevron.right"
        case .tools: return "hammer"
        case .downloads: return "arrow.down.circle"
        case .temporary: return "sparkles.rectangle.stack"
        case .trash: return "trash"
        }
    }

    /// Lo que recomendamos marcar. Solo se marca si el usuario lo pide.
    public func suggestedItems(from items: [CleanupItem], now: Date = Date()) -> [CleanupItem] {
        items.filter { item in
            guard categories.contains(item.category), !item.isAppCurrentlyRunning else { return false }
            switch self {
            case .projects:
                guard let lastUsedAt = item.lastUsedAt else { return false }
                return now.timeIntervalSince(lastUsedAt) >= Self.unusedInterval
            case .temporary:
                return item.safetyLevel == .safeAuto
            case .personalFiles, .tools, .downloads, .trash:
                return false
            }
        }
    }

    /// Los pasos que tienen algo que ofrecer, de lo que más ocupa a lo que menos. La Papelera va siempre al final.
    public static func ordered(bytes: (RecoveryStep) -> Int64) -> [RecoveryStep] {
        allCases
            .map { (step: $0, bytes: bytes($0)) }
            .filter { $0.bytes > 0 }
            .sorted { lhs, rhs in
                if (lhs.step == .trash) != (rhs.step == .trash) { return rhs.step == .trash }
                return lhs.bytes > rhs.bytes
            }
            .map(\.step)
    }
}
