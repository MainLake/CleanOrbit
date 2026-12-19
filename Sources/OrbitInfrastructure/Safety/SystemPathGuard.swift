import Foundation
import OrbitDomain

/// Guardián inmutable del contrato Zero-Brick.
/// Ninguna regla ni acción del usuario puede eliminar rutas protegidas por este validador.
public struct SystemPathGuard: PathSafetyValidator, Sendable {
    private let homePath: String

    /// Prefijos absolutos del sistema operativo que jamás pueden tocarse.
    private static let immutableSystemPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/Library/Apple",
        "/Library/Extensions",
        "/Library/Frameworks",
        "/private/var/db",
        "/private/etc",
        "/etc",
        "/var/db",
        "/cores",
        "/dev"
    ]

    /// Subrutas críticas relativas a la carpeta del usuario (protección de documentos, fotos, credenciales y sesiones).
    private static let protectedHomeRelativePrefixes: [String] = [
        "Desktop",
        "Documents",
        "Pictures",
        "Movies",
        "Music",
        ".ssh",
        ".gnupg",
        ".aws",
        ".config",
        "Library/Keychains",
        "Library/Accounts",
        "Library/Passwords",
        "Library/Mail",
        "Library/Messages",
        "Library/Calendars",
        "Library/Contacts",
        "Library/HomeKit",
        "Library/Cookies",
        "Library/Safari/Bookmarks.plist",
        "Library/Safari/History.db",
        "Library/Application Support/AddressBook",
        "Library/Application Support/CloudDocs",
        "Library/Application Support/MobileSync",
        "Library/Application Support/com.apple.sharedfilelist"
    ]

    /// Carpetas raíz estructurales que nunca deben borrarse enteras (solo elementos específicos dentro de ellas).
    private static let nonDeletableContainerRelatives: Set<String> = [
        "",
        "Downloads",
        "Applications",
        "Library",
        "Library/Caches",
        "Library/Logs",
        "Library/Application Support",
        "Library/Containers",
        "Library/Preferences",
        "Library/Saved Application State",
        "Library/Developer"
    ]

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homePath = Self.normalizePath(homeDirectory)
    }

    public func validateDeletion(of url: URL) -> PathValidationResult {
        let normalized = Self.normalizePath(url)

        guard normalized != "/", normalized != "/Users", normalized != "/Applications" else {
            return .blocked(reason: "Directorio raíz del sistema")
        }

        // 1. Bloqueo absoluto de rutas de macOS / SIP
        for prefix in Self.immutableSystemPrefixes {
            if normalized == prefix || normalized.hasPrefix(prefix + "/") {
                return .blocked(reason: "Ruta protegida del sistema macOS")
            }
        }

        // Bloquear aplicaciones nativas de Apple
        if normalized.hasPrefix("/System/Applications") {
            return .blocked(reason: "Aplicación integrada de macOS")
        }

        // 2. Si está dentro del directorio del usuario, validar contenedores y datos personales
        if normalized == homePath {
            return .blocked(reason: "Carpeta principal del usuario")
        }

        if normalized.hasPrefix(homePath + "/") {
            let relative = String(normalized.dropFirst(homePath.count + 1))

            if Self.nonDeletableContainerRelatives.contains(relative) {
                return .blocked(reason: "Carpeta estructural de usuario")
            }

            for protectedRel in Self.protectedHomeRelativePrefixes {
                if relative == protectedRel || relative.hasPrefix(protectedRel + "/") {
                    return .blocked(reason: "Tus documentos, credenciales o datos personales están protegidos")
                }
            }

            // Clasificar nivel según ubicación conocida
            if relative.hasPrefix("Library/Caches/") || relative.hasPrefix("Library/Logs/") {
                return .allowed(.safeAuto)
            }

            return .allowed(.reviewRequired)
        }

        // 3. Permitir desinstalación explícita de apps de terceros en /Applications/<App>.app
        if normalized.hasPrefix("/Applications/") && normalized.hasSuffix(".app") {
            return .allowed(.reviewRequired)
        }

        return .blocked(reason: "Fuera del perímetro seguro del usuario")
    }

    public func classify(url: URL) -> SafetyLevel {
        switch validateDeletion(of: url) {
        case .allowed(let level):
            return level
        case .blocked:
            return .protected
        }
    }

    private static func normalizePath(_ url: URL) -> String {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
        if resolved.count > 1 && resolved.hasSuffix("/") {
            return String(resolved.dropLast())
        }
        return resolved
    }
}
