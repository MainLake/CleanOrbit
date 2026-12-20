import CoreGraphics
@testable import OrbitUI
import Testing

@Suite("OrbitUI — Bloques de Space Map")
struct ProportionalTileLayoutTests {
    @Test("Los bloques ocupan el ancho exacto y respetan el mínimo", arguments: [
        [31.1, 28.1, 15.3, 7.6, 5.6, 4.5], [1000, 1, 1, 1, 1, 1], [5], [0, 0]
    ] as [[Double]])
    func fillsAvailableWidth(weights: [Double]) {
        let widths = ProportionalTileLayout.widths(weights: weights, totalWidth: 663, spacing: 6, minimum: 92)
        let total = widths.reduce(0, +) + 6 * CGFloat(weights.count - 1)
        #expect(abs(total - 663) < 0.01)
        #expect(widths.allSatisfy { $0 >= 92 })
    }

    @Test("Si no cabe el mínimo, reparte por igual sin desbordar")
    func shrinksWhenTooNarrow() {
        let widths = ProportionalTileLayout.widths(weights: [9, 1, 1], totalWidth: 212, spacing: 6, minimum: 92)
        #expect(widths.allSatisfy { abs($0 - 200 / 3) < 0.01 })
    }
}
