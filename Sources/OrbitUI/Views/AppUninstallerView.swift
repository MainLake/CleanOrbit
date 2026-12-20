import OrbitDomain
import SwiftUI

/// Desinstalador de aplicaciones y restos de las que ya se borraron.
public struct AppUninstallerView: View {
    @Bindable private var viewModel: UninstallerViewModel
    @State private var selectedTab: Tab = .installedApps
    @State private var appPendingConfirmation: InstalledAppRecord?

    private enum Tab: String, CaseIterable, Identifiable {
        case installedApps, terminalTools, orphanedLeftovers
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .installedApps: return "Aplicaciones instaladas"
            case .terminalTools: return "Programas de terminal"
            case .orphanedLeftovers: return "Restos de apps borradas"
            }
        }
    }

    public init(viewModel: UninstallerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection

            if selectedTab != .terminalTools, let message = viewModel.feedbackMessage {
                FeedbackNoticeView(message: message, isWarning: viewModel.feedbackIsWarning)
            }

            if selectedTab == .terminalTools, let tools = viewModel.terminalTools {
                TerminalToolsListView(viewModel: tools)
            } else if viewModel.isLoading {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Midiendo tus aplicaciones y sus datos…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else if selectedTab == .installedApps {
                installedAppsList
            } else {
                OrphanedLeftoversListView(viewModel: viewModel)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle("Aplicaciones")
        .task {
            if viewModel.apps.isEmpty { await viewModel.refreshInventory() }
        }
        .confirmationDialog(
            "¿Desinstalar esta aplicación?",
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
            Text(app.supportURLs.isEmpty
                ? "«\(app.displayName)» irá a la Papelera. Puedes deshacerlo en Historial."
                : "«\(app.displayName)» y sus datos (\(OrbitCountFormatter.string(app.supportURLs.count, "carpeta", "carpetas"))) irán a la Papelera. Puedes deshacerlo en Historial.")
        }
    }

    private var headerSection: some View {
        HStack(spacing: 16) {
            Picker("Modo", selection: $selectedTab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()
            Button {
                Task {
                    if selectedTab == .terminalTools { await viewModel.terminalTools?.refresh() } else { await viewModel.refreshInventory() }
                }
            } label: {
                Label("Actualizar", systemImage: "arrow.clockwise").labelStyle(.iconOnly)
            }
            .help("Actualizar")
            .buttonStyle(.bordered)
        }
    }

    private var installedAppsList: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Buscar aplicación", text: $viewModel.searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
            installedAppsRows
        }
    }

    private var installedAppsRows: some View {
        ScrollView {
            if viewModel.filteredApps.isEmpty && !viewModel.searchQuery.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchQuery)
            }
            LazyVStack(spacing: 10) {
                ForEach(viewModel.filteredApps) { app in
                    InstalledAppRowView(
                        app: app,
                        onCloseApp: { Task { await viewModel.closeAppGracefully(app) } },
                        onRequestUninstall: { appPendingConfirmation = app }
                    )
                }
            }
        }
    }
}
