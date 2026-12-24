import Foundation

// MARK: - Margin at the lot that leaves next
//
// The board's "Con el lote que sale ahora: 39% · $18.60 por unidad", under the margin: the margin if the next sale
// takes from the oldest lot with stock (FIFO), shown only when that lot's cost differs from the cost the screen
// shows (`UnitCost.pick`), so it says something new. Owner / manager (the lots come from the valuation report).

public enum NextLotMargin {
    public static func make(price: Double?, shownCost: Double?, lots: [BatchValuation]) -> PriceMargin? {
        guard let price, let shownCost,
              let next = BatchValuation.nextOut(lots),
              let cost = Double(next.unitCost),
              abs(cost - shownCost) > 0.004 else { return nil }
        return PriceMargin(price: price, cost: cost)
    }
}
