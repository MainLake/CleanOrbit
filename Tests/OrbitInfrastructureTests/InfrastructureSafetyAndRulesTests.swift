import Foundation
import OrbitDomain
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Seguridad, Reglas 256GB y SpaceMap Paralelo")
struct InfrastructureSafetyAndRulesTests {

    private func makeIsolatedHome() throws -> URL {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private func target(_ url: URL) -> TrashDeletionTarget {
        TrashDeletionTarget(url: url, expectedFileNumber: WorkspaceTrashRestorer.fileNumber(atPath: url.path))
    }

    @Test("SystemPathGuard y WorkspaceTrashService impiden borrado permanente fuera de ~/.Trash")
    func trashPermanentDeleteSafetyLatch() async throws {
        let fakeHome = try makeIsolatedHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let docsDir = fakeHome.appendingPathComponent("Documents", isDirectory: true)
        let trashDir = fakeHome.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)

        let importantFile = docsDir.appendingPathComponent("Contrato.pdf")
        let trashedFile = trashDir.appendingPathComponent("ViejoCache.bin")
        try Data(repeating: 0xAA, count: 4096).write(to: importantFile)
        try Data(repeating: 0xBB, count: 4096).write(to: trashedFile)

        let guardValidator = SystemPathGuard(homeDirectory: fakeHome)
        #expect(!guardValidator.validateDeletion(of: trashDir).isAllowed)
        #expect(guardValidator.isInsideUserTrash(trashedFile))
        #expect(!guardValidator.isInsideUserTrash(importantFile))

        let trashService = WorkspaceTrashService(homeDirectory: fakeHome)

        // Intentar forzar borrado permanente sobre Documents debe fallar y conservar el archivo intacto
        let blockedAttempt = await trashService.permanentlyDeleteFromTrash([target(importantFile)])
        #expect(blockedAttempt.trashedURLs.isEmpty)
        #expect(blockedAttempt.failures.count == 1)
        #expect(FileManager.default.fileExists(atPath: importantFile.path))

        // Borrar permanentemente dentro de ~/.Trash sí elimina el archivo y libera espacio real
        let validPurge = await trashService.permanentlyDeleteFromTrash([target(trashedFile)])
        #expect(validPurge.trashedURLs.count == 1)
        #expect(!FileManager.default.fileExists(atPath: trashedFile.path))
    }

    @Test("Reglas detectan perfiles multi-cuenta de Chrome, Papelera, descargas grandes antiguas y Xcode DerivedData")
    func comprehensiveRulesDetection() async throws {
        let fakeHome = try makeIsolatedHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let trashItem = fakeHome.appendingPathComponent(".Trash/OldMovie.mov")
        let chromeProfileCache = fakeHome.appendingPathComponent(
            "Library/Application Support/Google/Chrome/Profile 2/Service Worker/CacheStorage",
            isDirectory: true
        )
        let chromePasswords = fakeHome.appendingPathComponent("Library/Application Support/Google/Chrome/Profile 2/Login Data")
        let xcodeDerived = fakeHome.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)
        let downloads = fakeHome.appendingPathComponent("Downloads", isDirectory: true)

        try FileManager.default.createDirectory(at: trashItem.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chromeProfileCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: xcodeDerived, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)

        let megabyte = Data(repeating: 0x55, count: 1_100_000)
        try megabyte.write(to: trashItem)
        try megabyte.write(to: chromeProfileCache.appendingPathComponent("sw.cache"))
        try Data("secret-passwords".utf8).write(to: chromePasswords)
        try megabyte.write(to: xcodeDerived.appendingPathComponent("Build.o"))

        // Archivo antiguo en Descargas (hace 45 días) vs reciente (hoy)
        let oldArchive = downloads.appendingPathComponent("BackupViejo.zip")
        let recentArchive = downloads.appendingPathComponent("TrabajoHoy.zip")
        try megabyte.write(to: oldArchive)
        try megabyte.write(to: recentArchive)

        let fortyFiveDaysAgo = Date().addingTimeInterval(-45 * 86_400)
        try FileManager.default.setAttributes([.modificationDate: fortyFiveDaysAgo], ofItemAtPath: oldArchive.path)

        let context = ScanContext(homeDirectory: fakeHome, mode: .deepClean, minimumReportableBytes: 1024)

        let trashFound = try await TrashCanRule().scan(context: context)
        #expect(trashFound.count == 1)

        let browserFound = try await BrowserCachesRule().scan(context: context)
        #expect(browserFound.count == 1)
        #expect(browserFound.first?.title.contains("Profile 2") == true)
        #expect(FileManager.default.fileExists(atPath: chromePasswords.path))

        let devFound = await DeveloperCachesRule().scan(context: context)
        #expect(devFound.count == 1)
        #expect(devFound.first?.title.contains("Xcode") == true)

        let oldLargeRule = LargeOldDownloadsRule(minimumLargeFileBytes: 500_000, minimumAgeDays: 30, addedDate: { _ in .distantPast })
        let largeFound = try await oldLargeRule.scan(context: context)
        #expect(largeFound.count == 1)
        #expect(largeFound.first?.url.lastPathComponent == "BackupViejo.zip")
    }

    @Test("APFSSpaceMapScanner escanea carpetas en paralelo y las ordena por peso físico real")
    func parallelSpaceMapScan() async throws {
        let fakeHome = try makeIsolatedHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let smallDir = fakeHome.appendingPathComponent("SmallFolder", isDirectory: true)
        let bigDir = fakeHome.appendingPathComponent("HeavyFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: smallDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bigDir, withIntermediateDirectories: true)

        try Data(repeating: 0x11, count: 32_000).write(to: smallDir.appendingPathComponent("a.bin"))
        try Data(repeating: 0x22, count: 512_000).write(to: bigDir.appendingPathComponent("b.bin"))

        let scanner = APFSSpaceMapScanner(safetyValidator: SystemPathGuard(homeDirectory: fakeHome))
        let rootNode = try #require(await scanner.scanDirectory(at: fakeHome, maxChildrenPerLevel: 10))

        #expect(rootNode.children.count == 2)
        #expect(rootNode.children.first?.name == "HeavyFolder")
        #expect(rootNode.allocatedBytes >= 544_000)
    }
}
