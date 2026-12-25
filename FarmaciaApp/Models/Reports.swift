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

// MARK: - API Response Wrappers

struct ValuationReportResponse: Decodable {
    let success: Bool
    let data: ValuationReport
}

struct ReportResponse<T: Decodable>: Decodable {
    let success: Bool
    let data: T
}
