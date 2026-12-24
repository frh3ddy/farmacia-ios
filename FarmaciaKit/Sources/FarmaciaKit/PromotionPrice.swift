import Foundation

// MARK: - Promoción price
//
// The board's Promoción under the expiry notice: "descuento en el lote que caduca". There is no promotion in the
// system (Fredy chose, 2026-12-19, to lower the price instead), so the button opens Editar precio on a suggested
// price: 10% off, rounded down to a whole peso, never below the cost. The new price covers the whole product and
// nothing restores it by itself.

public enum PromotionPrice {
    public static let discountPct: Double = 10

    public static func suggested(price: Double?, cost: Double?) -> Double? {
        guard let price, price > 0 else { return nil }
        let target = (price * (1 - discountPct / 100)).rounded(.down)
        guard target >= 1 else { return nil }
        if let cost, target < cost { return nil }
        return target
    }
}
