import Foundation

// MARK: - Stock pace (the detail's "~2/día · cubre 12 d")
//
// The sales rate comes from the nightly stats (`StockAlert.rate`). With stock it also says how many days the stock
// covers; at zero it says what the product used to sell. No rate (new product, older server) or no sales: no line.

public enum StockPace {
    public static func text(stock: Int, perDay: Double?) -> String? {
        guard let perDay, perDay > 0 else { return nil }
        let rate = perDay >= 1 ? "\(Int(perDay.rounded()))" : String(format: "%.1f", perDay)
        guard stock > 0 else { return "vendía ~\(rate)/día" }
        return "~\(rate)/día · cubre \(Int((Double(stock) / perDay).rounded())) d"
    }
}
