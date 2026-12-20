import Foundation
import OrbitDomain
import OrbitUI
import Testing

private final class MutableRunningAppsStub: RunningAppsProvider, @unchecked Sendable {
    var openApps: [String: String] = ["com.google.Chrome": "Google Chrome"]

    func runningApplicationsByBundleID() -> [String: String] {
        openApps
    }

    func terminateGracefully(bundleIdentifier: String) async -> Bool {
        openApps.removeValue(forKey: bundleIdentifier)
        return true
    }
}

private struct ViewModelStubValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.safeAuto) }
    func isInsideUserTrash(_ url: URL) -> Bool { url.path.contains("/.Trash/") }
    func classify(url: URL) -> SafetyLevel { .safeAuto }
}

private struct ViewModelStubRule: ScannerRule {
    let id = "vm.rule"
    let displayName = "Caché de Chrome"
    let category: CleanupCategory = .browserCaches
    let supportedModes: Set<ScanMode> = [.smartClean]

    func scan(context: ScanContext) async -> [CleanupItem] {
        [
            CleanupItem(
                ruleID: id,
                title: "Caché web de Google Chrome",
                humanExplanation: "Temp",
                consequenceNote: "Seguro",
                url: URL(fileURLWithPath: "/tmp/vm/Caches/Chrome"),
                allocatedBytes: 80_000_000,
                fileCount: 20,
                category: .browserCaches,
                safetyLevel: .safeAuto,
                associatedBundleIdentifier: "com.google.Chrome"
            )
        ]
    }
}

private actor ViewModelTrashStub: TrashService {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        let records = urls.map {
            TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/tmp/vm/.Trash/\($0.lastPathComponent)"))
        }
        return TrashBatchResult(records: records, failures: [])
    }

    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        TrashBatchResult(trashedURLs: targets.map(\.url), failures: [])
    }
}

@Suite("OrbitUI — CleanScanViewModel UX Flow")
struct CleanScanViewModelTests {

    @MainActor
    @Test("Flujo completo UX: escanear -> cerrar app abierta en 1 clic -> limpiar a Papelera -> liberar espacio físico")
    func endToEndViewModelCleanupFlow() async throws {
        let appsStub = MutableRunningAppsStub()
        let validator = ViewModelStubValidator()
        let trashStub = ViewModelTrashStub()
        let home = URL(fileURLWithPath: "/tmp/vm")

        let scanUC = RunScanUseCase(
            rules: [ViewModelStubRule()],
            safetyValidator: validator,
            runningAppsProvider: appsStub,
            homeDirectory: home
        )
        let cleanUC = ExecuteCleanupUseCase(
            safetyValidator: validator,
            trashService: trashStub,
            runningAppsProvider: appsStub
        )

        var storageRefreshCount = 0
        let vm = CleanScanViewModel(
            mode: .smartClean,
            runScanUseCase: scanUC,
            executeCleanupUseCase: cleanUC,
            runningAppsProvider: appsStub,
            onStorageChanged: { storageRefreshCount += 1 }
        )

        vm.startScan()
        for _ in 0..<30 where vm.report == nil {
            try? await Task.sleep(for: .milliseconds(20))
        }

        let initialItem = try #require(vm.report?.items.first)
        #expect(initialItem.isAppCurrentlyRunning)
        #expect(!initialItem.isSelected)

        // Usuario pulsa "Cerrar y marcar"
        await vm.closeRunningAppAndSelect(initialItem.id)
        let updatedItem = try #require(vm.report?.items.first)
        #expect(!updatedItem.isAppCurrentlyRunning)
        #expect(updatedItem.isSelected)

        // Usuario pulsa "Limpiar" -> va a Papelera
        await vm.performCleanup()
        let afterMove = try #require(vm.lastCleanupResult)
        #expect(afterMove.bytesPendingInTrash == 80_000_000)
        #expect(storageRefreshCount == 1)

        // Usuario pulsa "Liberar 80 MB ahora" -> vacía lo recién enviado a Papelera
        await vm.emptyPendingTrashNow()
        let afterPurge = try #require(vm.lastCleanupResult)
        #expect(afterPurge.bytesPendingInTrash == 0)
        #expect(afterPurge.physicallyFreedBytes == 80_000_000)
        #expect(storageRefreshCount == 2)
    }
}
