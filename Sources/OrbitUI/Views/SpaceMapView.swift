import AppKit
import OrbitDomain
import SwiftUI

/// Mapa del disco con mosaico proporcional y lista navegable.
public struct SpaceMapView: View {
    private var viewModel: SpaceMapViewModel
    @State private var nodePendingTrash: SpaceNode?

    public init(viewModel: SpaceMapViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerBar

            if viewModel.isLoading {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.07))
                            Capsule().fill(OrbitTheme.orbitGradient).frame(width: 260 * viewModel.loadProgress)
                        }
                        .frame(width: 260, height: 6)
                        .accessibilityHidden(true)
                        Text("Midiendo tus carpetas: \(Int(viewModel.loadProgress * 100)) %")
                            .monospacedDigit()
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else if let root = viewModel.currentRootNode {
                if root.children.isEmpty && root.unreadableChildNames.isEmpty {
                    ContentUnavailableView("Esta carpeta está vacía", systemImage: "folder")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !root.children.isEmpty {
                    SpaceLensBlocksView(
                        nodes: root.children,
                        totalBytes: root.allocatedBytes,
                        onSelectNode: { viewModel.navigate(to: $0.url) }
                    )
                }

                if !root.unreadableChildNames.isEmpty {
                    Text("macOS bloqueó estas carpetas y no están en el total: \(root.unreadableChildNames.joined(separator: ", ")).")
                        .font(.caption)
                        .foregroundStyle(OrbitTheme.reviewAmber)
                }

                if !root.children.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(root.children) { child in
                                SpaceNodeRowView(
                                    node: child,
                                    parentTotalBytes: max(1, root.allocatedBytes),
                                    removal: viewModel.removals[child.url],
                                    onDrillDown: { if child.isDirectory { viewModel.navigate(to: child.url) } },
                                    onMoveToTrash: { nodePendingTrash = child }
                                )
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .id(root.url)
                }
            } else if let reason = viewModel.statusBanner {
                ContentUnavailableView {
                    Label("Carpeta bloqueada", systemImage: "lock.fill")
                } description: {
                    Text(reason)
                } actions: {
                    Button("Abrir Ajustes") { OrbitDesktopActions.openFullDiskAccessSettings() }
                }
            } else {
                Spacer()
            }
        }
        .padding(24)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.currentRootNode != nil {
                FeedbackBar(
                    message: viewModel.statusBanner, isWarning: viewModel.bannerIsWarning, isBusy: viewModel.isUndoing,
                    onUndo: viewModel.canUndo ? { Task { await viewModel.undoLast() } } : nil,
                    onDismiss: viewModel.dismissBanner
                )
            }
        }
        .navigationTitle("Mapa del disco")
        .onAppear {
            viewModel.loadInitialHome()
        }
        .confirmationDialog(
            "¿Enviar a la Papelera?",
            isPresented: Binding(
                get: { nodePendingTrash != nil },
                set: { if !$0 { nodePendingTrash = nil } }
            ),
            presenting: nodePendingTrash
        ) { node in
            Button("Enviar «\(node.displayName)» a la Papelera", role: .destructive) {
                Task { await viewModel.moveNodeToTrash(node) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { node in
            SpaceRemovalMessage(node: node, removal: viewModel.removals[node.url])
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mapa del disco")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("Abre una carpeta para ver qué contiene. Lo que quites va a la Papelera.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: chooseCustomFolder) {
                    Label("Elegir carpeta…", systemImage: "folder")
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 8) {
                Button("Subir", systemImage: "chevron.left", action: viewModel.goUp)
                    .disabled(!viewModel.canGoUp)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Volver a la carpeta anterior (⌘[)")
                breadcrumbBar
                Button("Volver a medir", systemImage: "arrow.clockwise", action: viewModel.remeasureCurrentFolder)
                    .labelStyle(.iconOnly)
                    .disabled(viewModel.isLoading)
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Volver a medir esta carpeta (⌘R)")
            }
            .controlSize(.small)
        }
    }

    private var breadcrumbBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(viewModel.breadcrumbs.enumerated()), id: \.element) { idx, crumbURL in
                    if idx > 0 {
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Button(HomeFolderName.display(for: crumbURL, home: SpaceNode.home)) {
                        viewModel.navigate(to: crumbURL)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Analizar carpeta")
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.navigate(to: url, resetBreadcrumbs: true)
        }
    }
}
