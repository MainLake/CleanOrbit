import Foundation
import OrbitDomain
import Testing

private struct StubSafetyValidator: PathSafetyValidator {
    let blockedPaths: Set<String>
    let trashPrefix: String

    init(blockedPaths: Set<String>, trashPrefix: String = "/tmp/orbit-clean/.Trash/") {
        self.blockedPaths = blockedPaths
        self.trashPrefix = trashPrefix
    }

    func isInsideUserTrash(_ url: URL) -> Bool {
        url.standardizedFileURL.path.hasPrefix(trashPrefix)
    }

    func validateDeletion(of url: URL) -> PathValidationResult {
        let path = url.standardizedFileURL.path
        if blockedPaths.contains(path) {
            return .blocked(reason: "Ruta bloqueada en test")
        }
        return .allowed(.safeAuto)
    }

    func classify(url: URL) -> SafetyLevel {
        validateDeletion(of: url).isAllowed ? .safeAuto : .protected
    }
}

private struct StubRunningAppsProvider: RunningAppsProvider {
    let activeApps: [String: String]
    func runningApplicationsByBundleID() -> [String: String] { activeApps }
    func terminateGracefully(bundleIdentifier: String) async -> Bool { true }
}

private struct StubRule: ScannerRule {
    let id: String
    let displayName: String
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]
    let itemsToReturn: [CleanupItem]

    func scan(context: ScanContext) async -> [CleanupItem] { itemsToReturn }
}

private actor RecordingTrashService: TrashService {
    private(set) var movedHistory: [URL] = []
    private(set) var permanentlyDeletedHistory: [URL] = []

    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        movedHistory.append(contentsOf: urls)
        let records = urls.map { url in
            TrashedItemRecord(
                originalURL: url,
                trashedURL: URL(fileURLWithPath: "/tmp/orbit-clean/.Trash/\(url.lastPathComponent)")
            )
        }
        return TrashBatchResult(records: records, failures: [])
    }

    func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        permanentlyDeletedHistory.append(contentsOf: targets.map(\.url))
        return TrashBatchResult(trashedURLs: targets.map(\.url), failures: [])
    }
}

@Suite("OrbitDomain — Casos de Uso, Defensa en Profundidad y Papelera")
struct DomainUseCasesTests {

    @Test("RunScanUseCase filtra rutas protegidas y desmarca apps que están abiertas")
    func scanFiltersProtectedAndFlagsRunningApps() async throws {
        let safeURL = URL(fileURLWithPath: "/tmp/orbit-test/Caches/com.raycast.macos")
        let openAppURL = URL(fileURLWithPath: "/tmp/orbit-test/Caches/com.spotify.client")
        let protectedURL = URL(fileURLWithPath: "/tmp/orbit-test/Documents/Contrato.pdf")

        let rule = StubRule(
            id: "test.rule",
            displayName: "Regla de prueba",
            itemsToReturn: [
                CleanupItem(
                    ruleID: "test.rule", title: "Temporales de Raycast", humanExplanation: "Caché",
                    consequenceNote: "Seguro", url: safeURL, allocatedBytes: 10_000_000, fileCount: 12,
                    category: .appCaches, safetyLevel: .safeAuto, associatedBundleIdentifier: "com.raycast.macos"
                ),
                CleanupItem(
                    ruleID: "test.rule", title: "Temporales de Spotify", humanExplanation: "Caché",
                    consequenceNote: "Seguro", url: openAppURL, allocatedBytes: 50_000_000, fileCount: 40,
                    category: .appCaches, safetyLevel: .safeAuto, associatedBundleIdentifier: "com.spotify.client"
                ),
                CleanupItem(
                    ruleID: "test.rule", title: "Documento prohibido", humanExplanation: "No debe pasar",
                    consequenceNote: "Bloqueado", url: protectedURL, allocatedBytes: 99_000_000, fileCount: 1,
                    category: .appCaches, safetyLevel: .safeAuto
                )
            ]
        )

        let validator = StubSafetyValidator(blockedPaths: [protectedURL.standardizedFileURL.path])
        let runningApps = StubRunningAppsProvider(activeApps: ["com.spotify.client": "Spotify"])
        let useCase = RunScanUseCase(
            rules: [rule],
            safetyValidator: validator,
            runningAppsProvider: runningApps,
            homeDirectory: URL(fileURLWithPath: "/tmp/orbit-test")
        )

        var finalReport: ScanReport?
        for await event in useCase.executeStream(mode: .smartClean) {
            if case .finished(let report) = event { finalReport = report }
        }

        let report = try #require(finalReport)
        #expect(report.items.count == 2)
        #expect(!report.items.contains(where: { $0.url == protectedURL }))

        let spotifyItem = try #require(report.items.first(where: { $0.associatedBundleIdentifier == "com.spotify.client" }))
        #expect(spotifyItem.isAppCurrentlyRunning)
        #expect(!spotifyItem.isSelected)

        let raycastItem = try #require(report.items.first(where: { $0.associatedBundleIdentifier == "com.raycast.macos" }))
        #expect(raycastItem.isSelected)
    }

    @Test("ExecuteCleanupUseCase soporta Dry Run, Papelera reversible y liberación física posterior en 1 clic")
    func executeCleanupAndPurgePendingTrash() async {
        let validURL = URL(fileURLWithPath: "/tmp/orbit-clean/Caches/AppA")
        let blockedURL = URL(fileURLWithPath: "/tmp/orbit-clean/Documents/Tesis.docx")

        let items = [
            CleanupItem(
                ruleID: "r1", title: "Caché AppA", humanExplanation: "Temp", consequenceNote: "Seguro",
                url: validURL, allocatedBytes: 25_000_000, fileCount: 5, category: .appCaches, safetyLevel: .safeAuto, isSelected: true
            ),
            CleanupItem(
                ruleID: "r1", title: "Tesis", humanExplanation: "Doc", consequenceNote: "Nunca",
                url: blockedURL, allocatedBytes: 5_000_000, fileCount: 1, category: .appCaches, safetyLevel: .safeAuto, isSelected: true
            )
        ]

        let validator = StubSafetyValidator(blockedPaths: [blockedURL.standardizedFileURL.path])
        let trashRecorder = RecordingTrashService()
        let useCase = ExecuteCleanupUseCase(
            safetyValidator: validator,
            trashService: trashRecorder,
            runningAppsProvider: StubRunningAppsProvider(activeApps: [:])
        )

        // 1. Dry Run no toca el disco
        let dryResult = await useCase.execute(items: items, options: CleanupExecutionOptions(isDryRun: true))
        #expect(dryResult.freedBytes == 25_000_000)
        #expect(await trashRecorder.movedHistory.isEmpty)

        // 2. Limpieza real mueve a Papelera y guarda la ruta exacta en ~/.Trash
        let realResult = await useCase.execute(items: items, options: CleanupExecutionOptions(isDryRun: false))
        #expect(realResult.freedBytes == 25_000_000)
        #expect(realResult.bytesPendingInTrash == 25_000_000)
        #expect(realResult.pendingTrashLocations.count == 1)

        // 3. Liberación física en 1 clic vacía únicamente esos elementos en Papelera
        let purged = await useCase.purgePendingTrash(from: realResult)
        #expect(purged.physicallyFreedBytes == 25_000_000)
        #expect(purged.pendingTrashItems.isEmpty)
        #expect(await trashRecorder.permanentlyDeletedHistory.count == 1)
    }
}
