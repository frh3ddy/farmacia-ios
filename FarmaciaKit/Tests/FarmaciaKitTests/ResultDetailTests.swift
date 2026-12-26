import Foundation
import Testing
@testable import FarmaciaKit

/// Board ResultadosDetalle: what's behind each line, always adding up to it.
@Suite("What's behind a result")
struct ResultDetailTests {
    private func decode<T: Decodable>(_ json: String) throws -> T { try JSONDecoder().decode(T.self, from: Data(json.utf8)) }

    private func sold(products: Int = 2) throws -> SoldGoods {
        let named = [#"{"productId":"a","productName":"Leche","unitsSold":14,"totalRevenue":"6580","totalCost":"5920"}"#,
                     #"{"productId":"b","productName":"Losartán","unitsSold":96,"totalRevenue":"7680","totalCost":"4610"}"#]
        let rest = (2..<max(2, products)).map { #"{"productId":"p\#($0)","productName":"P\#($0)","unitsSold":1,"totalRevenue":"100","totalCost":"60"}"# }
        let list = (named + rest).joined(separator: ",")
        return try decode(#"{"byProduct":[\#(list)],"byCategory":[{"categoryName":"Bebés","totalRevenue":"6580","totalCost":"5920"},{"categoryName":"Patente","totalRevenue":"7680","totalCost":"4610"}]}"#)
    }

    private static func result(sales: Decimal, cost: Decimal, merma: Decimal = 0, expenses: [StoreResult.Expense]? = []) -> StoreResult {
        StoreResult(sales: sales, returns: 0, cost: cost, yastas: 0, merma: merma, expenses: expenses)
    }

    // MARK: Ventas y costo

    @Test("categories and products from most to least sold, with a low margin in red")
    func sales() throws {
        let detail = try ResultDetail.salesAndCost(sold(), result: Self.result(sales: 14_900, cost: 10_530))
        #expect(detail.total == "$14,900 · −$10,530")
        #expect(detail.tabs.map(\.name) == ["Por categoría", "Por producto"])
        let rows = detail.tabs[1].rows
        #expect(rows.map(\.name) == ["Losartán", "Leche"])
        #expect(rows.map(\.amount) == ["$7,680", "$6,580"])
        #expect(rows[0].detail == "96 uds · costo $4,610")
        #expect(rows.map(\.tag) == ["margen 40%", "margen 10%"])
        #expect(rows.map(\.isLow) == [false, true])
        #expect(rows.map(\.productId) == ["b", "a"])
        #expect(detail.sum == "Productos $14,260 + montos sin producto $640 = $14,900, las Ventas de Resultados.")
    }

    @Test("given every sale with a product, or a discount on the whole sale, the sum says so")
    func sums() throws {
        let goods = try sold()
        #expect(ResultDetail.salesAndCost(goods, result: Self.result(sales: 14_260, cost: 10_530)).sum
            == "Suman $14,260 de ventas y $10,530 de costo, igual que en Resultados.")
        #expect(ResultDetail.salesAndCost(goods, result: Self.result(sales: 14_000, cost: 10_530)).sum
            == "Productos $14,260 − descuentos a toda la venta $260 = $14,000, las Ventas de Resultados.")
    }

    @Test("given many products, eight and the rest in one line, so the list still adds up")
    func more() throws {
        let tab = try ResultDetail.salesAndCost(sold(products: 12), result: Self.result(sales: 15_260, cost: 11_130)).tabs[1]
        #expect(tab.rows.count == 8)
        #expect(tab.more == .init(name: "y 4 productos más", amount: "$400"))
        #expect(tab.rows.last?.detail == "1 ud · costo $60")
    }

    // MARK: Ganancia

    @Test("the ones that earn most, or the lowest margins of every product")
    func gross() throws {
        let result = Self.result(sales: 14_260, cost: 10_530)
        let most = try ResultDetail.gross(sold(products: 12), days: nil, result: result, lowestFirst: false)
        #expect(most.tabs[0].rows.first?.name == "Losartán")
        #expect(most.tabs[0].rows.first?.amount == "$3,070")
        let lowest = try ResultDetail.gross(sold(products: 12), days: nil, result: result, lowestFirst: true)
        #expect(lowest.tabs[0].rows.first?.name == "Leche")
        #expect(most.tabs.count == 1)
    }

    @Test("day by day: the three lowest, and days without sales left out")
    func days() throws {
        let days: MarginDays = try decode(#"{"trends":[{"date":"2026-12-01","revenue":"100","cost":"65"},{"date":"2026-12-02","revenue":"0","cost":"0"},{"date":"2026-12-03","revenue":"200","cost":"160"},{"date":"2026-12-04","revenue":"100","cost":"60"},{"date":"2026-12-05","revenue":"100","cost":"66"}]}"#)
        let tab = try ResultDetail.gross(sold(), days: days, result: Self.result(sales: 14_260, cost: 10_530), lowestFirst: false).tabs[1]
        #expect(tab.name == "Por día")
        #expect(tab.days.map(\.margin) == [35, 20, 40, 34])
        #expect(tab.rows.map(\.amount) == ["20.0%", "34.0%", "35.0%"])
        #expect(tab.rows.first?.name == "Jueves 3 de diciembre")
    }

    // MARK: Merma

    private static let impact = #"{"summary":{"totalLoss":"1680","recovered":"360","shrinkage":"1320"},"byType":[{"type":"COUNT_CORRECTION","count":14,"lossCost":"420","gainCost":"210"},{"type":"EXPIRED","count":14,"lossCost":"820","gainCost":"0"},{"type":"DAMAGE","count":1,"lossCost":"440","gainCost":"0"},{"type":"FOUND","count":3,"lossCost":"0","gainCost":"150"},{"type":"RETURN","count":2,"lossCost":"0","gainCost":"99"}],"byProduct":[{"productId":"a","productName":"Amoxicilina","adjustmentCount":3,"totalLoss":"282"},{"productId":"b","productName":"Gasas","adjustmentCount":1,"totalLoss":"1398"},{"productId":"c","productName":"Encontrado","adjustmentCount":1,"totalLoss":"0"}]}"#

    @Test("losses by type and what was recovered; a customer's return isn't recovered merma")
    func merma() throws {
        let detail = try ResultDetail.merma(decode(Self.impact), result: Self.result(sales: 185_200, cost: 0, merma: 1_320))
        #expect(detail.total == "−$1,320")
        #expect(detail.totalNote == "Pérdidas $1,680 − recuperado $360. Es 0.7% de lo que vendió.")
        #expect(detail.tabs[0].rows.map(\.name) == ["Vencido", "Daño", "Conteo: había menos"])
        #expect(detail.tabs[0].rows.map(\.detail) == ["14 movimientos", "1 movimiento", nil])
        #expect(detail.tabs[0].recovered.map(\.name) == ["Conteo: había más", "Encontrado"])
        #expect(detail.tabs[0].recovered.map(\.amount) == ["+$210", "+$150"])
        // Each type opens Movimientos where its movements are.
        #expect(detail.tabs[0].rows.map(\.movements) == [.losses, .losses, .counts])
        #expect(detail.tabs[0].recovered.map(\.movements) == [.counts, .adjustments])
        #expect(detail.tabs[1].rows.map(\.name) == ["Gasas", "Amoxicilina"])
        #expect(detail.sum == "Pérdidas $1,680 − recuperado $360 = $1,320, la Merma de Resultados.")
    }

    // MARK: Gastos

    @Test("expenses by type, and the last months")
    func expenses() throws {
        let types: ExpenseShares = try decode(#"{"byType":[{"type":"PAYROLL","total":"8736.17","count":3},{"type":"RENT","total":"8500","count":1}]}"#)
        let months: ExpenseShares = try decode(#"{"byType":[],"byMonth":[{"month":"2026-10","total":"27719","count":4},{"month":"2026-11","total":"17236.17","count":4}]}"#)
        let result = Self.result(sales: 185_200, cost: 0, expenses: [.init(type: "PAYROLL", amount: Decimal(string: "8736.17")!), .init(type: "RENT", amount: 8_500)])
        let detail = ResultDetail.expenses(types, months: months, result: result)
        #expect(detail.total == "−$17,236")
        #expect(detail.tabs[0].rows.map(\.name) == ["PAYROLL", "RENT"])
        #expect(detail.tabs[0].rows.map(\.detail) == ["3 gastos", "1 gasto"])
        #expect(detail.tabs[0].rows.map(\.tag) == ["4.7% de ventas", "4.6% de ventas"])
        #expect(detail.tabs[1].rows.map(\.name) == ["Noviembre 2026", "Octubre 2026"])
        #expect(ResultDetail.expenses(types, months: nil, result: result).tabs.count == 1)
        #expect(detail.sum == "Suman $17,236, los gastos de la sucursal en Resultados.")
    }

    @Test("the four months that end with the range")
    func lastMonths() {
        #expect(ResultDetail.monthsStart(end: "2026-12-24") == "2026-09-01")
        #expect(ResultDetail.monthsStart(end: "2026-02-10") == "2025-11-01")
    }

    @Test("given a sum that doesn't match, it doesn't say it does")
    func mismatch() throws {
        let impact: MermaImpact = try decode(Self.impact), goods = try sold()
        #expect(ResultDetail.merma(impact, result: Self.result(sales: 100, cost: 0, merma: 999)).sum == nil)
        #expect(ResultDetail.salesAndCost(goods, result: Self.result(sales: 14_260, cost: 9_000)).sum == nil)
    }

    @Test("given a sale made after Resultados loaded, the gap has no made-up cause")
    func laterSale() throws {
        let goods: SoldGoods = try decode(#"{"byProduct":[{"productId":"a","productName":"A","unitsSold":1,"totalRevenue":"1100","totalCost":"660"}]}"#)
        let detail = ResultDetail.gross(goods, days: nil, result: Self.result(sales: 1_000, cost: 600), lowestFirst: false)
        #expect(detail.totalNote == "Lo que se vendió menos lo que costó.")
        // With the same cost, it's a discount on a whole sale.
        let discount = ResultDetail.gross(goods, days: nil, result: Self.result(sales: 1_050, cost: 660), lowestFirst: false)
        #expect(discount.totalNote == "$50 menos que la suma de los productos, por descuentos a toda la venta.")
    }

    @Test("the sum goes under the list it adds up, not under months or days")
    func sumPerTab() throws {
        let types: ExpenseShares = try decode(#"{"byType":[{"type":"RENT","total":"5000","count":1}],"byMonth":[{"month":"2026-11","total":"9000","count":1}]}"#)
        let expenses = ResultDetail.expenses(types, months: types, result: Self.result(sales: 0, cost: 0, expenses: [.init(type: "RENT", amount: 5_000)]))
        #expect(expenses.tabs.map(\.showsSum) == [true, false])
        let days: MarginDays = try decode(#"{"trends":[{"date":"2026-12-01","revenue":"100","cost":"65"},{"date":"2026-12-02","revenue":"100","cost":"60"}]}"#)
        let gross = try ResultDetail.gross(sold(), days: days, result: Self.result(sales: 14_260, cost: 10_530), lowestFirst: false)
        #expect(gross.tabs.map(\.showsSum) == [true, false])
    }

    @Test("given nothing in the period, no rows")
    func empty() throws {
        let none: SoldGoods = try decode(#"{"byProduct":[]}"#)
        let detail = ResultDetail.salesAndCost(none, result: Self.result(sales: 0, cost: 0))
        #expect(detail.tabs.flatMap(\.rows).isEmpty)
        #expect(detail.sum == nil)
        let nothing: MermaImpact = try decode(#"{"summary":{"totalLoss":"0","recovered":"0","shrinkage":"0"},"byType":[],"byProduct":[]}"#)
        let merma = ResultDetail.merma(nothing, result: Self.result(sales: 100, cost: 0))
        #expect(merma.sum == nil)
        #expect(merma.totalNote == "No se perdió nada en este periodo.")
        let noShares: ExpenseShares = try decode(#"{"byType":[]}"#)
        #expect(ResultDetail.expenses(noShares, months: nil, result: Self.result(sales: 100, cost: 0)).sum == nil)
    }
}
