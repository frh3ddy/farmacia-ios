import Foundation

/// GET /inventory/reports/receiving-summary: what arrived from suppliers in some dates.
public struct ReceivingSummaryReport: Decodable, Sendable {
    public let summary: Summary
    public let bySupplier: [Supplier]
    public let byProduct: [Product]

    public struct Summary: Decodable, Sendable {
        public let totalReceivings: Int
        public let totalQuantity: Int
        public let totalCost: String
    }

    public struct Supplier: Decodable, Sendable {
        /// nil: received without choosing one.
        public let supplierId: String?
        public let supplierName: String
        public let receivingCount: Int
        public let totalQuantity: Int
        public let totalCost: String
    }

    public struct Product: Decodable, Sendable {
        public let productId: String
        public let productName: String
        public let receivingCount: Int
        public let totalQuantity: Int
        public let totalCost: String
        public let averageCost: String
    }
}
