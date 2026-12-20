import Foundation

/// Carpetas ya medidas, para moverse por ellas sin volver a leer el disco.
public struct SpaceMapIndex: Sendable {
    private var nodes: [String: SpaceNode] = [:]

    public init() {}

    public func node(at url: URL) -> SpaceNode? {
        nodes[Self.key(url)]
    }

    /// Guarda la carpeta con todo su desglose y corrige los totales de las que la contienen.
    public mutating func insert(_ node: SpaceNode) {
        removeDetail(under: node.url)
        store(node)
        updateAncestors(of: node.url, replacement: node)
    }

    /// Descuenta un elemento que ya no está ahí.
    public mutating func remove(_ url: URL) {
        removeDetail(under: url)
        updateAncestors(of: url, replacement: nil)
    }

    private mutating func store(_ node: SpaceNode) {
        guard node.isDirectory else { return }
        nodes[Self.key(node.url)] = node.withChildren(node.children.map { $0.withChildren([]) })
        for child in node.children where !child.children.isEmpty { store(child) }
    }

    private mutating func removeDetail(under url: URL) {
        let key = Self.key(url)
        nodes = nodes.filter { $0.key != key && !$0.key.hasPrefix(key + "/") }
    }

    private mutating func updateAncestors(of url: URL, replacement: SpaceNode?) {
        var childURL = url
        var newChild = replacement?.withChildren([])
        while childURL.path != "/" {
            let parentURL = childURL.deletingLastPathComponent()
            guard let parent = nodes[Self.key(parentURL)],
                  let old = parent.children.first(where: { Self.key($0.url) == Self.key(childURL) }) else { return }
            var children = parent.children.filter { $0.id != old.id }
            if let newChild, newChild.allocatedBytes > 0 { children.append(newChild) }
            children.sort { $0.allocatedBytes > $1.allocatedBytes }

            let updated = parent.withChildren(
                children, allocatedBytes: parent.allocatedBytes - old.allocatedBytes + (newChild?.allocatedBytes ?? 0)
            )
            nodes[Self.key(parentURL)] = updated
            newChild = updated.withChildren([])
            childURL = parentURL
        }
    }

    private static func key(_ url: URL) -> String { url.standardizedFileURL.path }
}
