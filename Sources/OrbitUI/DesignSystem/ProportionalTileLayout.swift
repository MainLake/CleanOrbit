import CoreGraphics

/// Reparte un ancho entre bloques según su peso, con un mínimo legible y sin salirse nunca del espacio disponible.
enum ProportionalTileLayout {
    static func widths(weights: [Double], totalWidth: CGFloat, spacing: CGFloat, minimum: CGFloat) -> [CGFloat] {
        guard !weights.isEmpty else { return [] }
        let available = max(0, totalWidth - spacing * CGFloat(weights.count - 1))
        let equalShare = available / CGFloat(weights.count)
        guard equalShare > minimum else { return weights.map { _ in equalShare } }

        // Los bloques que no llegan al mínimo lo reciben; el resto se reparte lo que queda.
        var pinned = Set<Int>()
        while true {
            let flexible = weights.indices.filter { !pinned.contains($0) }
            let flexibleWeight = flexible.reduce(0) { $0 + weights[$1] }
            let remaining = available - minimum * CGFloat(pinned.count)
            let width: (Int) -> CGFloat = { index in
                flexibleWeight > 0
                    ? remaining * CGFloat(weights[index] / flexibleWeight)
                    : remaining / CGFloat(flexible.count)
            }
            let tooSmall = flexible.filter { width($0) < minimum }
            if tooSmall.isEmpty {
                return weights.indices.map { pinned.contains($0) ? minimum : width($0) }
            }
            pinned.formUnion(tooSmall)
        }
    }
}
