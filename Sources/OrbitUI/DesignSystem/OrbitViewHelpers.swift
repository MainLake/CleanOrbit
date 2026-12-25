import Foundation
import OrbitDomain
import SwiftUI

extension View {
    /// Los dibujos pequeños se pulsan con comodidad aunque midan 10 puntos.
    func iconHitArea(_ size: CGFloat = 28) -> some View {
        frame(minWidth: size, minHeight: size).contentShape(Rectangle())
    }

    /// VoiceOver lee qué se marca y si ya lo está, en vez del nombre del dibujo.
    func selectionAccessibility(_ title: String, isSelected: Bool) -> some View {
        accessibilityLabel(title)
            .accessibilityValue(isSelected ? "Marcado" : "Sin marcar")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

extension SpaceNode {
    static let home = FileManager.default.homeDirectoryForCurrentUser

    /// Nombre que ve el usuario en Finder: "Escritorio" y no "Desktop".
    var displayName: String { HomeFolderName.display(for: url, home: Self.home) }
}
