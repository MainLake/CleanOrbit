import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct PermissiveValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.safeAuto) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .safeAuto }
}

private struct NoRunningApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct SlowTrash: TrashService {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private struct SlowRule: ScannerRule {
    let id = "slow"
    let displayName = "Lenta"
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean]
    func scan(context: ScanContext) async -> [CleanupItem] {
        try? await Task.sleep(for: .seconds(1))
        return []
    }
}

@MainActor
@Suite("OrbitUI — Reinicio del análisis")
struct ScanRestartTests {
    @Test("Detener y reiniciar rápido mantiene visible el análisis nuevo")
    func cancelledScanDoesNotHideTheNewOne() async throws {
        let viewModel = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: RunScanUseCase(
                rules: [SlowRule()], safetyValidator: PermissiveValidator(), runningAppsProvider: NoRunningApps(),
                homeDirectory: URL(fileURLWithPath: "/tmp/vm")
            ),
            executeCleanupUseCase: ExecuteCleanupUseCase(
                safetyValidator: PermissiveValidator(), trashService: SlowTrash(), runningAppsProvider: NoRunningApps()
            ),
            runningAppsProvider: NoRunningApps()
        )
        viewModel.startScan()
        try await Task.sleep(for: .milliseconds(50))
        viewModel.cancelScan()
        viewModel.startScan()
        try await Task.sleep(for: .milliseconds(150))
        #expect(viewModel.isScanning)
        viewModel.cancelScan()
    }
}
