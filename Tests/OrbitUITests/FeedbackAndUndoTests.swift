import Foundation
import OrbitDomain
@testable import OrbitUI
import Testing

private struct Permissive: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct FakeTrash: TrashService {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        TrashBatchResult(records: urls.map { TrashedItemRecord(originalURL: $0, trashedURL: URL(fileURLWithPath: "/t/" + $0.lastPathComponent)) }, failures: [])
    }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private struct NoApps: RunningAppsProvider {
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct MemoryStore: CleanupHistoryStore {
    func load() async -> [CleanupHistoryEntry] { [] }
    func save(_ entries: [CleanupHistoryEntry]) async {}
}

/// Devuelve todo lo que se le pide y lo apunta.
private actor Restorer: TrashRestorer {
    private(set) var restoredPaths: [String] = []
    func itemsStillInTrash(_ items: [CleanupHistoryItem]) -> Set<UUID> { Set(items.map(\.id)) }
    func restore(_ items: [CleanupHistoryItem]) -> RestoreBatchResult {
        restoredPaths += items.map(\.originalURL.path)
        return RestoreBatchResult(restored: items, failures: [])
    }
}

private struct Folder: SpaceMapScanner {
    func scanDirectory(at rootURL: URL, maxChildrenPerLevel: Int, onProgress: @escaping @Sendable (Double) -> Void) async -> SpaceNode? {
        let file = SpaceNode(
            name: "video.mov", url: URL(fileURLWithPath: "/casa/video.mov"), allocatedBytes: 10, isDirectory: false,
            safetyLevel: .reviewRequired, children: []
        )
        return SpaceNode(name: "casa", url: rootURL, allocatedBytes: 10, isDirectory: true, safetyLevel: .reviewRequired, children: [file])
    }
}

private struct Inventory: AppInventoryScanner {
    let apps: [InstalledAppRecord]
    func scanInventory() async -> AppInventoryReport { AppInventoryReport(apps: apps, orphanedLeftovers: []) }
}

@MainActor
@Suite("OrbitUI — Avisos y «Deshacer» en cada pantalla")
struct FeedbackAndUndoTests {
    private let restorer = Restorer()
    private var history: CleanupHistoryUseCase { CleanupHistoryUseCase(store: MemoryStore(), restorer: restorer) }

    private func app(_ name: String, in folder: String) -> InstalledAppRecord {
        InstalledAppRecord(
            displayName: name, bundleIdentifier: "com.\(name)", version: nil, bundleURL: URL(fileURLWithPath: "\(folder)/\(name).app"),
            appBundleBytes: 10, supportURLs: [], supportBytes: 0, isSystemOrProtected: false, isCurrentlyRunning: false
        )
    }

    private func uninstaller(_ apps: [InstalledAppRecord]) async -> UninstallerViewModel {
        let viewModel = UninstallerViewModel(
            inventoryScanner: Inventory(apps: apps), safetyValidator: Permissive(), trashService: FakeTrash(),
            runningAppsProvider: NoApps(), history: history
        )
        await viewModel.refreshInventory()
        return viewModel
    }

    @Test("Lo que se quita desde el mapa se puede deshacer allí mismo, una sola vez")
    func undoFromMap() async throws {
        let viewModel = SpaceMapViewModel(
            scanner: Folder(), safetyValidator: Permissive(), trashService: FakeTrash(),
            homeDirectory: URL(fileURLWithPath: "/casa"), history: history
        )
        viewModel.loadInitialHome()
        for _ in 0..<100 where viewModel.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        let file = try #require(viewModel.currentRootNode?.children.first)
        #expect(!viewModel.canUndo)

        await viewModel.moveNodeToTrash(file)
        #expect(viewModel.canUndo)
        #expect(!viewModel.bannerIsWarning)
        #expect(viewModel.currentRootNode?.children.isEmpty == true)

        await viewModel.undoLast()
        for _ in 0..<100 where viewModel.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await restorer.restoredPaths == ["/casa/video.mov"])
        #expect(viewModel.currentRootNode?.children.count == 1)
        #expect(viewModel.statusBanner != nil)
        #expect(!viewModel.canUndo)
    }

    @Test("Una desinstalación se puede deshacer allí mismo; cerrar el aviso retira la opción")
    func undoUninstall() async throws {
        let target = app("Foo", in: "/Applications")
        let viewModel = await uninstaller([target])
        await viewModel.uninstall(target, removingData: false)
        #expect(viewModel.canUndo)
        await viewModel.undoLast()
        #expect(await restorer.restoredPaths == ["/Applications/Foo.app"])
        #expect(!viewModel.canUndo)
        #expect(viewModel.apps.count == 1)

        await viewModel.uninstall(target, removingData: false)
        viewModel.dismissFeedback()
        #expect(!viewModel.canUndo)
        #expect(viewModel.feedbackMessage == nil)
    }

    @Test("Tras desinstalar la única app encontrada se vuelve a la lista completa")
    func clearsFinishedSearch() async {
        let target = app("Foo", in: "/Applications")
        let viewModel = await uninstaller([target, app("Bar", in: "/Applications")])
        viewModel.searchQuery = "foo"
        await viewModel.uninstall(target, removingData: false)
        #expect(viewModel.searchQuery.isEmpty)
        #expect(viewModel.filteredApps.map(\.displayName) == ["Bar"])
    }

    @Test("Dos copias de una app muestran su carpeta; las demás no")
    func distinguishesCopies() async {
        let first = app("Duo", in: "/Applications"), second = app("Duo", in: "/Applications/Viejas"), single = app("Foo", in: "/Applications")
        let viewModel = await uninstaller([first, second, single])
        #expect(viewModel.distinguishingFolder(of: first) == "/Applications")
        #expect(viewModel.distinguishingFolder(of: second) == "/Applications/Viejas")
        #expect(viewModel.distinguishingFolder(of: single) == nil)
    }

    @Test("El historial distingue lo devuelto entero, en parte o nada")
    func restoreState() {
        func entry(_ restored: [Bool]) -> CleanupHistoryEntry {
            CleanupHistoryEntry(title: "", items: restored.map {
                CleanupHistoryItem(title: "", originalURL: URL(fileURLWithPath: "/a"), trashedURL: nil, fileNumber: nil, allocatedBytes: 1, isRestored: $0)
            })
        }
        #expect(entry([true, true]).restoreState == .full)
        #expect(entry([true, false]).restoreState == .partial)
        #expect(entry([false, false]).restoreState == .none)
    }
}
