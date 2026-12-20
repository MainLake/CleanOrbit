import Foundation

/// Ruta real de un elemento sin confundirlo con el destino de un enlace.
enum ItemPath {
    /// Resuelve los enlaces de la carpeta que lo contiene, nunca el propio elemento. nil si la ruta no nombra ninguno.
    static func resolvingContainer(of url: URL) -> String? {
        let name = url.lastPathComponent
        guard !["", "/", ".", ".."].contains(name) else { return nil }
        let container = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        return (container == "/" ? "" : container) + "/" + name
    }
}
