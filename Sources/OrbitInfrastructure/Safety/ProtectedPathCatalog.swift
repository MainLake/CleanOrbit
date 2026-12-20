import Foundation

/// Catálogo de rutas del guardián. Todas en minúsculas: APFS no distingue mayúsculas por defecto.
enum ProtectedPathCatalog {
    static let systemPrefixes: [String] = [
        "/system", "/usr", "/bin", "/sbin",
        "/library/apple", "/library/extensions", "/library/frameworks",
        "/private/var/db", "/private/etc", "/etc", "/var/db", "/cores", "/dev"
    ]

    /// Datos personales dentro de la carpeta del usuario. Nunca se borran, ni al desinstalar una app.
    static let homePrefixes: [String] = [
        "desktop", "documents", "pictures", "movies", "music",
        "library/keychains", "library/accounts", "library/passwords",
        "library/mail", "library/messages", "library/calendars",
        "library/contacts", "library/homekit", "library/cookies",
        "library/safari", "library/photos",
        "library/mobile documents", "library/cloudstorage", "library/group containers",
        "library/application support/addressbook",
        "library/application support/clouddocs",
        "library/application support/mobilesync"
    ]

    /// Carpetas estructurales: se puede limpiar parte de su contenido, pero nunca la carpeta misma.
    static let structuralFolders: Set<String> = [
        "", ".trash", "downloads", "applications", "library",
        "library/caches", "library/logs"
    ]

    /// Únicas carpetas de ~/Library cuyo contenido se puede limpiar (el resto está bloqueado por defecto).
    static let cleanableLibraryPrefixes: [String] = [
        "library/caches", "library/logs", "library/saved application state"
    ]

    /// Carpetas concretas de ~/Library que se pueden limpiar enteras.
    static let cleanableLibraryFolders: [String] = [
        "library/developer/xcode/deriveddata",
        "library/developer/xcode/ios devicesupport",
        "library/itunes/iphone software updates",
        "library/itunes/ipad software updates",
        "library/containers/com.apple.safari/data/library/caches/com.apple.safari/webkitcache"
    ]

    /// Únicas rutas ocultas (dotfiles) que se pueden limpiar en la raíz del usuario.
    static let cleanableHiddenFolders: [String] = [".npm/_cacache", ".cache/uv", ".cache/puppeteer"]

    /// Descargas de Hugging Face: se acepta cada una por separado, nunca la carpeta que las contiene.
    static let downloadedModelPrefixes: [String] = ["models--", "datasets--", "spaces--"].map {
        ".cache/huggingface/hub/" + $0
    }

    /// Carpetas personales de las que se puede quitar un elemento concreto desde el mapa, nunca la carpeta entera.
    static let personalFolders: [String] = ["desktop", "documents", "pictures", "movies", "music"]

    /// Contraseñas y claves de acceso guardadas en carpetas ocultas. Nunca se borran, ni a mano desde el mapa.
    static let credentialPaths: [String] = [
        ".ssh", ".gnupg", ".aws", ".azure", ".kube", ".password-store", ".docker/config.json",
        ".config/gh", ".config/gcloud", ".config/op", ".local/share/keyrings",
        ".cache/huggingface/token", ".cache/huggingface/stored_tokens"
    ]

    /// Carpetas ocultas que reúnen datos de muchas herramientas: se puede quitar su contenido, no la carpeta.
    static let sharedHiddenFolders: Set<String> = [
        ".config", ".local", ".local/bin", ".local/share", ".local/state"
    ]

    static let simulatorDevices = "library/developer/coresimulator/devices/"

    /// Subcarpetas de caché reconocidas dentro de Application Support/<app>/.
    static let supportCacheSubpaths: [String] = [
        "cache", "code cache", "gpucache", "dawncache", "dawnwebgpucache",
        "cacheddata", "cachedextensionvsixs", "persistentcache",
        "service worker/cachestorage", "service worker/scriptcache"
    ]

    /// Carpetas donde cada app guarda sus datos: solo se aceptan sus hijos directos al desinstalar.
    static let appDataParents: Set<String> = [
        "library/application support", "library/containers", "library/preferences"
    ]
}
