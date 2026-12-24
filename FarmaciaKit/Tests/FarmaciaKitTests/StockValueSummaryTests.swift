import Foundation
import Testing
@testable import FarmaciaKit

/// Inicio's "Valor del inventario · hoy" card.
@Suite("The stock's value today")
struct StockValueSummaryTests {
    private func inventory(costs: Bool = true) throws -> InventorySummary {
        let bucket = #"{"units":0,"value":"0"}"#
        let value = costs ? #","totalValue":"412380.4","aging":{"under30Days":\#(bucket),"days30to60":\#(bucket),"days60to90":\#(bucket),"over90Days":{"units":9,"value":"105760"}}"# : ""
        return try JSONDecoder().decode(InventorySummary.self, from: Data(#"{"totalUnits":9846,"totalProducts":3\#(value)}"#.utf8))
    }

    private func lot(_ value: Double?, expired: Bool) -> ExpiringBatchInfo {
        ExpiringBatchInfo(batchId: "\(value ?? 0)\(expired)", quantity: 1, unitCost: value, cashValue: value, expiryDate: Date(), daysUntilExpiry: expired ? 0 : 5,
                          isExpired: expired, batchNumber: nil, supplierName: nil, receivedAt: Date())
    }

    @Test("given the board's store, should split what's expired from what expires within 90 days")
    func board() throws {
        let lots = [lot(2000, expired: true), lot(140, expired: true), lot(18420, expired: false), lot(nil, expired: false)]
        let summary = try #require(StockValueSummary(try inventory(), lots: lots))
        #expect(summary.total == "$412,380" && summary.units == "9,846 piezas en estante")
        #expect(summary.rows == [
            .init(label: "Ya vencido", amount: "$2,140", dot: .critical),
            .init(label: "Vence en los próximos 90 días", amount: "$18,420", dot: .caution),
            .init(label: "Más de 90 días en estante", amount: "$105,760", dot: .neutral),
        ])
    }

    @Test("given nothing expired, the row should be quiet")
    func nothingExpired() throws {
        #expect(StockValueSummary(try inventory(), lots: [])?.rows.first == .init(label: "Ya vencido", amount: "$0", dot: .neutral))
    }

    @Test("given the lots didn't load, should leave their rows out instead of showing $0")
    func lotsMissing() throws {
        #expect(StockValueSummary(try inventory(), lots: nil)?.rows.map(\.label) == ["Más de 90 días en estante"])
    }

    @Test("given a cashier, whose report has no costs, there's no card")
    func cashier() throws {
        #expect(StockValueSummary(try inventory(costs: false), lots: nil) == nil)
    }
}
