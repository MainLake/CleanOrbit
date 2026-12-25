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

    @Test("Una fototeca o el interior de un paquete se bloquean también fuera de las carpetas personales")
    func protectsPackagesAnywhere() throws {
        defer { try? fm.removeItem(at: home) }
        for path in ["Fotos viejas/Boda.photoslibrary/originals/a", "Downloads/Copia.photoslibrary/originals/a",
                     "Downloads/Y.app/Contents/a"] { try write(path) }
        for path in ["Fotos viejas/Boda.photoslibrary", "Fotos viejas/Boda.photoslibrary/originals",
                     "Downloads/Copia.photoslibrary", "Downloads/Y.app/Contents"] {
            #expect(!removal(path).isAllowed, "\(path)")
        }
        #expect(removal("Downloads/Y.app") == .personal(inICloud: false))
    }

    @Test("Descargas y las carpetas creadas por el usuario avisan de que no se vuelven a crear")
    func warnsAboutOtherHomeItems() throws {
        defer { try? fm.removeItem(at: home) }
        for path in ["Downloads/factura.pdf", "Downloads/Viaje/a", "Trabajo/a", "Proyectos/web/src/a",
                     "Proyectos/web/.git/HEAD", "notas.txt", "Applications/leeme.txt"] { try write(path) }
        for path in ["Downloads/factura.pdf", "Downloads/Viaje", "Trabajo", "Proyectos", "Proyectos/web",
                     "Proyectos/web/src/a", "Proyectos/web/.git", "notas.txt", "Applications/leeme.txt"] {
            #expect(removal(path) == .personal(inICloud: false), "\(path)")
        }
        for path in ["Downloads", "Applications"] { #expect(!removal(path).isAllowed, "\(path)") }

        // El aviso es solo del mapa: la limpieza automática conserva los permisos que ya tenía.
        let pathGuard = SystemPathGuard(homeDirectory: home)
        for path in ["Downloads/factura.pdf", "Trabajo", "Proyectos/web"] {
            let result = pathGuard.validateDeletion(of: home.appendingPathComponent(path))
            #expect(result == .allowed(.reviewRequired), "\(path)")
        }
    }

    @Test("Lo que un proyecto puede regenerar y las apps se quitan sin aviso")
    func recoverableItemsHaveNoWarning() throws {
        defer { try? fm.removeItem(at: home) }
        for path in ["Proyectos/web/package-lock.json", "Proyectos/web/node_modules/a", "Proyectos/app/Package.swift",
                     "Proyectos/app/.build/a", "Documents/web/yarn.lock", "Documents/web/node_modules/a",
                     "Proyectos/suelto/node_modules/a", "Applications/X.app/Contents/a", "Downloads/Y.app/Contents/a",
                     ".npm/_cacache/a"] { try write(path) }
        for path in ["Proyectos/web/node_modules", "Proyectos/app/.build", "Documents/web/node_modules",
                     "Applications/X.app", ".npm/_cacache", "Library/Logs/app.log"] {
            #expect(removal(path) == .allowed, "\(path)")
        }
        // Sin el archivo que permite regenerarla, o fuera de Aplicaciones, se trata como del usuario.
        #expect(removal("Proyectos/suelto/node_modules") == .personal(inICloud: false))
        #expect(removal("Downloads/Y.app") == .personal(inICloud: false))

        let installedApp = URL(fileURLWithPath: "/Applications/CleanOrbitPrueba-\(UUID().uuidString).app")
        #expect(SystemPathGuard(homeDirectory: home).manualRemoval(of: installedApp) == .allowed)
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
