import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Borrado manual desde el mapa")
struct ManualRemovalTests {
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("CleanOrbitTests-\(UUID().uuidString)", isDirectory: true)
    private let fm = FileManager.default

    private func write(_ path: String) throws {
        let url = home.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
    }

    private func removal(_ path: String) -> ManualRemoval {
        SystemPathGuard(homeDirectory: home).manualRemoval(of: home.appendingPathComponent(path))
    }

    @Test("Una carpeta oculta de una herramienta se puede quitar, con aviso")
    func allowsToolFolders() throws {
        defer { try? fm.removeItem(at: home) }
        try write(".herramienta/tools/a")
        try write(".config/app/ajustes")
        try write(".cache/codex/a")
        #expect(removal(".herramienta") == .toolData)
        #expect(removal(".herramienta/tools") == .toolData)
        #expect(removal(".config/app") == .toolData)
        #expect(removal(".cache") == .allowed)
        #expect(removal(".cache/codex") == .allowed)
    }

    @Test("Las claves, las carpetas que las contienen y las compartidas están bloqueadas")
    func blocksCredentials() throws {
        defer { try? fm.removeItem(at: home) }
        for path in [".ssh/id", ".gnupg/a", ".zshrc", ".cache/huggingface/token", ".docker/config.json",
                     ".docker/datos/a", ".local/share/app/a"] { try write(path) }
        for path in [".ssh", ".ssh/id", ".SSH", ".gnupg", ".zshrc", ".cache", ".cache/huggingface",
                     ".cache/huggingface/token", ".docker", ".config", ".local", ".local/share", ".Trash/a"] {
            #expect(!removal(path).isAllowed, "\(path)")
        }
        #expect(removal(".docker/datos") == .toolData)
        #expect(removal(".local/share/app") == .toolData)
    }

    @Test("En las carpetas personales se quita un elemento, nunca la carpeta ni el interior de un paquete")
    func personalItems() throws {
        defer { try? fm.removeItem(at: home) }
        for path in ["Documents/Trabajo/a", "Movies/viaje.mov", "Documents/.oculto/a", "Desktop/App.app/Contents/b",
                     "Pictures/Fotos.photoslibrary/originals/a"] { try write(path) }
        try fm.createSymbolicLink(
            at: home.appendingPathComponent("Desktop/enlace"), withDestinationURL: home.appendingPathComponent("Documents/Trabajo")
        )
        #expect(removal("Documents/Trabajo") == .personal(inICloud: false))
        #expect(removal("Movies/viaje.mov") == .personal(inICloud: false))
        for path in ["Documents", "Desktop", "Movies", "Documents/.oculto", "Desktop/App.app/Contents", "Desktop/enlace",
                     "Pictures/Fotos.photoslibrary", "Pictures/Fotos.photoslibrary/originals"] {
            #expect(!removal(path).isAllowed, "\(path)")
        }
    }

    @Test("La Biblioteca conserva sus reglas y la limpieza automática no gana permisos")
    func keepsOtherRules() throws {
        defer { try? fm.removeItem(at: home) }
        try write(".herramienta/a")
        try write("Documents/Trabajo/a")
        for path in ["Library", "Library/Keychains/a", "Library/Messages", "Library/Application Support/App"] {
            #expect(!removal(path).isAllowed, "\(path)")
        }
        #expect(removal("Library/Caches/com.app") == .allowed)

        let pathGuard = SystemPathGuard(homeDirectory: home)
        #expect(!pathGuard.validateDeletion(of: home.appendingPathComponent(".herramienta")).isAllowed)
        #expect(!pathGuard.validateDeletion(of: home.appendingPathComponent("Documents/Trabajo")).isAllowed)
        #expect(!pathGuard.manualRemoval(of: URL(fileURLWithPath: "/System/Library")).isAllowed)
    }
}
