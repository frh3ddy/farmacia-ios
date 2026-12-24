import Foundation

// MARK: - Stock pace (the detail's "~2/día · cubre 12 d")
//
// The sales rate comes from the nightly stats (`StockAlert.rate`). With stock it also says how many days the stock
// covers; at zero it says what the product used to sell. No rate (new product, older server) or no sales: no line.

public enum StockPace {
    /// `expired`: units past their date. They can't be sold, so "vendibles" replaces the days of cover.
    public static func text(stock: Int, perDay: Double?, expired: Int = 0) -> String? {
        let sellable = expired > 0 && stock > 0 ? "\(max(0, stock - expired)) vendibles" : nil
        guard let perDay, perDay > 0 else { return sellable }
        let rate = perDay >= 1 ? "\(Int(perDay.rounded()))" : String(format: "%.1f", perDay)
        guard stock > 0 else { return "vendía ~\(rate)/día" }
        return "~\(rate)/día · " + (sellable ?? "cubre \(Int((Double(stock) / perDay).rounded())) d")
    }
}
