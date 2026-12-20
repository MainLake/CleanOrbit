import Foundation
import OrbitDomain

/// Borrado definitivo, restringido a ~/.Trash y a los mismos archivos que se conocían.
extension WorkspaceTrashService {
    public func permanentlyDeleteFromTrash(_ targets: [TrashDeletionTarget]) async -> TrashBatchResult {
        await Task.detached(priority: .userInitiated) {
            var records: [TrashedItemRecord] = []
            var failures: [TrashItemFailure] = []

            for target in targets {
                // Seguro físico inquebrantable: removeItem jamás puede ejecutarse fuera de ~/.Trash/
                guard let path = ItemPath.resolvingContainer(of: target.url), path.hasPrefix(trashPrefix) else {
                    let reason = String(localized: "Solo se puede borrar para siempre lo que está en la Papelera.")
                    failures.append(TrashItemFailure(url: target.url, humanReason: reason))
                    continue
                }
                // No sigue enlaces: lo que se borra es el enlace, nunca su destino.
                guard (try? FileManager.default.attributesOfItem(atPath: path)) != nil else { continue }
                if let reason = Self.identityFailure(atPath: path, expected: target.expectedFileNumber) {
                    failures.append(TrashItemFailure(url: target.url, humanReason: reason))
                    continue
                }
                do {
                    try FileManager.default.removeItem(atPath: path)
                    records.append(TrashedItemRecord(originalURL: target.url, trashedURL: nil))
                } catch let nsError as NSError {
                    let reason = Self.humanize(error: nsError, url: target.url)
                    failures.append(TrashItemFailure(url: target.url, humanReason: reason))
                }
            }
            return TrashBatchResult(records: records, failures: failures)
        }.value
    }

    /// nil si es el archivo esperado; si no, por qué no se borra.
    private static func identityFailure(atPath path: String, expected: UInt64?) -> String? {
        guard let expected, let current = WorkspaceTrashRestorer.fileNumber(atPath: path) else {
            return String(localized: "No se pudo comprobar que sea el mismo elemento, así que no se borró. Puedes borrarlo tú desde la Papelera.")
        }
        guard current == expected else {
            return String(localized: "Ya no es el mismo elemento que estaba en la Papelera, así que no se borró.")
        }
        return nil
    }
}
