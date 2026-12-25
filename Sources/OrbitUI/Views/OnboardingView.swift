import OrbitDomain
import SwiftUI

/// Bienvenida en tres pantallas: qué hace, qué no hace y el único permiso que necesita.
struct OnboardingView: View {
    let viewModel: OnboardingViewModel
    let shellViewModel: OrbitShellViewModel
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch viewModel.page {
                case .purpose: purpose
                case .promise: promise
                case .permission: OnboardingPermissionView(shellViewModel: shellViewModel)
                }
            }
            .frame(maxWidth: 560, maxHeight: .infinity)
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity)

            Divider()
            footer
        }
        .navigationTitle("CleanOrbit")
    }

    private var purpose: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(OrbitTheme.orbitGradient, in: Circle())
                .accessibilityHidden(true)
            Text("Te damos la bienvenida a CleanOrbit")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text("Busca los archivos que más espacio ocupan en tu Mac y te ayuda a borrar los que ya no necesitas.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Antes de borrar")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            point("hand.raised", "No borra nada por su cuenta", "Solo te marca archivos que las apps vuelven a crear.")
            point("arrow.uturn.backward", "Casi todo se puede deshacer", "Los archivos van a la Papelera. Para borrarlos del todo te pide confirmación.")
            point("person.crop.square", "Tus archivos los eliges tú", "Nunca marca fotos, videos ni documentos por ti.")
            point("wifi.slash", "Funciona sin internet", "No envía ningún dato tuyo. Al abrirse, solo consulta en GitHub si hay una versión nueva.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(OrbitTheme.accentCyan)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if viewModel.isFirstPage {
                Button("Saltar") { viewModel.finish() }
            } else {
                Button("Atrás") { viewModel.goBack() }
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(OnboardingViewModel.Page.allCases, id: \.self) { page in
                    Circle()
                        .fill(page == viewModel.page ? OrbitTheme.accentCyan : Color.primary.opacity(0.2))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Página \(viewModel.page.rawValue + 1) de \(OnboardingViewModel.Page.allCases.count)")
            Spacer()
            if viewModel.isLastPage {
                Button(shellViewModel.hasFullDiskAccess ? "Analizar mi Mac" : "Continuar sin permiso") {
                    viewModel.finish()
                    // Sin permiso, analizar abriría avisos de macOS que el usuario no ha pedido todavía.
                    if shellViewModel.hasFullDiskAccess { onStart() }
                }
                .primaryIf(shellViewModel.hasFullDiskAccess)
            } else {
                Button("Siguiente") { viewModel.advance() }.primaryIf(true)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
}

private extension View {
    @ViewBuilder
    func primaryIf(_ isPrimary: Bool) -> some View {
        if isPrimary {
            buttonStyle(.borderedProminent).tint(OrbitTheme.accentIndigo).keyboardShortcut(.defaultAction)
        } else {
            buttonStyle(.bordered)
        }
    }
}
