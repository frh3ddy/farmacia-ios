import Foundation

// MARK: - Valuation Report
//
// GET /inventory/reports/valuation: what the stock on the shelves cost, product by product and lot by lot.

public struct ValuationReport: Decodable, Sendable {
    public let asOfDate: Date?
    public let locationId: String?
    public let summary: ValuationSummary
    public let byProduct: [ProductValuation]
    public let agingSummary: AgingSummary?
}

public struct ValuationSummary: Decodable, Sendable {
    public let totalUnits: Int
    /// The shelves only, never `inTransitValue`.
    public let totalValue: String
    public let totalProducts: Int
    public let averageCostPerUnit: String
    /// Shipped between stores and not yet received; only without a `locationId`.
    public let inTransitValue: String?
}

public struct ProductValuation: Decodable, Identifiable, Sendable {
    public let productId: String
    public let productName: String
    public let sku: String?
    public let totalQuantity: Int
    public let totalValue: String
    public let averageCost: String
    public let batches: [BatchValuation]?

    public var id: String { productId }
}
