import Foundation

/// Carpeta o archivo medido, con el detalle de sus mayores elementos.
struct MeasuredNode: Sendable {
    let name: String
    let isDirectory: Bool
    var bytes: Int64 = 0
    var unreadableFolders = 0
    var isUnreadable = false
    /// Solo los mayores. Vacío en carpetas pequeñas, que se miden al abrirlas.
    var children: [MeasuredNode] = []
    var unreadableChildNames: [String] = []

    mutating func add(_ child: MeasuredNode) {
        bytes += child.bytes
        unreadableFolders += child.unreadableFolders
        if child.isUnreadable { unreadableChildNames.append(child.name) }
        if child.bytes > 0 { children.append(child) }
    }

    mutating func keepLargestChildren(_ limit: Int) {
        children.sort { $0.bytes > $1.bytes }
        children = Array(children.prefix(limit))
    }
}

/// Mide una carpeta y guarda el desglose de sus subcarpetas en una sola pasada.
enum DirectoryTreeScanner {
    /// Por debajo de este tamaño no se guarda el desglose: medirlo al abrirlo es inmediato.
    private static let detailThreshold: Int64 = 20_000_000

    static func measure(at url: URL, childLimit: Int) -> MeasuredNode {
        let rootName = url.lastPathComponent
        var open: [MeasuredNode] = []
        var result = MeasuredNode(name: rootName, isDirectory: false)

        func close(_ node: MeasuredNode) {
            if open.isEmpty { result = node } else { open[open.count - 1].add(node) }
        }

        APFSFileScanner.walk(at: url) { event in
            switch event {
            case .enterDirectory(let name):
                open.append(MeasuredNode(name: open.isEmpty ? rootName : name, isDirectory: true))
            case .leaveDirectory(let isReadable):
                guard var node = open.popLast() else { return }
                if !isReadable {
                    node.isUnreadable = true
                    node.unreadableFolders += 1
                }
                node.keepLargestChildren(node.bytes >= detailThreshold ? childLimit : 0)
                close(node)
            case .file(let name, let bytes, _):
                close(MeasuredNode(name: open.isEmpty ? rootName : name, isDirectory: false, bytes: bytes))
                // Evita acumular miles de archivos pequeños en memoria.
                if let last = open.indices.last, open[last].children.count > childLimit * 8 {
                    open[last].keepLargestChildren(childLimit)
                }
            case .unreadableItem(let name):
                close(MeasuredNode(name: name, isDirectory: false, unreadableFolders: 1))
            }
        }
        return result
    }
}
