import Foundation

/// One line of the quick sheet's Lotes card: "L-2405 · 26 uds · cad. 15 jun 2027 · $11.22".
/// The cost only for roles that see costs.
public enum QuickLotLine {
    public static func text(batchNumber: String?, quantity: Int, expiry: Date?, unitCost: String, canViewCosts: Bool) -> String {
        var parts = [
            batchNumber.flatMap { $0.isEmpty ? nil : $0 } ?? "Sin lote",
            quantity == 1 ? "1 ud" : "\(quantity) uds",
            expiry.map { "cad. \(Expiry.display($0))" } ?? "sin caducidad",
        ]
        if canViewCosts { parts.append(ReportFormat.currency(unitCost)) }
        return parts.joined(separator: " · ")
    }
}
