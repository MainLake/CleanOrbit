import Observation
import OrbitDomain

/// Aviso de versión nueva de la barra lateral.
@MainActor
@Observable
public final class UpdateNoticeViewModel {
    public private(set) var update: AvailableUpdate?

    private var hasChecked = false
    private var isDismissed = false
    private let checkForUpdate: CheckForUpdateUseCase

    public init(checkForUpdate: CheckForUpdateUseCase) {
        self.checkForUpdate = checkForUpdate
    }

    /// Consulta una sola vez por sesión, aunque la ventana se vuelva a crear.
    public func checkOnce() async {
        guard !hasChecked else { return }
        hasChecked = true
        let found = await checkForUpdate.execute()
        // Puede haberse desactivado el aviso mientras llegaba la respuesta.
        if !isDismissed { update = found }
    }

    /// Lo oculta hasta que se vuelva a abrir la app.
    public func dismiss() {
        isDismissed = true
        update = nil
    }
}
