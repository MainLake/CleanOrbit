import Foundation
@testable import OrbitDomain
import Testing

private struct AllowAll: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct Running: RunningAppsProvider {
    var apps: [String: String] = [:]
    func runningApplicationsByBundleID() -> [String: String] { apps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

/// Mueve lo que existe; lo que falta no da ni registro ni fallo, como la Papelera real.
private actor Disk: TrashService {
    private(set) var moved: [String] = []
    let missing: Set<String>
    init(missing: Set<String> = []) { self.missing = missing }
    func moveToTrash(urls: [URL]) -> TrashBatchResult {
        let found = urls.filter { !missing.contains($0.lastPathComponent) }
        moved += found.map(\.lastPathComponent)
        return TrashBatchResult(trashedURLs: found, failures: [])
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

@Suite("OrbitDomain — Elementos dentro de otros")
struct NestedItemsTests {
    private func item(_ path: String, _ bytes: Int64, bundleID: String? = nil) -> CleanupItem {
        var item = CleanupItem(
            ruleID: "r", title: URL(fileURLWithPath: path).lastPathComponent, humanExplanation: "", consequenceNote: "",
            url: URL(fileURLWithPath: path), allocatedBytes: bytes, fileCount: 1, category: .largeOldFiles,
            safetyLevel: .reviewRequired, associatedBundleIdentifier: bundleID
        )
        item.isSelected = true
        return item
    }

    @Test("El tamaño de lo que está dentro no se cuenta dos veces")
    func subtractsNestedSizes() {
        let result = CleanupItem.withoutDoubleCounting([
            item("/d/demo", 120), item("/d/demo/web/node_modules", 60), item("/d/demo/web/node_modules/.cache", 10), item("/d/demo2", 5)
        ])
        #expect(result.reduce(0) { $0 + $1.allocatedBytes } == 125)
        #expect(result.first { $0.title == "demo" }?.allocatedBytes == 60)
        #expect(CleanupItem.withoutDoubleCounting([item("/d/a", 60), item("/d/a/node_modules", 60)]).map(\.title) == ["node_modules"])
    }

    @Test("Lo de dentro se mueve antes que la carpeta que lo contiene")
    func movesInnerFirst() async {
        let disk = Disk()
        let useCase = ExecuteCleanupUseCase(safetyValidator: AllowAll(), trashService: disk, runningAppsProvider: Running())
        let result = await useCase.execute(items: [item("/d/demo", 60), item("/d/otro", 9), item("/d/demo/node_modules", 60)])
        #expect(await disk.moved == ["node_modules", "demo", "otro"])
        #expect(result.cleanedItemIDs.count == 3)
    }

    @Test("Si algo ya no está, se dice")
    func explainsMissingItems() async {
        let useCase = ExecuteCleanupUseCase(
            safetyValidator: AllowAll(), trashService: Disk(missing: ["demo"]), runningAppsProvider: Running()
        )
        let result = await useCase.execute(items: [item("/d/demo", 60)])
        #expect(result.cleanedItemIDs.isEmpty)
        #expect(result.failures.count == 1)
    }

    @Test("Nunca pide cerrar macOS")
    func neverAsksToCloseMacOS() async {
        let apps = Running(apps: ["com.apple.passd": CleanupItem.systemProcessName])
        let useCase = ExecuteCleanupUseCase(safetyValidator: AllowAll(), trashService: Disk(), runningAppsProvider: apps)
        let result = await useCase.execute(items: [item("/d/x", 1, bundleID: "com.apple.passd")])
        #expect(result.skippedReasons.count == 1)
        #expect(result.skippedReasons.first?.contains("cierra") == false)
    }

    @Test("Reconoce la app abierta dueña de una carpeta elegida en el mapa", arguments: [
        ("Caches/Google", "Google Chrome"), ("Caches/Google/Chrome/Default", "Google Chrome"),
        ("Caches/com.google.Chrome", "Google Chrome"), ("Caches/com.acme.notes.ShipIt", "Notas"),
        ("Caches/com.apple.passd", "macOS"), ("Caches/com.otra.app", nil), ("Caches/Goo", nil), ("Mail/Google", nil)
    ] as [(String, String?)])
    func findsOwner(folder: String, expected: String?) {
        let running = ["com.google.Chrome": "Google Chrome", "com.acme.notes": "Notas", "com.apple.passd": "macOS"]
        let url = URL(fileURLWithPath: "/Users/ana/Library/\(folder)")
        #expect(RunningAppMatcher.appName(usingDataAt: url, runningApps: running) == expected)
    }
}
