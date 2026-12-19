import OrbitDomain
import SwiftUI

/// Vista del Desinstalador Real de Aplicaciones y Cazador de Residuos Huérfanos.
public struct AppUninstallerView: View {
    @Bindable private var viewModel: UninstallerViewModel
    @State private var selectedTab: Tab = .installedApps
    @State private var appPendingConfirmation: InstalledAppRecord?

    private enum Tab: String, CaseIterable, Identifiable {
        case installedApps = "Aplicaciones instaladas"
        case orphanedLeftovers = "Residuos huérfanos"
        var id: String { rawValue }
    }

    public init(viewModel: UninstallerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection

            if let message = viewModel.feedbackMessage {
                Text(message)
                    .font(.caption.weight(.medium))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(OrbitTheme.safeGreen.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            }

            if viewModel.isLoading {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Analizando aplicaciones y rastreando residuos ocultos en ~/Library...")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else {
                switch selectedTab {
                case .installedApps:
                    installedAppsList
                case .orphanedLeftovers:
                    orphansList
                }
            }
        }
        .padding(24)
        .navigationTitle("Aplicaciones y Residuos")
        .task {
            if viewModel.apps.isEmpty {
                await viewModel.refreshInventory()
            }
        }
        .confirmationDialog(
            "¿Enviar aplicación y todos sus datos asociados a la Papelera?",
            isPresented: Binding(
                get: { appPendingConfirmation != nil },
                set: { if !$0 { appPendingConfirmation = nil } }
            ),
            presenting: appPendingConfirmation
        ) { app in
            Button("Enviar \(app.displayName) a la Papelera (\(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes)))", role: .destructive) {
                Task { await viewModel.uninstallAppCompletely(app) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { app in
            Text("Se moverán a la Papelera tanto '\(app.displayName).app' como \(app.supportURLs.count) carpetas ocultas asociadas en tu Biblioteca.")
        }
    }

    private var headerSection: some View {
        HStack(spacing: 16) {
            Picker("Modo", selection: $selectedTab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 380)

            if selectedTab == .installedApps {
                TextField("Buscar aplicación...", text: $viewModel.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
            }

            Spacer()

            Button {
                Task { await viewModel.refreshInventory() }
            } label: {
                Label("Actualizar", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
        }
    }

    private var installedAppsList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(viewModel.filteredApps) { app in
                    HStack(spacing: 14) {
                        Image(systemName: "app.badge.checkmark")
                            .font(.title2)
                            .foregroundStyle(OrbitTheme.accentIndigo)
                            .frame(width: 38, height: 38)
                            .background(OrbitTheme.orbitGradient.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(app.displayName)
                                    .font(.subheadline.weight(.semibold))
                                if let version = app.version {
                                    Text("v\(version)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if app.isCurrentlyRunning {
                                    Text("Abierta")
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(OrbitTheme.reviewAmber.opacity(0.16), in: Capsule())
                                        .foregroundStyle(OrbitTheme.reviewAmber)
                                }
                            }
                            Text("App: \(OrbitByteFormatter.string(fromBytes: app.appBundleBytes)) · Datos ocultos en Library: \(OrbitByteFormatter.string(fromBytes: app.supportBytes)) (\(app.supportURLs.count) rutas)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes))
                            .font(.system(.callout, design: .rounded, weight: .bold))

                        if app.isSystemOrProtected {
                            SafetyBadgeView(level: .protected)
                        } else {
                            Button("Desinstalar limpia") {
                                appPendingConfirmation = app
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(app.isCurrentlyRunning)
                        }
                    }
                    .padding(14)
                    .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var orphansList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Archivos olvidados por aplicaciones que ya borraste en el pasado.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.selectedOrphansBytes > 0 {
                    Button {
                        Task { await viewModel.cleanSelectedOrphans() }
                    } label: {
                        Label("Enviar residuos a Papelera (\(OrbitByteFormatter.string(fromBytes: viewModel.selectedOrphansBytes)))", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrbitTheme.safeGreen)
                }
            }

            if viewModel.orphanedLeftovers.isEmpty {
                Text("¡Excelente! No se detectaron residuos huérfanos de aplicaciones desinstaladas.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 32)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.orphanedLeftovers) { orphan in
                            HStack(spacing: 12) {
                                Button {
                                    viewModel.toggleOrphan(orphan.id)
                                } label: {
                                    Image(systemName: orphan.isSelected ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(orphan.isSelected ? OrbitTheme.accentCyan : .secondary)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Restos de \(orphan.suspectedAppName)")
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(orphan.locationKind) · \(orphan.identifierHint)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text(OrbitByteFormatter.string(fromBytes: orphan.allocatedBytes))
                                    .font(.system(.callout, design: .rounded, weight: .semibold))

                                Button("Ver en Finder") {
                                    OrbitDesktopActions.revealInFinder(orphan.url)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                            .padding(12)
                            .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
    }
}
