import OrbitDomain
import SwiftUI

/// Explica el Acceso total al disco, abre Ajustes en el sitio exacto y avisa cuando ya está activo.
struct OnboardingPermissionView: View {
    let shellViewModel: OrbitShellViewModel

    var body: some View {
        Group {
            if shellViewModel.hasFullDiskAccess { granted } else { request }
        }
        .task {
            // macOS no avisa del cambio: se comprueba mientras esta página está a la vista.
            while !Task.isCancelled && !shellViewModel.hasFullDiskAccess {
                await shellViewModel.refreshSystemStatus()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var granted: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 52))
                .foregroundStyle(OrbitTheme.safeGreen)
                .accessibilityHidden(true)
            Text("Todo listo")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text("CleanOrbit ya tiene acceso a todo el disco.")
                .foregroundStyle(.secondary)
        }
    }

    private var request: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Falta un permiso")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Para revisar todas tus carpetas, CleanOrbit necesita el **Acceso total al disco** de macOS. Puedes quitárselo cuando quieras.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                step(1, "Abre Ajustes con el botón de abajo.")
                step(2, "Activa **CleanOrbit** en la lista. Si no aparece, arrástrala ahí desde Finder.")
                step(3, "Si macOS te pide salir, acepta. Al volver seguirás en esta página.")
            }

            HStack(spacing: 12) {
                Button("Abrir Ajustes", systemImage: "gearshape") { OrbitDesktopActions.openFullDiskAccessSettings() }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.accentIndigo)
                    .controlSize(.large)
                Button("Mostrar CleanOrbit en Finder") { OrbitDesktopActions.revealInFinder(Bundle.main.bundleURL) }
                    .buttonStyle(.link)
            }

            HStack(spacing: 6) {
                Text("¿Ya lo activaste y sigue igual?").foregroundStyle(.secondary)
                Button("Reabrir CleanOrbit") { OrbitDesktopActions.relaunch() }
                    .buttonStyle(.link)
            }
            .font(.callout)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(OrbitTheme.accentCyan)
                .frame(width: 22, height: 22)
                .background(OrbitTheme.accentCyan.opacity(0.14), in: Circle())
            Text(text).font(.callout)
        }
        .accessibilityElement(children: .combine)
    }
}
