import AppKit
import OrbitDomain
import OrbitInfrastructure
import OrbitUI
import SwiftUI

/// Composition Root: Único lugar donde se ensamblan las dependencias concretas.
@MainActor
final class AppCompositionRoot {
    let shellViewModel: OrbitShellViewModel
    let smartCleanViewModel: CleanScanViewModel
    let deepCleanViewModel: CleanScanViewModel
    let spaceMapViewModel: SpaceMapViewModel
    let uninstallerViewModel: UninstallerViewModel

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

        self.smartCleanViewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: runScanUseCase,
            executeCleanupUseCase: executeCleanupUseCase,
            runningAppsProvider: runningAppsProvider,
            onStorageChanged: refreshDiskCallback
        )
        self.deepCleanViewModel = CleanScanViewModel(
            mode: .deepClean,
            runScanUseCase: runScanUseCase,
            executeCleanupUseCase: executeCleanupUseCase,
            runningAppsProvider: runningAppsProvider,
            onStorageChanged: refreshDiskCallback
        )
        self.spaceMapViewModel = SpaceMapViewModel(
            scanner: spaceMapScanner,
            safetyValidator: pathGuard,
            trashService: trashService,
            homeDirectory: home,
            onStorageChanged: refreshDiskCallback
        )
        self.uninstallerViewModel = UninstallerViewModel(
            inventoryScanner: appInventoryScanner,
            safetyValidator: pathGuard,
            trashService: trashService,
            runningAppsProvider: runningAppsProvider,
            onStorageChanged: refreshDiskCallback
        )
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
                smartCleanViewModel: container.smartCleanViewModel,
                deepCleanViewModel: container.deepCleanViewModel,
                spaceMapViewModel: container.spaceMapViewModel,
                uninstallerViewModel: container.uninstallerViewModel
            )
        }
        .windowResizability(.contentMinSize)
    }
}
