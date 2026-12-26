import Foundation

// MARK: - Profit and Loss
//
// The parts of GET /inventory/reports/profit-loss that `StoreResult` is made of.

public struct PLRevenue: Decodable, Sendable {
    public let sales: String
    public let returns: String?
    public let yastasServiceRevenue: String?
}

public struct PLCostOfGoodsSold: Decodable, Sendable {
    /// Net of the cost of the units that came back.
    public let total: String
}

public struct ExpenseBreakdown: Decodable, Sendable {
    public let type: String
    public let amount: String
}

public struct PLOperatingExpenses: Decodable, Sendable {
    public struct General: Decodable, Sendable {
        public let total: String
    }

    /// The stores' expenses; the general ones come apart.
    public let byType: [ExpenseBreakdown]
    /// Only for the whole business: a store's result doesn't count them.
    public let general: General?
    /// Net merma: losses − recovered.
    public let shrinkage: String
}
