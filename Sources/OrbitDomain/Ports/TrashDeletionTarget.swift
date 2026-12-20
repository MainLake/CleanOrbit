import Foundation

/// Lo que se quiere borrar para siempre: no basta la ruta, tiene que ser el mismo archivo que se conocía.
public struct TrashDeletionTarget: Sendable, Equatable {
    public let url: URL
    /// Número de archivo en disco. Sin él no se puede comprobar que sea el mismo, así que no se borra.
    public let expectedFileNumber: UInt64?

    public init(url: URL, expectedFileNumber: UInt64?) {
        self.url = url
        self.expectedFileNumber = expectedFileNumber
    }
}
