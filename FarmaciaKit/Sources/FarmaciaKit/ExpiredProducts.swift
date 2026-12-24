import Foundation

// MARK: - Expired Products
//
// The server has no "expired" filter (ops: keep it app-side). Vencidos is the expiring list (`filter=expiring`
// holds expired lots too) narrowed to the products that have a lot already past its date, using the lots the
// app loads from /inventory/aging/expiring for the row lines.

public enum ExpiredProducts {
    /// The ids of the products with at least one expired lot.
    public static func ids(lots: [String: [RowLot]]) -> Set<String> {
        Set(lots.compactMap { id, lots in lots.contains { $0.isExpired } ? id : nil })
    }

    /// `ids` in their order, keeping only the expired ones.
    public static func narrow(_ ids: [String], to expired: Set<String>) -> [String] {
        ids.filter(expired.contains)
    }
}
