import Foundation
import FarmaciaKit

// MARK: - Profit & Loss Report
// Backend returns: { period, locationId, revenue, costOfGoodsSold, grossProfit, operatingExpenses, netProfit, summary }

struct ProfitLossReport: Decodable {
    let period: ReportPeriod
    let locationId: String?
    let revenue: PLRevenue
    let costOfGoodsSold: PLCostOfGoodsSold
    let grossProfit: PLGrossProfit
    let operatingExpenses: PLOperatingExpenses
    let netProfit: PLNetProfit
    let summary: PLSummary?
    /// The range's unpaid bills; not in `netProfit`.
    let pendingExpenses: PendingBills?
}

struct PLGrossProfit: Decodable {
    let amount: String
    let marginPercent: String
}

struct PLNetProfit: Decodable {
    let amount: String
    let marginPercent: String
}

struct PLSummary: Decodable {
    let totalRevenue: String
    let totalCOGS: String
    let grossProfit: String
    let grossMarginPercent: String
    let totalOperatingExpenses: String
    let netProfit: String
    let netMarginPercent: String
    let salesCount: Int
    let expenseCount: Int
}

// MARK: - Receiving Summary Report
// Backend returns: { period, locationId, summary: { totalReceivings, totalQuantity, totalCost, averageCostPerUnit }, bySupplier, byProduct }

struct ReceivingSummaryReport: Decodable {
    let period: ReportPeriod
    let locationId: String?
    let summary: ReceivingSummaryData
    let bySupplier: [SupplierReceivingSummary]?
    let byProduct: [ProductReceivingSummary]?
}

struct ReceivingSummaryData: Decodable {
    let totalReceivings: Int
    let totalQuantity: Int
    let totalCost: String
    let averageCostPerUnit: String
}

struct SupplierReceivingSummary: Decodable, Identifiable {
    let supplierId: String?
    let supplierName: String
    let receivingCount: Int
    let totalQuantity: Int
    let totalCost: String
    
    var id: String { supplierId ?? supplierName }
}

struct ProductReceivingSummary: Decodable, Identifiable {
    let productId: String
    let productName: String
    let receivingCount: Int
    let totalQuantity: Int
    let totalCost: String
    let averageCost: String
    
    var id: String { productId }
}

// MARK: - API Response Wrappers

struct ValuationReportResponse: Decodable {
    let success: Bool
    let data: ValuationReport
}

struct ReceivingSummaryReportResponse: Decodable {
    let success: Bool
    let data: ReceivingSummaryReport
}
