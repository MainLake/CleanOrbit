import Foundation

/// Nivel de seguridad inquebrantable del contrato Zero-Brick.
public enum SafetyLevel: String, Sendable, Codable, CaseIterable, Comparable {
    /// 100% regenerable sin pérdida de sesiones, contraseñas ni datos del usuario.
    case safeAuto
    /// Potencialmente prescindible, pero requiere decisión explícita del usuario.
    case reviewRequired
    /// Ruta crítica del sistema, documentos personales o datos sensibles bloqueados en código.
    case protected

    public var isSelectedByDefault: Bool {
        self == .safeAuto
    }

    public var humanBadgeTitle: String {
        switch self {
        case .safeAuto:
            return String(localized: "Seguro")
        case .reviewRequired:
            return String(localized: "Revisar")
        case .protected:
            return String(localized: "Protegido")
        }
    }

    public var humanSafetyPromise: String {
        switch self {
        case .safeAuto:
            return String(localized: "Se vuelve a crear. No cierra sesiones ni borra archivos tuyos.")
        case .reviewRequired:
            return String(localized: "Puede incluir algo que todavía uses.")
        case .protected:
            return String(localized: "CleanOrbit no permite borrarlo.")
        }
    }

    private var sortRank: Int {
        switch self {
        case .safeAuto: return 0
        case .reviewRequired: return 1
        case .protected: return 2
        }
    }

    public static func < (lhs: SafetyLevel, rhs: SafetyLevel) -> Bool {
        lhs.sortRank < rhs.sortRank
    }
}
