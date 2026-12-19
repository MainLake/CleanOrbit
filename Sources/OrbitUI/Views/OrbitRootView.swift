import OrbitDomain
import SwiftUI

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
            OrbitSidebarView(shellViewModel: shellViewModel)
                .navigationSplitViewColumnWidth(min: 230, ideal: 248, max: 280)
        } detail: {
            VStack(spacing: 0) {
                if !shellViewModel.hasFullDiskAccess && !shellViewModel.isPermissionBannerDismissed {
                    fullDiskAccessHelperBanner
                }
                detailDestination
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .task {
            await shellViewModel.refreshSystemStatus()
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
                Text("macOS protege cachés de Safari y contenedores hasta que autorices a CleanOrbit en Ajustes > Privacidad.")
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
                Image(systemName: "xmark").font(.caption)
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
