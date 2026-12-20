import OrbitDomain
import SwiftUI

/// Texto de la confirmación del mapa: qué se va a quitar y qué se puede perder.
struct SpaceRemovalMessage: View {
    let node: SpaceNode
    let removal: ManualRemoval?

    var body: some View {
        let summary = Text("\(node.url.path)\n\(OrbitByteFormatter.string(fromBytes: node.allocatedBytes)). Puedes recuperarlo mientras siga en la Papelera.")
        if let warning {
            Text(verbatim: warning) + Text(verbatim: "\n\n") + summary
        } else {
            summary
        }
    }

    private var warning: String? {
        switch removal {
        case .toolData:
            return String(localized: "Es la carpeta de una herramienta. Puede guardar sus ajustes, claves y conversaciones, y sin ella quizá deje de funcionar. Cierra antes la herramienta.")
        case .personal(inICloud: true):
            return String(localized: "Es tuyo y no se vuelve a crear. También se quitará de iCloud y de tus otros dispositivos.")
        case .personal(inICloud: false):
            return String(localized: "Es tuyo y no se vuelve a crear.")
        case .allowed, .blocked, nil:
            return nil
        }
    }
}
