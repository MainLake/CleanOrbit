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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selectedTab != .terminalTools {
                FeedbackBar(
                    message: viewModel.feedbackMessage, isWarning: viewModel.feedbackIsWarning, isBusy: viewModel.isUndoing,
                    onUndo: viewModel.canUndo ? { Task { await viewModel.undoLast() } } : nil,
                    onDismiss: viewModel.dismissFeedback
                )
            }
        }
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
            if app.supportURLs.isEmpty {
                Button("Enviar \(app.displayName) a la Papelera (\(OrbitByteFormatter.string(fromBytes: app.appBundleBytes)))", role: .destructive) {
                    Task { await viewModel.uninstall(app, removingData: false) }
                }
            } else {
                Button("Quitar solo la app (\(OrbitByteFormatter.string(fromBytes: app.appBundleBytes)))") {
                    Task { await viewModel.uninstall(app, removingData: false) }
                }
                Button("Quitar la app y sus datos (\(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes)))", role: .destructive) {
                    Task { await viewModel.uninstall(app, removingData: true) }
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { app in
            if app.supportURLs.isEmpty {
                Text("«\(app.displayName)» irá a la Papelera. Puedes deshacerlo en Historial.")
            } else {
                Text("«\(app.displayName)» ocupa \(OrbitByteFormatter.string(fromBytes: app.appBundleBytes)) y sus datos ocupan \(OrbitByteFormatter.string(fromBytes: app.supportBytes)).\n\nLos datos pueden incluir documentos, partidas guardadas, proyectos o bases de datos que creaste con ella. Si quitas solo la app, sus datos se quedan en tu Mac.\n\nLo que quites irá a la Papelera. Puedes deshacerlo en Historial mientras no la vacíes.")
            }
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
                        folder: viewModel.distinguishingFolder(of: app),
                        onCloseApp: { Task { await viewModel.closeAppGracefully(app) } },
                        onRequestUninstall: { appPendingConfirmation = app }
                    )
                }
            }
        }
    }
}
