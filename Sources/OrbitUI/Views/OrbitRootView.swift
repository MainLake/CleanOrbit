import Observation
import OrbitDomain
import SwiftUI

/// Secciones principales de navegación lateral (máximo 4 módulos claros sin saturación).
public enum OrbitSection: String, CaseIterable, Identifiable {
    case smartClean
    case deepClean
    case spaceMap
    case uninstaller

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartClean: return "Smart Clean"
        case .deepClean: return "Limpieza Profunda"
        case .spaceMap: return "Space Map"
        case .uninstaller: return "Aplicaciones"
        }
    }

    public var subtitle: String {
        switch self {
        case .smartClean: return "Rápido y 100% seguro"
        case .deepClean: return "Datos del sistema"
        case .spaceMap: return "Mapa visual de disco"
        case .uninstaller: return "Desinstalador y restos"
        }
    }

    public var symbolName: String {
        switch self {
        case .smartClean: return "sparkles"
        case .deepClean: return "magnifyingglass.circle"
        case .spaceMap: return "chart.pie"
        case .uninstaller: return "square.stack.3d.up.slash"
        }
    }
}

/// Estado global ligero de barra lateral (métricas de disco y permiso de Acceso Total al Disco).
@MainActor
@Observable
public final class OrbitShellViewModel {
    public var selectedSection: OrbitSection = .smartClean
    public private(set) var diskOverview: DiskOverview?
    public private(set) var hasFullDiskAccess = true
    public var isPermissionBannerDismissed = false

    private let diskMetricsProvider: any DiskMetricsProvider

    public init(diskMetricsProvider: any DiskMetricsProvider) {
        self.diskMetricsProvider = diskMetricsProvider
    }

    public func refreshSystemStatus() async {
        hasFullDiskAccess = diskMetricsProvider.hasFullDiskAccess()
        if let metrics = try? await diskMetricsProvider.fetchStartupDiskOverview() {
            diskOverview = metrics
        }
    }
}

/// Ventana principal de CleanOrbit.
public struct OrbitRootView: View {
    @Bindable private var shellViewModel: OrbitShellViewModel
    private let smartCleanViewModel: CleanScanViewModel
    private let deepCleanViewModel: CleanScanViewModel
    private let spaceMapViewModel: SpaceMapViewModel
    private let uninstallerViewModel: UninstallerViewModel

    public init(
        shellViewModel: OrbitShellViewModel,
        smartCleanViewModel: CleanScanViewModel,
        deepCleanViewModel: CleanScanViewModel,
        spaceMapViewModel: SpaceMapViewModel,
        uninstallerViewModel: UninstallerViewModel
    ) {
        self.shellViewModel = shellViewModel
        self.smartCleanViewModel = smartCleanViewModel
        self.deepCleanViewModel = deepCleanViewModel
        self.spaceMapViewModel = spaceMapViewModel
        self.uninstallerViewModel = uninstallerViewModel
    }

    public var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 230, ideal: 248, max: 280)
        } detail: {
            VStack(spacing: 0) {
                if !shellViewModel.hasFullDiskAccess && !shellViewModel.isPermissionBannerDismissed {
                    fullDiskAccessHelperBanner
                }
                detailDestination
            }
        }
        .frame(minWidth: 940, minHeight: 620)
        .task {
            await shellViewModel.refreshSystemStatus()
        }
    }

    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(OrbitTheme.orbitGradient)
                        .frame(width: 32, height: 32)
                    Image(systemName: "globe.americas.fill")
                        .foregroundStyle(.white)
                        .font(.callout)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("CleanOrbit")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text("Open Source macOS Care")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            List(OrbitSection.allCases, selection: $shellViewModel.selectedSection) { section in
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(section.title)
                            .font(.subheadline.weight(.medium))
                        Text(section.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: section.symbolName)
                        .foregroundStyle(OrbitTheme.accentCyan)
                }
                .padding(.vertical, 3)
                .tag(section)
            }
            .listStyle(.sidebar)

            if let overview = shellViewModel.diskOverview {
                DiskOverviewCardView(overview: overview)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
    }

    private var fullDiskAccessHelperBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(OrbitTheme.accentCyan)

            VStack(alignment: .leading, spacing: 2) {
                Text("Activa el Acceso Total al Disco para una limpieza profunda completa")
                    .font(.caption.weight(.semibold))
                Text("macOS protege algunas cachés de Safari y del sistema hasta que autorices a CleanOrbit en Ajustes > Privacidad.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Abrir Ajustes") {
                OrbitDesktopActions.openFullDiskAccessSettings()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button {
                shellViewModel.isPermissionBannerDismissed = true
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(OrbitTheme.accentIndigo.opacity(0.12))
    }

    @ViewBuilder
    private var detailDestination: some View {
        switch shellViewModel.selectedSection {
        case .smartClean:
            ScanDashboardView(viewModel: smartCleanViewModel)
        case .deepClean:
            ScanDashboardView(viewModel: deepCleanViewModel)
        case .spaceMap:
            SpaceMapView(viewModel: spaceMapViewModel)
        case .uninstaller:
            AppUninstallerView(viewModel: uninstallerViewModel)
        }
    }
}
