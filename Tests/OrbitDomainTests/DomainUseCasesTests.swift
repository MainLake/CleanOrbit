import Foundation
import OrbitDomain
import Testing

private struct StubSafetyValidator: PathSafetyValidator {
    let blockedPaths: Set<String>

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
}

private struct StubRule: ScannerRule {
    let id: String
    let displayName: String
    let category: CleanupCategory = .appCaches
    let supportedModes: Set<ScanMode> = [.smartClean, .deepClean]
    let itemsToReturn: [CleanupItem]

    func scan(context: ScanContext) async -> [CleanupItem] {
        itemsToReturn
    }
}

private actor RecordingTrashService: TrashService {
    private(set) var trashedHistory: [URL] = []

    func moveToTrash(urls: [URL]) async -> TrashBatchResult {
        trashedHistory.append(contentsOf: urls)
        return TrashBatchResult(trashedURLs: urls, failures: [])
    }
}

@Suite("OrbitDomain — Casos de Uso y Defensa en Profundidad")
struct DomainUseCasesTests {

    @Test("RunScanUseCase filtra rutas protegidas y desmarca apps que están abiertas")
    func scanFiltersProtectedAndFlagsRunningApps() async throws {
        let safeURL = URL(fileURLWithPath: "/tmp/orbit-test/Caches/com.raycast.macos")
        let openAppURL = URL(fileURLWithPath: "/tmp/orbit-test/Caches/com.spotify.client")
        let protectedURL = URL(fileURLWithPath: "/tmp/orbit-test/Documents/Contrato.pdf")

        let buggyOrMixedRule = StubRule(
            id: "test.rule",
            displayName: "Regla de prueba",
            itemsToReturn: [
                CleanupItem(
                    ruleID: "test.rule",
                    title: "Temporales de Raycast",
                    humanExplanation: "Caché",
                    consequenceNote: "Seguro",
                    url: safeURL,
                    allocatedBytes: 10_000_000,
                    fileCount: 12,
                    category: .appCaches,
                    safetyLevel: .safeAuto,
                    associatedBundleIdentifier: "com.raycast.macos"
                ),
                CleanupItem(
                    ruleID: "test.rule",
                    title: "Temporales de Spotify",
                    humanExplanation: "Caché",
                    consequenceNote: "Seguro",
                    url: openAppURL,
                    allocatedBytes: 50_000_000,
                    fileCount: 40,
                    category: .appCaches,
                    safetyLevel: .safeAuto,
                    associatedBundleIdentifier: "com.spotify.client"
                ),
                CleanupItem(
                    ruleID: "test.rule",
                    title: "Documento prohibido",
                    humanExplanation: "No debe pasar",
                    consequenceNote: "Bloqueado",
                    url: protectedURL,
                    allocatedBytes: 99_000_000,
                    fileCount: 1,
                    category: .appCaches,
                    safetyLevel: .safeAuto
                )
            ]
        )

        let validator = StubSafetyValidator(blockedPaths: [protectedURL.standardizedFileURL.path])
        let runningApps = StubRunningAppsProvider(activeApps: ["com.spotify.client": "Spotify"])
        let useCase = RunScanUseCase(
            rules: [buggyOrMixedRule],
            safetyValidator: validator,
            runningAppsProvider: runningApps,
            homeDirectory: URL(fileURLWithPath: "/tmp/orbit-test")
        )

        var finalReport: ScanReport?
        for await event in useCase.executeStream(mode: .smartClean) {
            if case .finished(let report) = event {
                finalReport = report
            }
        }

        let report = try #require(finalReport)
        #expect(report.items.count == 2)
        #expect(!report.items.contains(where: { $0.url == protectedURL }))

        let spotifyItem = try #require(report.items.first(where: { $0.associatedBundleIdentifier == "com.spotify.client" }))
        #expect(spotifyItem.isAppCurrentlyRunning)
        #expect(spotifyItem.runningAppName == "Spotify")
        #expect(!spotifyItem.isSelected)

        let raycastItem = try #require(report.items.first(where: { $0.associatedBundleIdentifier == "com.raycast.macos" }))
        #expect(raycastItem.isSelected)
    }

    @Test("ExecuteCleanupUseCase respeta Dry Run sin tocar la Papelera y ejecuta Trash-First en modo real")
    func executeCleanupDryRunAndRealMode() async {
        let validURL = URL(fileURLWithPath: "/tmp/orbit-clean/Caches/AppA")
        let blockedURL = URL(fileURLWithPath: "/tmp/orbit-clean/Documents/Tesis.docx")

        let items = [
            CleanupItem(
                ruleID: "r1",
                title: "Caché AppA",
                humanExplanation: "Temp",
                consequenceNote: "Seguro",
                url: validURL,
                allocatedBytes: 25_000_000,
                fileCount: 5,
                category: .appCaches,
                safetyLevel: .safeAuto,
                isSelected: true
            ),
            CleanupItem(
                ruleID: "r1",
                title: "Tesis",
                humanExplanation: "Doc",
                consequenceNote: "Nunca",
                url: blockedURL,
                allocatedBytes: 5_000_000,
                fileCount: 1,
                category: .appCaches,
                safetyLevel: .safeAuto,
                isSelected: true
            )
        ]

        let validator = StubSafetyValidator(blockedPaths: [blockedURL.standardizedFileURL.path])
        let trashRecorder = RecordingTrashService()
        let useCase = ExecuteCleanupUseCase(
            safetyValidator: validator,
            trashService: trashRecorder,
            runningAppsProvider: StubRunningAppsProvider(activeApps: [:])
        )

        // 1. Modo Dry Run
        let dryResult = await useCase.execute(
            items: items,
            options: CleanupExecutionOptions(isDryRun: true, skipRunningApps: true)
        )
        #expect(dryResult.isDryRun)
        #expect(dryResult.freedBytes == 25_000_000)
        #expect(dryResult.skippedReasons.count == 1)
        #expect(await trashRecorder.trashedHistory.isEmpty)

        // 2. Modo Real (Trash-First)
        let realResult = await useCase.execute(
            items: items,
            options: CleanupExecutionOptions(isDryRun: false, skipRunningApps: true)
        )
        #expect(!realResult.isDryRun)
        #expect(realResult.freedBytes == 25_000_000)
        let trashed = await trashRecorder.trashedHistory
        #expect(trashed == [validURL])
    }
}
