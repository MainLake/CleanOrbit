import AppKit
import OrbitDomain
import SwiftUI

/// Explorador visual interactivo Space Map con mosaico proporcional y lista navegable.
public struct SpaceMapView: View {
    private var viewModel: SpaceMapViewModel

    public init(viewModel: SpaceMapViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerBar

            if let banner = viewModel.statusBanner {
                Text(banner)
                    .font(.caption.weight(.medium))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(OrbitTheme.accentCyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            }

            if viewModel.isLoading {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Analizando carpetas en paralelo en APFS...")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else if let root = viewModel.currentRootNode {
                if !root.children.isEmpty {
                    SpaceLensBlocksView(
                        nodes: root.children,
                        totalBytes: root.allocatedBytes,
                        onSelectNode: { viewModel.navigate(to: $0.url) }
                    )
                }

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(root.children) { child in
                            SpaceNodeRowView(
                                node: child,
                                parentTotalBytes: max(1, root.allocatedBytes),
                                onDrillDown: { if child.isDirectory { viewModel.navigate(to: child.url) } },
                                onMoveToTrash: { Task { await viewModel.moveNodeToTrash(child) } }
                            )
                        }
                    }
                    .padding(.bottom, 16)
                }
            } else {
                Spacer()
            }
        }
        .padding(24)
        .navigationTitle("Space Map")
        .onAppear {
            viewModel.loadInitialHome()
        }
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mapa Visual de Almacenamiento")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("Explora visualmente dónde están tus gigabytes. Tus documentos y fotos están protegidos contra borrado accidental.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: chooseCustomFolder) {
                    Label("Elegir carpeta...", systemImage: "folder.badge.gearshape")
                }
                .buttonStyle(.bordered)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(viewModel.breadcrumbs.enumerated()), id: \.element) { idx, crumbURL in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button(crumbURL.lastPathComponent.isEmpty ? "Disco" : crumbURL.lastPathComponent) {
                            viewModel.navigate(to: crumbURL)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Analizar carpeta"
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.navigate(to: url, resetBreadcrumbs: true)
        }
    }
}

private struct SpaceNodeRowView: View {
    let node: SpaceNode
    let parentTotalBytes: Int64
    let onDrillDown: () -> Void
    let onMoveToTrash: () -> Void

    var body: some View {
        let fraction = min(1.0, max(0.02, Double(node.allocatedBytes) / Double(parentTotalBytes)))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AppIconBadgeView(fileURL: node.url, fallbackSymbol: node.isDirectory ? "folder.fill" : "doc.fill", size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(node.name).font(.subheadline.weight(.semibold))
                        SafetyBadgeView(level: node.safetyLevel)
                    }
                    if let hint = node.humanHint {
                        Text(hint).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))
                    .font(.system(.callout, design: .rounded, weight: .bold))

                Button { OrbitDesktopActions.revealInFinder(node.url) } label: {
                    Image(systemName: "magnifyingglass.circle")
                }
                .buttonStyle(.borderless)
                .help("Mostrar en Finder")

                if node.safetyLevel != .protected {
                    Button(role: .destructive, action: onMoveToTrash) { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Enviar a la Papelera")
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule().fill(OrbitTheme.orbitGradient).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 5)
        }
        .padding(12)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if node.isDirectory { onDrillDown() } }
    }
}
