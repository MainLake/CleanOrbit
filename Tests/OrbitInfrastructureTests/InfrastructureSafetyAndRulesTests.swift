import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — SystemPathGuard y Reglas en Sandbox Temporal")
struct InfrastructureSafetyAndRulesTests {

    private func makeIsolatedHome() throws -> URL {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    @Test("SystemPathGuard bloquea rutas críticas de macOS, carpetas estructurales, documentos y enlaces simbólicos maliciosos")
    func systemPathGuardZeroBrickProtection() throws {
        let fakeHome = try makeIsolatedHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let docsDir = fakeHome.appendingPathComponent("Documents", isDirectory: true)
        let cachesDir = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
        let spotifyCache = cachesDir.appendingPathComponent("com.spotify.client", isDirectory: true)
        let downloadsDir = fakeHome.appendingPathComponent("Downloads", isDirectory: true)
        let dmgFile = downloadsDir.appendingPathComponent("Installer.dmg")

        try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: spotifyCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)

        let secretDoc = docsDir.appendingPathComponent("Pasaporte.pdf")
        try Data(repeating: 0xAA, count: 4096).write(to: secretDoc)
        try Data(repeating: 0xBB, count: 4096).write(to: dmgFile)

        // Crear un symlink dentro de Caches apuntando a un documento protegido en Documents
        let symlinkEscape = cachesDir.appendingPathComponent("trampa-symlink")
        try FileManager.default.createSymbolicLink(at: symlinkEscape, withDestinationURL: secretDoc)

        let guardValidator = SystemPathGuard(homeDirectory: fakeHome)

        // Rutas del sistema operativo bloqueadas
        #expect(!guardValidator.validateDeletion(of: URL(fileURLWithPath: "/")).isAllowed)
        #expect(!guardValidator.validateDeletion(of: URL(fileURLWithPath: "/System/Library/Kernels")).isAllowed)
        #expect(!guardValidator.validateDeletion(of: URL(fileURLWithPath: "/usr/bin/swift")).isAllowed)
        #expect(!guardValidator.validateDeletion(of: URL(fileURLWithPath: "/System/Applications/Safari.app")).isAllowed)

        // Contenedores raíz del usuario bloqueados (nunca borrar ~/Downloads ni ~/Library/Caches enteros)
        #expect(!guardValidator.validateDeletion(of: fakeHome).isAllowed)
        #expect(!guardValidator.validateDeletion(of: cachesDir).isAllowed)
        #expect(!guardValidator.validateDeletion(of: downloadsDir).isAllowed)

        // Datos personales y credenciales bloqueados
        #expect(!guardValidator.validateDeletion(of: secretDoc).isAllowed)
        #expect(!guardValidator.validateDeletion(of: fakeHome.appendingPathComponent("Library/Keychains/login.keychain-db")).isAllowed)
        #expect(!guardValidator.validateDeletion(of: fakeHome.appendingPathComponent(".ssh/id_ed25519")).isAllowed)

        // Escape por symlink bloqueado porque resuelve hacia ~/Documents/Pasaporte.pdf
        #expect(!guardValidator.validateDeletion(of: symlinkEscape).isAllowed)

        // Rutas válidas permitidas con su clasificación exacta
        #expect(guardValidator.validateDeletion(of: spotifyCache) == .allowed(.safeAuto))
        #expect(guardValidator.validateDeletion(of: dmgFile) == .allowed(.reviewRequired))
    }

    @Test("Reglas Smart Clean y Deep Clean detectan basura real con traducciones amigables")
    func rulesDetectJunkInTemporaryHome() async throws {
        let fakeHome = try makeIsolatedHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        // 1. Poblar caché de Spotify, caché de Chrome, instalador .dmg y caché interno de Slack en Application Support
        let spotifyCache = fakeHome.appendingPathComponent("Library/Caches/com.spotify.client", isDirectory: true)
        let chromeCache = fakeHome.appendingPathComponent("Library/Caches/Google/Chrome", isDirectory: true)
        let slackInternalCache = fakeHome.appendingPathComponent("Library/Application Support/Slack/Code Cache", isDirectory: true)
        let slackUserSettings = fakeHome.appendingPathComponent("Library/Application Support/Slack/storage", isDirectory: true)
        let downloads = fakeHome.appendingPathComponent("Downloads", isDirectory: true)

        for folder in [spotifyCache, chromeCache, slackInternalCache, slackUserSettings, downloads] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        let payload = Data(repeating: 0x42, count: 600_000)
        try payload.write(to: spotifyCache.appendingPathComponent("track.cache"))
        try payload.write(to: chromeCache.appendingPathComponent("http.cache"))
        try payload.write(to: slackInternalCache.appendingPathComponent("wasm.cache"))
        try payload.write(to: slackUserSettings.appendingPathComponent("important.json"))
        try payload.write(to: downloads.appendingPathComponent("ZoomInstaller.dmg"))
        try payload.write(to: downloads.appendingPathComponent("ContratoTrabajo.pdf"))

        let context = ScanContext(homeDirectory: fakeHome, mode: .deepClean, minimumReportableBytes: 1024)

        let appCaches = await UserAppCachesRule().scan(context: context)
        #expect(appCaches.count == 1)
        #expect(appCaches.first?.title.contains("Spotify") == true)
        #expect(appCaches.first?.safetyLevel == .safeAuto)

        let browserCaches = await BrowserCachesRule().scan(context: context)
        #expect(browserCaches.count == 1)
        #expect(browserCaches.first?.title.contains("Google Chrome") == true)

        let supportCaches = await SystemDataSupportCachesRule().scan(context: context)
        #expect(supportCaches.count == 1)
        #expect(supportCaches.first?.url.standardizedFileURL == slackInternalCache.standardizedFileURL)

        let installers = await ForgottenInstallersRule().scan(context: context)
        #expect(installers.count == 1)
        #expect(installers.first?.title.contains("ZoomInstaller.dmg") == true)
        #expect(installers.first?.safetyLevel == .reviewRequired)
    }
}
