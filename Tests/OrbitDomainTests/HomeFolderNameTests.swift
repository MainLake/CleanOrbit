import Foundation
import OrbitDomain
import Testing

@Suite("OrbitDomain — Nombres de carpetas")
struct HomeFolderNameTests {
    @Test("Traduce solo las carpetas principales del usuario")
    func translatesOnlyTopLevelHomeFolders() {
        let home = URL(fileURLWithPath: "/Users/prueba", isDirectory: true)
        func name(_ path: String) -> String { HomeFolderName.display(for: URL(fileURLWithPath: path), home: home) }
        #expect(name("/Users/prueba") == "Inicio")
        #expect(name("/Users/prueba/Desktop") == "Escritorio")
        #expect(name("/Users/prueba/proyecto/Documents") == "Documents")
        #expect(name("/Users/prueba/proyecto") == "proyecto")
        #expect(name("/") == "Disco")
    }
}
