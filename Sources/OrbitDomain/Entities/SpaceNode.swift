import Foundation

/// Nodo jerárquico para el mapa del disco.
public struct SpaceNode: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let humanHint: String?
    public let url: URL
    public let allocatedBytes: Int64
    public let isDirectory: Bool
    public let safetyLevel: SafetyLevel
    public let children: [SpaceNode]
    /// Subcarpetas directas que macOS no permitió leer y que faltan en el total.
    public let unreadableChildNames: [String]
    /// Carpetas bloqueadas a cualquier profundidad: si hay alguna, `allocatedBytes` es un mínimo.
    public let unreadableFolderCount: Int

    public init(
        id: UUID = UUID(),
        name: String,
        humanHint: String? = nil,
        url: URL,
        allocatedBytes: Int64,
        isDirectory: Bool,
        safetyLevel: SafetyLevel,
        children: [SpaceNode] = [],
        unreadableChildNames: [String] = [],
        unreadableFolderCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.humanHint = humanHint
        self.url = url
        self.allocatedBytes = allocatedBytes
        self.isDirectory = isDirectory
        self.safetyLevel = safetyLevel
        self.children = children
        self.unreadableChildNames = unreadableChildNames
        self.unreadableFolderCount = unreadableFolderCount
    }

    public func withChildren(_ children: [SpaceNode], allocatedBytes: Int64? = nil) -> SpaceNode {
        SpaceNode(
            id: id, name: name, humanHint: humanHint, url: url, allocatedBytes: allocatedBytes ?? self.allocatedBytes,
            isDirectory: isDirectory, safetyLevel: safetyLevel, children: children,
            unreadableChildNames: unreadableChildNames, unreadableFolderCount: unreadableFolderCount
        )
    }
}
