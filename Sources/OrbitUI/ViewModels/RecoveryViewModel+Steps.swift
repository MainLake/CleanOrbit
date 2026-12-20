import Foundation
import OrbitDomain

/// Lo que cada paso muestra.
extension RecoveryViewModel {
    public func items(in step: RecoveryStep) -> [CleanupItem] {
        let items = scan.report?.items.filter { step.categories.contains($0.category) } ?? []
        // En proyectos ayuda más ver primero los que llevan más tiempo parados.
        guard step == .projects else { return items }
        return items.sorted { ($0.lastUsedAt ?? .distantFuture) < ($1.lastUsedAt ?? .distantFuture) }
    }

    public var personalFiles: [StorageInsight] {
        scan.visibleInsights.filter { $0.kind == .personalFile }
    }

    public func bytes(in step: RecoveryStep) -> Int64 {
        step == .personalFiles
            ? personalFiles.reduce(0) { $0 + $1.allocatedBytes }
            : items(in: step).reduce(0) { $0 + $1.allocatedBytes }
    }

    public func selectedBytes(in step: RecoveryStep) -> Int64 {
        items(in: step).filter(\.isSelected).reduce(0) { $0 + $1.allocatedBytes }
    }

    /// Recomendados que todavía no están marcados.
    public func unselectedSuggestions(in step: RecoveryStep) -> [CleanupItem] {
        step.suggestedItems(from: items(in: step)).filter { !$0.isSelected }
    }

    public func selectSuggestions(in step: RecoveryStep) {
        scan.select(Set(unselectedSuggestions(in: step).map(\.id)))
    }

    /// Lo que sigue ocupando espacio al terminar, y por qué.
    public var remaining: [(title: String, reason: String, bytes: Int64)] {
        let kept = RecoveryStep.allCases.map { step in
            (title: step.title, reason: String(localized: "No lo has limpiado."), bytes: bytes(in: step))
        }
        let managed = [
            (StorageInsight.Kind.appData, String(localized: "Puede tener contenido tuyo. Se libera desde cada app.")),
            (.system, String(localized: "Lo administran macOS y Xcode."))
        ].map { kind, reason in
            (
                title: kind.title, reason: reason,
                bytes: scan.visibleInsights.filter { $0.kind == kind }.reduce(Int64(0)) { $0 + $1.allocatedBytes }
            )
        }
        return (kept + managed).filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
    }
}
