import Foundation
import OrbitDomain
import OrbitInfrastructure
import OrbitUI
import SwiftUI

/// Conecta el aviso de versiones nuevas con el interruptor de Ajustes que lo controla.
@MainActor
struct UpdateNoticeAssembly {
    let noticeViewModel: UpdateNoticeViewModel
    let settingsViewModel: SettingsViewModel

    init() {
        let store = UserDefaultsUpdateNoticeStore()
        let notice = UpdateNoticeViewModel(
            checkForUpdate: CheckForUpdateUseCase(
                catalog: GitHubReleaseCatalog(),
                store: store,
                installedVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            )
        )
        noticeViewModel = notice
        settingsViewModel = SettingsViewModel(
            store: UserDefaultsLanguageStore(),
            updateNoticeStore: store,
            onUpdateNoticeDisabled: { notice.dismiss() }
        )
    }
}

extension View {
    /// Busca una versión nueva al abrirse la ventana y deja el aviso al alcance de la barra lateral.
    func updateNotice(_ viewModel: UpdateNoticeViewModel) -> some View {
        environment(viewModel).task { await viewModel.checkOnce() }
    }
}
