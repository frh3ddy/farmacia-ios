import Foundation

// MARK: - Cost rose + thin margin
//
// The board's warning under Margen: "El costo subió con la compra del 16 dic · margen bajo (menos de 20%)". It shows
// when the shown supplier's last purchase cost more than the one before AND the margin is under the store's
// low-margin threshold (Ajustes → `lowMarginPct`, default 20%; the app doesn't read the setting yet, so the default).

public enum CostRiseWarning {
    public static let defaultLowMarginPct: Double = 20

    public static func isActive(price: Double?, cost: Double, previousCost: Double?,
                                lowMarginPct: Double = defaultLowMarginPct) -> Bool {
        guard let price, let previousCost, cost > previousCost,
              let margin = Margin.percent(price: price, cost: cost) else { return false }
        return margin < lowMarginPct
    }
}
