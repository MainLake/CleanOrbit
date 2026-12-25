import AppKit
import OrbitDomain
import SwiftUI

/// Ventana principal de CleanOrbit.
public struct OrbitRootView: View {
    @Bindable private var shellViewModel: OrbitShellViewModel
    private let onboardingViewModel: OnboardingViewModel
    private let recoveryViewModel: RecoveryViewModel
    private let smartCleanViewModel: CleanScanViewModel
    private let deepCleanViewModel: CleanScanViewModel
    private let spaceMapViewModel: SpaceMapViewModel
    private let uninstallerViewModel: UninstallerViewModel
    private let historyViewModel: CleanupHistoryViewModel
    private let historySaveStatus: HistorySaveStatusViewModel

    public init(
        shellViewModel: OrbitShellViewModel,
        onboardingViewModel: OnboardingViewModel,
        recoveryViewModel: RecoveryViewModel,
        smartCleanViewModel: CleanScanViewModel,
        deepCleanViewModel: CleanScanViewModel,
        spaceMapViewModel: SpaceMapViewModel,
        uninstallerViewModel: UninstallerViewModel,
        historyViewModel: CleanupHistoryViewModel,
        historySaveStatus: HistorySaveStatusViewModel
    ) {
        self.shellViewModel = shellViewModel
        self.onboardingViewModel = onboardingViewModel
        self.recoveryViewModel = recoveryViewModel
        self.smartCleanViewModel = smartCleanViewModel
        self.deepCleanViewModel = deepCleanViewModel
        self.spaceMapViewModel = spaceMapViewModel
        self.uninstallerViewModel = uninstallerViewModel
        self.historyViewModel = historyViewModel
        self.historySaveStatus = historySaveStatus
    }

    public var body: some View {
        Group {
            // Ocupa la ventana en vez de ser emergente: una emergente impediría el "Salir y volver a abrir" de macOS.
            if onboardingViewModel.isPresented {
                OnboardingView(viewModel: onboardingViewModel, shellViewModel: shellViewModel) {
                    shellViewModel.selectedSection = .recovery
                    Task { await recoveryViewModel.start() }
                }
            } else {
                mainLayout
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .task {
            await shellViewModel.refreshSystemStatus()
        }
        // Al volver de Ajustes el permiso, o el espacio libre, pueden haber cambiado.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await shellViewModel.refreshSystemStatus() }
        }
    }

    private var mainLayout: some View {
        NavigationSplitView {
            OrbitSidebarView(shellViewModel: shellViewModel)
                .navigationSplitViewColumnWidth(min: 230, ideal: 248, max: 280)
        } detail: {
            VStack(spacing: 0) {
                if !shellViewModel.hasFullDiskAccess && !shellViewModel.isPermissionBannerDismissed {
                    fullDiskAccessHelperBanner
                }
                if let warning = historySaveStatus.warning {
                    FeedbackNoticeView(message: warning, isWarning: true)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                }
                detailDestination
            }
        }
    }

    private var fullDiskAccessHelperBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(OrbitTheme.accentCyan)

            VStack(alignment: .leading, spacing: 2) {
                Text("Falta el Acceso total al disco")
                    .font(.caption.weight(.semibold))
                Text("macOS bloqueará algunas carpetas y te pedirá permiso para otras.")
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
                Image(systemName: "xmark").font(.caption).iconHitArea()
            }
            .buttonStyle(.plain)
            .help("Ocultar este aviso")
            .accessibilityLabel("Ocultar este aviso")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(OrbitTheme.accentIndigo.opacity(0.12))
    }

    @ViewBuilder
    private var detailDestination: some View {
        switch shellViewModel.selectedSection {
        case .recovery:
            RecoveryView(viewModel: recoveryViewModel)
        case .smartClean:
            ScanDashboardView(viewModel: smartCleanViewModel)
        case .deepClean:
            ScanDashboardView(viewModel: deepCleanViewModel)
        case .spaceMap:
            SpaceMapView(viewModel: spaceMapViewModel)
        case .uninstaller:
            AppUninstallerView(viewModel: uninstallerViewModel)
        case .history:
            CleanupHistoryView(viewModel: historyViewModel)
        }
    }
}
