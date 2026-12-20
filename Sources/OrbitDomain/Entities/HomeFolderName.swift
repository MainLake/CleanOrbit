import Foundation

/// Nombre en español, como en Finder, de las carpetas principales del usuario.
public enum HomeFolderName {
    private static let names = [
        "Desktop": String(localized: "Escritorio"), "Documents": String(localized: "Documentos"), "Downloads": String(localized: "Descargas"), "Movies": String(localized: "Películas"),
        "Music": String(localized: "Música"), "Pictures": String(localized: "Imágenes"), "Library": String(localized: "Biblioteca"), "Applications": String(localized: "Aplicaciones"),
        "Public": String(localized: "Público"), ".Trash": String(localized: "Papelera")
    ]

    /// Solo traduce si la carpeta está directamente en la carpeta personal; en otro sitio el nombre es el real.
    public static func display(for url: URL, home: URL) -> String {
        let url = url.standardizedFileURL
        let home = home.standardizedFileURL
        if url.path == home.path { return String(localized: "Inicio") }
        let name = url.lastPathComponent
        guard url.deletingLastPathComponent().path == home.path else { return name.isEmpty || name == "/" ? String(localized: "Disco") : name }
        return names[name] ?? name
    }

    public static func localized(_ name: String) -> String { names[name] ?? name }
}
