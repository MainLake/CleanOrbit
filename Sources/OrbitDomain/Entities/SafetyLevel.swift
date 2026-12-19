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
            return "100% Seguro"
        case .reviewRequired:
            return "Revisión sugerida"
        case .protected:
            return "Protegido"
        }
    }

    public var humanSafetyPromise: String {
        switch self {
        case .safeAuto:
            return "Se regenera automáticamente sin cerrar tus cuentas ni borrar tus archivos personales."
        case .reviewRequired:
            return "Revisa antes de limpiar: puede incluir instaladores o archivos que quizá ya no necesites."
        case .protected:
            return "Protegido por CleanOrbit para cuidar macOS y tu información personal."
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
