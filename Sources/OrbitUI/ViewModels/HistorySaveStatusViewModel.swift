import Observation

/// Sabe si el historial se está guardando bien, para avisar en cualquier pantalla mientras no sea así.
@MainActor
@Observable
public final class HistorySaveStatusViewModel {
    public private(set) var lastSaveFailed = false

    public init() {}

    public func update(lastSaveFailed: Bool) {
        self.lastSaveFailed = lastSaveFailed
    }

    /// nil si el historial está guardado.
    public var warning: String? {
        guard lastSaveFailed else { return nil }
        return String(localized: "No se pudo guardar el historial. Cuando cierres CleanOrbit, no podrás deshacer desde Historial lo que acabas de limpiar. Lo que se envió a la Papelera sigue allí.")
    }
}
