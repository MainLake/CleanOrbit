import Foundation
import OrbitDomain
import OrbitInfrastructure
import Testing

@Suite("OrbitInfrastructure — Permiso de desinstalación")
struct AppDataRemovalTests {
    private let home = URL(fileURLWithPath: "/tmp/orbit-removal-home", isDirectory: true)

    @Test("Desinstalar acepta la carpeta de datos de la app, que la limpieza normal bloquea", arguments: [
        "Library/Application Support/Foo", "Library/Containers/com.foo.app", "Library/Preferences/com.foo.app.plist"
    ])
    func allowsSingleAppFolder(path: String) {
        let validator = SystemPathGuard(homeDirectory: home)
        let url = home.appendingPathComponent(path)
        #expect(validator.validateAppDataRemoval(of: url).isAllowed)
        #expect(!validator.validateDeletion(of: url).isAllowed)
    }

    @Test("Desinstalar tampoco alcanza datos personales ni de Apple", arguments: [
        "Library/Application Support", "Library/Application Support/MobileSync",
        "Library/Containers/com.apple.Notes", "Library/Group Containers/group.com.foo",
        "Library/Application Support/../Mobile Documents", "Documents/Foo"
    ])
    func blocksPersonalData(path: String) {
        let validator = SystemPathGuard(homeDirectory: home)
        #expect(!validator.validateAppDataRemoval(of: home.appendingPathComponent(path)).isAllowed)
    }
}
