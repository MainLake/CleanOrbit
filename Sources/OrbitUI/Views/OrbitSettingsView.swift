import SwiftUI

/// Ventana de Ajustes.
public struct OrbitSettingsView: View {
    @Bindable private var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            Section {
                Picker("Idioma", selection: $viewModel.language) {
                    Text("Igual que el Mac").tag(AppLanguage?.none)
                    Divider()
                    ForEach(AppLanguage.allCases) { language in
                        Text(verbatim: language.nativeName).tag(AppLanguage?.some(language))
                    }
                }
            } footer: {
                HStack {
                    Text("El idioma cambia al volver a abrir CleanOrbit.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if viewModel.needsRelaunch {
                        Button("Reabrir CleanOrbit") { OrbitDesktopActions.relaunch() }
                    }
                }
                .frame(minHeight: 24)
            }

            Section {
                Toggle("Avisar cuando haya una versión nueva", isOn: $viewModel.isUpdateNoticeEnabled)
            } footer: {
                Text("Al abrirse, CleanOrbit consulta la lista de versiones en GitHub y no envía ningún dato tuyo.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
