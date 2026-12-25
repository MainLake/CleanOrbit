import Foundation
import OrbitDomain

/// Borrado desde el mapa: un solo elemento, elegido y confirmado por el usuario, siempre a la Papelera.
extension SystemPathGuard {
    public func manualRemoval(of url: URL) -> ManualRemoval {
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            return .blocked(reason: String(localized: "Es un enlace a otra carpeta."))
        }
        guard let relative = relativeToHome(Self.normalizePath(url)) else { return removalByGeneralRules(url) }

        if relative.hasPrefix(".trash/") {
            return .blocked(reason: String(localized: "Puedes vaciarla desde Limpieza rápida"))
        }
        if Self.isSimulatorData(relative) {
            return .blocked(reason: String(localized: "Los simuladores se borran desde Xcode."))
        }
        if relative.hasPrefix("."), relative != ".trash" {
            return hiddenItemRemoval(url, relative: relative)
        }
        if ProtectedPathCatalog.personalFolders.contains(relative) {
            return .blocked(reason: String(localized: "Ábrela y elige qué quitar."))
        }
        if ProtectedPathCatalog.personalFolders.contains(where: { relative.hasPrefix($0 + "/") }) {
            return personalItemRemoval(url, relative: relative)
        }
        return otherHomeItemRemoval(url, relative: relative)
    }

    /// Acepta solo un archivo o enlace situado directamente en una carpeta de comandos o de arranques.
    public func validateToolLinkRemoval(of url: URL) -> PathValidationResult {
        // No se sigue el enlace: lo que se quita es el propio enlace.
        let parent = relativeToHome(Self.normalizePath(url.deletingLastPathComponent()))
        let name = url.lastPathComponent.lowercased()
        switch parent {
        case ".local/bin", "bin":
            return .allowed(.reviewRequired)
        case "library/launchagents" where name.hasSuffix(".plist") && !name.hasPrefix("com.apple."):
            return .allowed(.reviewRequired)
        default:
            return .blocked(reason: String(localized: "Es configuración de tu cuenta."))
        }
    }

    private func removalByGeneralRules(_ url: URL) -> ManualRemoval {
        switch validateDeletion(of: url) {
        case .allowed: return .allowed
        case .blocked(let reason): return .blocked(reason: reason)
        }
    }

    /// Descargas, carpetas creadas por el usuario y demás: lo que no se reconoce como recuperable se avisa.
    private func otherHomeItemRemoval(_ url: URL, relative: String) -> ManualRemoval {
        let general = removalByGeneralRules(url)
        let isLibrary = relative.hasPrefix("library/")
        let isApp = relative.hasPrefix("applications/") && relative.hasSuffix(".app")
        guard general.isAllowed, !isLibrary, !isApp,
              ProjectArtifact.recognize(url, homeDirectory: homeDirectory) == nil else { return general }
        return packageRemovalBlock(url, relative: relative) ?? .personal(inICloud: Self.isInICloud(url))
    }

    private func hiddenItemRemoval(_ url: URL, relative: String) -> ManualRemoval {
        if Self.matches(relative, anyOf: ProtectedPathCatalog.credentialPaths) {
            return .blocked(reason: String(localized: "Guarda contraseñas o claves de acceso."))
        }
        if ProtectedPathCatalog.sharedHiddenFolders.contains(relative) {
            return .blocked(reason: String(localized: "La comparten varias herramientas. Ábrela y elige qué quitar."))
        }
        let containsCredentials = ProtectedPathCatalog.credentialPaths.contains {
            $0.hasPrefix(relative + "/")
                && FileManager.default.fileExists(atPath: homeDirectory.appendingPathComponent($0).path)
        }
        if containsCredentials {
            return .blocked(reason: String(localized: "Dentro hay claves de acceso. Ábrela y elige qué quitar."))
        }
        // Los archivos ocultos sueltos de la carpeta personal (.zshrc, .gitconfig…) configuran la cuenta.
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        if !relative.contains("/"), !isDirectory {
            return .blocked(reason: String(localized: "Es configuración de tu cuenta."))
        }
        return Self.matches(relative, anyOf: [".cache", ".npm/_cacache"]) ? .allowed : .toolData
    }

    private func personalItemRemoval(_ url: URL, relative: String) -> ManualRemoval {
        // Lo que un proyecto de código puede regenerar no es un archivo personal.
        if validateDeletion(of: url).isAllowed { return .allowed }

        let components = relative.split(separator: "/")
        if components.contains(where: { $0.hasPrefix(".") }) {
            return .blocked(reason: String(localized: "Son datos internos de tus aplicaciones."))
        }
        return packageRemovalBlock(url, relative: relative) ?? .personal(inICloud: Self.isInICloud(url))
    }

    /// La fototeca y el interior de los paquetes no se tocan, estén en la carpeta que estén.
    private func packageRemovalBlock(_ url: URL, relative: String) -> ManualRemoval? {
        if relative.hasSuffix(".photoslibrary") {
            return .blocked(reason: String(localized: "Es tu fototeca. Borra las fotos desde la app Fotos."))
        }
        if Self.isInsidePackage(url, depth: relative.split(separator: "/").count - 1) {
            return .blocked(reason: String(localized: "Forma parte de una app, fototeca o proyecto."))
        }
        return nil
    }

    private static func isInICloud(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true
    }

    /// Comprueba las `depth` carpetas que contienen el elemento.
    static func isInsidePackage(_ url: URL, depth: Int) -> Bool {
        var folder = url.resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<max(0, depth) {
            if (try? folder.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true { return true }
            folder.deleteLastPathComponent()
        }
        return false
    }
}
