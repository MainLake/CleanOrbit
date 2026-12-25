import Foundation
@testable import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Nombres claros de apps")
struct FriendlyAppNameTests {
    private let nothingInstalled = InstalledAppLookup { _ in nil }

    /// Responde como macOS: sin distinguir mayúsculas y con el identificador real de la app.
    private func installed(_ name: String, _ bundleID: String) -> InstalledAppLookup {
        InstalledAppLookup { $0.lowercased() == bundleID.lowercased() ? .init(name: name, bundleID: bundleID) : nil }
    }

    @Test("Sin app instalada, usa el segmento con sentido y nunca el dominio", arguments: [
        ("com.openai", "OpenAI"),
        ("io.sentry", "Sentry"),
        ("com.acme.editor.mac", "Editor"),
        ("com.acme.desktop", "Acme"),
        ("com.acme.PhotoEditor.client.helper", "Photo Editor"),
        ("com.acme.notes.ShipIt", "Notes"),
        ("io.tailscale.ipn.macsys", "Tailscale"),
        ("dev.kiri.app", "Kiri"),
        ("com.getcleanshot.app-setapp", "Getcleanshot"),
        ("com.todesktop.241121abc9xyz", "Todesktop"),
        ("com.1password.1password", "1password"),
        ("md.obsidian", "Obsidian"),
        ("company.acme.Notes", "Notes"),
        ("com.mac.app", "Mac"),
        ("com.apple.helpd", "Ayuda de macOS"),
        ("com.apple.appstoreagent", "App Store"),
        ("com.apple.cache_delete", "macOS"),
        ("com.apple.FeatureAccessAgent", "macOS"),
        ("com.apple.AuthenticationServicesCore.AuthenticationServicesAgent", "macOS"),
        ("com.apple.iTunesCloud", "Apple Music"),
        ("com.apple.AppleMediaServices", "macOS (Apple Media Services)"),
        ("com.apple", "macOS")
    ])
    func heuristic(folder: String, expected: String) {
        let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: folder, installedApps: nothingInstalled)
        #expect(resolved.name == expected)
        #expect(resolved.bundleID == folder)
    }

    @Test("Usa el nombre y el identificador real de la app instalada")
    func exactInstalledApp() {
        let resolved = FriendlyAppNameResolver.friendlyName(
            forFolderName: "com.acme.macsys", installedApps: installed("Acme Notas", "com.acme.MacSys")
        )
        #expect(resolved.name == "Acme Notas")
        #expect(resolved.bundleID == "com.acme.MacSys")
    }

    @Test("Un proceso interno de macOS no enseña su nombre técnico, aunque el sistema lo conozca como app")
    func systemProcess() {
        let id = "com.apple.coreservices.uiagent"
        let resolved = FriendlyAppNameResolver.friendlyName(
            forFolderName: id, installedApps: installed("CoreServicesUIAgent", id)
        )
        #expect(resolved.name == "macOS")
        #expect(resolved.bundleID == id)
    }

    @Test("Un auxiliar .ShipIt toma el nombre de su app instalada")
    func helperOfInstalledApp() {
        let resolved = FriendlyAppNameResolver.friendlyName(
            forFolderName: "com.acme.notesfordesktop.ShipIt", installedApps: installed("Notas", "com.acme.notesfordesktop")
        )
        #expect(resolved.name == "Notas")
        #expect(resolved.bundleID == "com.acme.notesfordesktop")
    }

    @Test("No atribuye la carpeta a una app que solo comparte fabricante")
    func doesNotReachTheVendor() {
        let resolved = FriendlyAppNameResolver.friendlyName(
            forFolderName: "com.acme.editor", installedApps: installed("Otra app", "com.acme")
        )
        #expect(resolved.name == "Editor")
        #expect(resolved.bundleID == "com.acme.editor")
    }

    @Test("La tabla fija gana a la app instalada, también para sus auxiliares", arguments: [
        ("com.spotify.client", "Spotify", "com.spotify.client"),
        ("com.anthropic.claudefordesktop.ShipIt", "Claude", "com.anthropic.claudefordesktop"),
        ("Slack", "Slack", "com.tinyspeck.slackmacgap")
    ])
    func knownTable(folder: String, name: String, bundleID: String) {
        let resolved = FriendlyAppNameResolver.friendlyName(
            forFolderName: folder, installedApps: installed("Otro nombre", bundleID)
        )
        #expect(resolved.name == name)
        #expect(resolved.bundleID == bundleID)
    }

    @Test("Una carpeta con nombre normal no se consulta al sistema", arguments: [
        ("GitHub Desktop", "GitHub Desktop"), ("bitburner", "Bitburner"), ("Editor 2.1.0", "Editor 2.1.0"),
        ("ms-playwright", "ms-playwright"), ("claude-cli-nodejs", "claude-cli-nodejs"),
        ("qBittorrent", "qBittorrent"), ("WhatsApp", "WhatsApp")
    ])
    func plainFolder(folder: String, expected: String) {
        let anything = InstalledAppLookup { .init(name: "No debe usarse", bundleID: $0) }
        let resolved = FriendlyAppNameResolver.friendlyName(forFolderName: folder, installedApps: anything)
        #expect(resolved.name == expected)
        #expect(resolved.bundleID == nil)
    }

    @Test("Lee el nombre visible de la app y, si falta, el del archivo")
    func readsBundleName() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        func describe(_ file: String, _ info: [String: String]) throws -> InstalledAppLookup.App {
            let app = root.appendingPathComponent("\(file).app", isDirectory: true)
            let contents = app.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            return InstalledAppLocator.describeApp(at: app, requestedBundleID: "com.acme.pedida")
        }

        let both = ["CFBundleIdentifier": "com.acme.Uno", "CFBundleDisplayName": "\u{200E}Visible", "CFBundleName": "Corto"]
        #expect(try describe("Uno", both) == .init(name: "Visible", bundleID: "com.acme.Uno"))
        #expect(try describe("Dos", ["CFBundleName": "Corto"]) == .init(name: "Corto", bundleID: "com.acme.pedida"))
        #expect(try describe("Tres", ["CFBundleDisplayName": ""]).name == "Tres")
    }

    @Test("Las apps de la Papelera no cuentan como instaladas")
    func ignoresTrash() {
        #expect(InstalledAppLocator.isInTrash(URL(fileURLWithPath: "/Users/ana/.Trash/Notas.app")))
        #expect(InstalledAppLocator.isInTrash(URL(fileURLWithPath: "/Volumes/Disco/.Trashes/501/Notas.app")))
        #expect(!InstalledAppLocator.isInTrash(URL(fileURLWithPath: "/Applications/Notas.app")))
    }
}
