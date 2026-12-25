import Foundation
import OrbitDomain

/// Guardián inmutable del contrato Zero-Brick. Dentro de ~/Library bloquea todo lo que no esté permitido explícitamente.
public struct SystemPathGuard: PathSafetyValidator, Sendable {
    private let homePath: String
    let homeDirectory: URL

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
        self.homePath = Self.normalizePath(homeDirectory)
    }

    public func isInsideUserTrash(_ url: URL) -> Bool {
        // No sigue el propio elemento: un enlace que está en la Papelera se borra sin tocar su destino.
        ItemPath.resolvingContainer(of: url)?.lowercased().hasPrefix(homePath + "/.trash/") ?? false
    }

    public func validateDeletion(of url: URL) -> PathValidationResult {
        // Única excepción dentro de Documentos o Escritorio: lo que un proyecto de código puede regenerar.
        if ProjectArtifact.recognize(url, homeDirectory: homeDirectory) != nil { return .allowed(.reviewRequired) }

        if isInsideUserTrash(url) { return .allowed(.reviewRequired) }

        let path = Self.normalizePath(url)
        if let reason = hardBlockReason(for: path) {
            return .blocked(reason: reason)
        }

        guard let relative = relativeToHome(path) else {
            // Una app entera, nunca otra que lleve dentro.
            if path.hasPrefix("/applications/") && path.hasSuffix(".app") && !path.contains(".app/") {
                return .allowed(.reviewRequired)
            }
            return .blocked(reason: String(localized: "Está fuera de tu carpeta personal."))
        }

        if relative.hasPrefix("library/") {
            return validateLibrary(relative)
        }
        if relative.hasPrefix(".") && !relative.hasPrefix(".trash/")
            && !Self.matches(relative, anyOf: ProtectedPathCatalog.cleanableHiddenFolders)
            && !ProtectedPathCatalog.downloadedModelPrefixes.contains(where: relative.hasPrefix) {
            return .blocked(reason: String(localized: "Es configuración de tu cuenta."))
        }
        return .allowed(.reviewRequired)
    }

    /// Acepta además la carpeta de datos de una app concreta. Solo para desinstalar o limpiar residuos huérfanos.
    public func validateAppDataRemoval(of url: URL) -> PathValidationResult {
        let path = Self.normalizePath(url)
        if let reason = hardBlockReason(for: path) {
            return .blocked(reason: reason)
        }

        if let relative = relativeToHome(path) {
            let parent = (relative as NSString).deletingLastPathComponent
            let name = (relative as NSString).lastPathComponent
            if ProtectedPathCatalog.appDataParents.contains(parent) && !name.hasPrefix("com.apple.") {
                return .allowed(.reviewRequired)
            }
        }
        return validateDeletion(of: url)
    }

    /// Acepta un archivo suelto de las carpetas personales. Nunca carpetas, enlaces, elementos ocultos,
    /// ~/Library ni el interior de paquetes como una fototeca o un proyecto de vídeo.
    public func validatePersonalFileRemoval(of url: URL) -> PathValidationResult {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values?.isRegularFile == true, values?.isSymbolicLink != true else {
            return .blocked(reason: String(localized: "No es un archivo suelto o ya no está ahí."))
        }
        let path = Self.normalizePath(url)
        guard let relative = relativeToHome(path) else {
            return .blocked(reason: String(localized: "Está fuera de tu carpeta personal."))
        }
        let components = relative.split(separator: "/")
        guard components.first != "library", !components.contains(where: { $0.hasPrefix(".") }) else {
            return .blocked(reason: String(localized: "Son datos internos de tus aplicaciones."))
        }
        if Self.isInsidePackage(url, depth: components.count - 1) {
            return .blocked(reason: String(localized: "Forma parte de una app, fototeca o proyecto."))
        }
        return .allowed(.reviewRequired)
    }

    public func classify(url: URL) -> SafetyLevel {
        // El guardián no sabe si un simulador está en uso: solo su regla, que pregunta a Xcode, puede ofrecerlo.
        if let relative = relativeToHome(Self.normalizePath(url)), Self.isSimulatorData(relative) { return .protected }
        switch validateDeletion(of: url) {
        case .allowed(let level): return level
        case .blocked: return .protected
        }
    }

    private func hardBlockReason(for path: String) -> String? {
        if ["/", "/users", "/applications"].contains(path) {
            return String(localized: "Es la raíz del disco.")
        }
        if Self.matches(path, anyOf: ProtectedPathCatalog.systemPrefixes) {
            return String(localized: "Es parte de macOS.")
        }
        if path == homePath || homePath.hasPrefix(path + "/") {
            return String(localized: "Es tu carpeta personal.")
        }
        guard let relative = relativeToHome(path) else { return nil }

        if ProtectedPathCatalog.structuralFolders.contains(relative) {
            return String(localized: "Es una carpeta principal de tu cuenta.")
        }
        // Bloquea la ruta protegida, su contenido y cualquier carpeta que la contenga.
        let touchesProtected = ProtectedPathCatalog.homePrefixes.contains {
            relative == $0 || relative.hasPrefix($0 + "/") || $0.hasPrefix(relative + "/")
        }
        return touchesProtected ? String(localized: "Puede contener documentos o contraseñas.") : nil
    }

    private func validateLibrary(_ relative: String) -> PathValidationResult {
        if relative.hasPrefix("library/caches/") || relative.hasPrefix("library/logs/") {
            return .allowed(.safeAuto)
        }
        let insideCleanable = ProtectedPathCatalog.cleanableLibraryPrefixes.contains { relative.hasPrefix($0 + "/") }
        if insideCleanable
            || Self.matches(relative, anyOf: ProtectedPathCatalog.cleanableLibraryFolders)
            || Self.isKnownSupportCache(relative)
            || Self.isSimulatorData(relative) {
            return .allowed(.reviewRequired)
        }
        return .blocked(reason: String(localized: "Son datos internos de tus aplicaciones."))
    }

    /// Solo la carpeta `data` de un simulador concreto: Devices/<UUID>/data.
    static func isSimulatorData(_ relative: String) -> Bool {
        guard relative.hasPrefix(ProtectedPathCatalog.simulatorDevices) else { return false }
        let parts = relative.dropFirst(ProtectedPathCatalog.simulatorDevices.count).split(separator: "/")
        return parts.count == 2 && UUID(uuidString: String(parts[0])) != nil && parts[1] == "data"
    }

    private static func isKnownSupportCache(_ relative: String) -> Bool {
        let root = "library/application support/"
        guard relative.hasPrefix(root) else { return false }
        // Se descarta la carpeta de la app para que una app llamada "Cache" no cuente como caché.
        let insideApp = relative.dropFirst(root.count).split(separator: "/").dropFirst().joined(separator: "/")
        // Descargas del actualizador: <fabricante>/<algo>Updater/crx_cache
        let parts = insideApp.split(separator: "/")
        if parts.count == 2, parts[0].hasSuffix("updater"), parts[1] == "crx_cache" { return true }
        let wrapped = "/" + insideApp + "/"
        return ProtectedPathCatalog.supportCacheSubpaths.contains { wrapped.contains("/" + $0 + "/") }
    }

    func relativeToHome(_ path: String) -> String? {
        path.hasPrefix(homePath + "/") ? String(path.dropFirst(homePath.count + 1)) : nil
    }

    static func matches(_ path: String, anyOf prefixes: [String]) -> Bool {
        prefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func normalizePath(_ url: URL) -> String {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path.lowercased()
        return resolved.count > 1 && resolved.hasSuffix("/") ? String(resolved.dropLast()) : resolved
    }
}
