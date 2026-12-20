/// Qué pasa si el usuario elige en el mapa un elemento concreto para enviarlo a la Papelera.
public enum ManualRemoval: Sendable, Equatable {
    /// Se puede quitar sin avisos especiales.
    case allowed
    /// Archivo o carpeta del usuario: no se vuelve a crear.
    case personal(inICloud: Bool)
    /// Carpeta oculta de una herramienta: puede guardar ajustes, claves o historial.
    case toolData
    case blocked(reason: String)

    public var isAllowed: Bool {
        if case .blocked = self { return false }
        return true
    }
}
