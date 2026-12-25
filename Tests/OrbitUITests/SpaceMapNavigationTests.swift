import Foundation
import OrbitDomain
import OrbitUI
import Testing

private struct PermissiveValidator: PathSafetyValidator {
    func validateDeletion(of url: URL) -> PathValidationResult { .allowed(.reviewRequired) }
    func isInsideUserTrash(_ url: URL) -> Bool { false }
    func classify(url: URL) -> SafetyLevel { .reviewRequired }
}

private struct AcceptingTrash: TrashService {
    func moveToTrash(urls: [URL]) async -> TrashBatchResult { TrashBatchResult(trashedURLs: urls, failures: []) }
    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult { TrashBatchResult(records: [], failures: []) }
}

private struct OpenApp: RunningAppsProvider {
    let name: String
    func runningApplicationsByBundleID() -> [String: String] { [:] }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
    func runningAppName(using url: URL) -> String? { url.lastPathComponent == "A" ? name : nil }
}

private actor CountingScanner: SpaceMapScanner {
    private(set) var measuredPaths: [String] = []

    /// /casa contiene A (60, con hijo X de 40) y B (30).
    func scanDirectory(at rootURL: URL, maxChildrenPerLevel: Int, onProgress: @escaping @Sendable (Double) -> Void) -> SpaceNode? {
        measuredPaths.append(rootURL.path)
        let folderA = Self.node("/casa/A", 60, [Self.node("/casa/A/X", 40), Self.node("/casa/A/Y", 20)])
        switch rootURL.path {
        case "/casa": return Self.node("/casa", 90, [folderA, Self.node("/casa/B", 30)])
        case "/casa/B": return Self.node("/casa/B", 50, [Self.node("/casa/B/Z", 50)])
        default: return nil
        }
    }

    private static func node(_ path: String, _ bytes: Int64, _ children: [SpaceNode] = []) -> SpaceNode {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        return SpaceNode(
            name: url.lastPathComponent, url: url, allocatedBytes: bytes, isDirectory: true,
            safetyLevel: .reviewRequired, children: children
        )
    }
}

@MainActor
@Suite("OrbitUI — Navegación de Space Map")
struct SpaceMapNavigationTests {
    private let scanner = CountingScanner()

    private func openHome(apps: (any RunningAppsProvider)? = nil) async throws -> SpaceMapViewModel {
        let viewModel = SpaceMapViewModel(
            scanner: scanner, safetyValidator: PermissiveValidator(), trashService: AcceptingTrash(),
            runningAppsProvider: apps,
            homeDirectory: URL(fileURLWithPath: "/casa", isDirectory: true)
        )
        viewModel.loadInitialHome()
        try await waitUntilLoaded(viewModel)
        return viewModel
    }

    private func waitUntilLoaded(_ viewModel: SpaceMapViewModel) async throws {
        for _ in 0..<100 where viewModel.isLoading { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("Entrar y salir de carpetas ya medidas no vuelve a medir")
    func navigatesWithoutMeasuringAgain() async throws {
        let viewModel = try await openHome()
        let folderA = try #require(viewModel.currentRootNode?.children.first)

        viewModel.navigate(to: folderA.url)
        #expect(!viewModel.isLoading)
        #expect(viewModel.currentRootNode?.children.map(\.name) == ["X", "Y"])

        viewModel.goUp()
        #expect(!viewModel.isLoading)
        #expect(viewModel.currentRootNode?.name == "casa")
        #expect(!viewModel.canGoUp)
        #expect(await scanner.measuredPaths == ["/casa"])
    }

    @Test("Enviar algo a la Papelera descuenta su tamaño en todas las carpetas que lo contienen")
    func trashingUpdatesAncestors() async throws {
        let viewModel = try await openHome()
        let folderA = try #require(viewModel.currentRootNode?.children.first)
        viewModel.navigate(to: folderA.url)
        let folderX = try #require(viewModel.currentRootNode?.children.first)

        await viewModel.moveNodeToTrash(folderX)
        #expect(viewModel.currentRootNode?.allocatedBytes == 20)
        #expect(viewModel.currentRootNode?.children.map(\.name) == ["Y"])
        viewModel.goUp()
        #expect(viewModel.currentRootNode?.allocatedBytes == 50)
        #expect(viewModel.currentRootNode?.children.map(\.name) == ["B", "A"])
        #expect(await scanner.measuredPaths == ["/casa"])
    }

    @Test("No quita una app abierta ni sus cachés: avisa de que hay que cerrarla")
    func keepsWhatAnOpenAppUses() async throws {
        let viewModel = try await openHome(apps: OpenApp(name: "Chrome"))
        let folders = try #require(viewModel.currentRootNode?.children)
        await viewModel.moveNodeToTrash(folders[0])
        #expect(viewModel.currentRootNode?.children.map(\.name) == ["A", "B"])
        #expect(viewModel.statusBanner?.contains("Chrome") == true)

        await viewModel.moveNodeToTrash(folders[1])
        #expect(viewModel.currentRootNode?.children.map(\.name) == ["A"])
    }

    @Test("Medir una carpeta pendiente corrige el total de la que la contiene")
    func measuringUpdatesParent() async throws {
        let viewModel = try await openHome()
        viewModel.navigate(to: URL(fileURLWithPath: "/casa/B", isDirectory: true))
        try await waitUntilLoaded(viewModel)
        viewModel.goUp()
        #expect(viewModel.currentRootNode?.allocatedBytes == 110)
        #expect(await scanner.measuredPaths == ["/casa", "/casa/B"])
    }
}
