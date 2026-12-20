import AppKit
import OrbitDomain
import OrbitInfrastructure
import OrbitUI
import SwiftUI

/// Composition Root: Único lugar donde se ensamblan las dependencias concretas.
@MainActor
final class AppCompositionRoot {
    let shellViewModel: OrbitShellViewModel
    let onboardingViewModel = OnboardingViewModel(store: UserDefaultsOnboardingStore())
    let updates = UpdateNoticeAssembly()
    let recoveryViewModel: RecoveryViewModel
    let smartCleanViewModel: CleanScanViewModel
    let deepCleanViewModel: CleanScanViewModel
    let spaceMapViewModel: SpaceMapViewModel
    let uninstallerViewModel: UninstallerViewModel
    let historyViewModel: CleanupHistoryViewModel

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pathGuard = SystemPathGuard(homeDirectory: home)
        let diskProvider = MacDiskMetricsProvider()
        let trashService = WorkspaceTrashService(homeDirectory: home)
        let runningAppsProvider = WorkspaceRunningAppsProvider()
        let rules = DefaultRulesCatalog.makeAllRules()

        let runScanUseCase = RunScanUseCase(
            rules: rules,
            safetyValidator: pathGuard,
            runningAppsProvider: runningAppsProvider,
            homeDirectory: home
        )
        let executeCleanupUseCase = ExecuteCleanupUseCase(
            safetyValidator: pathGuard,
            trashService: trashService,
            runningAppsProvider: runningAppsProvider
        )
        let history = CleanupHistoryUseCase(
            store: FileCleanupHistoryStore(homeDirectory: home),
            restorer: WorkspaceTrashRestorer(homeDirectory: home)
        )
        let spaceMapScanner = APFSSpaceMapScanner(safetyValidator: pathGuard)
        let appInventoryScanner = MacAppInventoryScanner(
            homeDirectory: home,
            runningAppsProvider: runningAppsProvider
        )

        let shellVM = OrbitShellViewModel(diskMetricsProvider: diskProvider)
        self.shellViewModel = shellVM

        let refreshDiskCallback: @MainActor () async -> Void = { [weak shellVM] in
            await shellVM?.refreshSystemStatus()
        }

        let smartCleanVM = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: runScanUseCase,
            executeCleanupUseCase: executeCleanupUseCase,
            runningAppsProvider: runningAppsProvider,
            history: history,
            onStorageChanged: refreshDiskCallback
        )
        let insightsVM = StorageInsightsViewModel(
            provider: MacStorageInsightsProvider(homeDirectory: home),
            trashFile: TrashPersonalFileUseCase(safetyValidator: pathGuard, trashService: trashService, history: history),
            onStorageChanged: refreshDiskCallback
        )
        let deepCleanVM = CleanScanViewModel(
            mode: .deepClean,
            runScanUseCase: runScanUseCase,
            executeCleanupUseCase: executeCleanupUseCase,
            runningAppsProvider: runningAppsProvider,
            insights: insightsVM,
            history: history,
            onStorageChanged: refreshDiskCallback
        )
        let recoveryVM = RecoveryViewModel(
            scan: deepCleanVM,
            history: history,
            executeCleanupUseCase: executeCleanupUseCase,
            diskMetricsProvider: diskProvider,
            onStorageChanged: refreshDiskCallback
        )
        let spaceMapVM = SpaceMapViewModel(
            scanner: spaceMapScanner,
            safetyValidator: pathGuard,
            trashService: trashService,
            homeDirectory: home,
            history: history,
            onStorageChanged: refreshDiskCallback
        )
        let toolScanner = MacTerminalToolScanner(homeDirectory: home, safetyValidator: pathGuard)
        let terminalToolsVM = TerminalToolsViewModel(
            scanner: toolScanner,
            uninstallTool: UninstallTerminalToolUseCase(
                scanner: toolScanner, agentController: LaunchAgentController(),
                safetyValidator: pathGuard, trashService: trashService, history: history
            ),
            onStorageChanged: refreshDiskCallback
        )
        let uninstallerVM = UninstallerViewModel(
            inventoryScanner: appInventoryScanner,
            safetyValidator: pathGuard,
            trashService: trashService,
            runningAppsProvider: runningAppsProvider,
            terminalTools: terminalToolsVM,
            history: history,
            onStorageChanged: refreshDiskCallback
        )
        self.recoveryViewModel = recoveryVM
        self.smartCleanViewModel = smartCleanVM
        self.deepCleanViewModel = deepCleanVM
        self.spaceMapViewModel = spaceMapVM
        self.uninstallerViewModel = uninstallerVM
        self.historyViewModel = CleanupHistoryViewModel(history: history) { restored in
            // Las demás pantallas no deben seguir mostrando como limpiado lo que ya volvió a su sitio.
            smartCleanVM.applyRestored(restored)
            deepCleanVM.applyRestored(restored)
            insightsVM.applyRestored(restored)
            spaceMapVM.reloadIfLoaded()
            await recoveryVM.refreshTotals()
            await refreshDiskCallback()
            await uninstallerVM.reloadIfLoaded()
        }
    }
}

final class OrbitAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct CleanOrbitApp: App {
    @NSApplicationDelegateAdaptor(OrbitAppDelegate.self) private var appDelegate
    @State private var container = AppCompositionRoot()

    var body: some Scene {
        WindowGroup("CleanOrbit") {
            OrbitRootView(
                shellViewModel: container.shellViewModel,
                onboardingViewModel: container.onboardingViewModel,
                recoveryViewModel: container.recoveryViewModel,
                smartCleanViewModel: container.smartCleanViewModel,
                deepCleanViewModel: container.deepCleanViewModel,
                spaceMapViewModel: container.spaceMapViewModel,
                uninstallerViewModel: container.uninstallerViewModel,
                historyViewModel: container.historyViewModel
            )
            .updateNotice(container.updates.noticeViewModel)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Button("Ver la bienvenida") { container.onboardingViewModel.showAgain() }
            }
            CommandGroup(before: .sidebar) {
                ForEach(Array(OrbitSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { container.shellViewModel.selectedSection = section }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
            }
        }

        Settings {
            OrbitSettingsView(viewModel: container.updates.settingsViewModel)
        }
    }
}
