import Foundation

// MARK: - Supplier Quote
//
// "Agregar proveedor": what a supplier asks for a product, saved without receiving anything
// (POST /products/:id/suppliers). For a supplier that already sells it, the new price replaces the old one.

public struct SupplierQuote: Equatable, Sendable {
    let supplierId: String?
    let cost: Double?

    public init(supplierId: String?, cost: Double?) {
        (self.supplierId, self.cost) = (supplierId, cost)
    }

    public var missing: String? {
        if supplierId == nil { return "Elige un proveedor" }
        return (cost ?? 0) > 0 ? nil : "Escribe el costo"
    }

    /// `listed`: the cost of each supplier that already sells the product, by id.
    public func notice(listed: [String: Double]) -> String? {
        guard let old = supplierId.flatMap({ listed[$0] }) else { return nil }
        let before = ReportFormat.currency(old), after = cost.map { ReportFormat.currency($0) } ?? before
        return (cost ?? 0) > 0 && after != before ? "Ya lo vende: su costo pasa de \(before) a \(after)." : "Ya lo vende a \(before)."
    }
}
