import Foundation

// MARK: - Store Result
//
// Board Resultados: what a store sold, what it cost and what it leaves, for any period. The lines
// add up on screen. `expenses` is nil for a manager, who sees goods only (never expenses, Yastás
// or net profit).

public struct StoreResult: Equatable, Sendable {
    public struct Expense: Equatable, Sendable {
        public let type: String
        public let amount: Decimal

        public init(type: String, amount: Decimal) {
            self.type = type
            self.amount = amount
        }
    }

    public enum Kind: Hashable, Sendable {
        case sales, cost, gross, yastas, merma, leaves
        /// Every expense together, in Comparar.
        case expenses
        /// One type of expense, by its server name.
        case expense(String)
    }

    /// What a line opens.
    public enum Detail: Hashable, Sendable {
        case salesAndCost, gross, merma, expenses
    }

    public struct Line: Equatable, Sendable {
        public let kind: Kind
        /// For an expense, its server type: the app names it.
        public let label: String
        public let amount: String
        public let percent: String?
        /// 0…1 of the sales; nil without sales.
        public let bar: Double?
        public let tone: Tone
        public let note: String?
        public let detail: Detail?
    }

    public struct Cell: Equatable, Sendable {
        public let amount: String
        public let percent: String?
        public let tone: Tone
    }

    public struct ComparisonRow: Equatable, Sendable {
        public let kind: Kind
        public let label: String
        public let hint: String
        /// One per store, in order; nil: that store didn't load.
        public let cells: [Cell?]
        public let detail: Detail?
    }

    public let grossSales: Decimal
    public let returns: Decimal
    public let cost: Decimal
    public let yastas: Decimal
    /// Net: lost − found.
    public let merma: Decimal
    public let expenses: [Expense]?

    public init(sales: Decimal, returns: Decimal, cost: Decimal, yastas: Decimal, merma: Decimal, expenses: [Expense]?) {
        grossSales = sales
        self.returns = returns
        self.cost = cost
        self.yastas = yastas
        self.merma = merma
        self.expenses = expenses
    }

    public init(revenue: PLRevenue, costOfSales: PLCostOfGoodsSold, expenses: PLOperatingExpenses) {
        func value(_ text: String?) -> Decimal { StoreMonthResult.decimal(text) ?? 0 }
        self.init(sales: value(revenue.sales), returns: value(revenue.returns), cost: value(costOfSales.total),
                  yastas: value(revenue.yastasServiceRevenue), merma: value(expenses.shrinkage),
                  expenses: expenses.byType.map { Expense(type: $0.type, amount: value($0.amount)) })
    }

    /// A manager's: the dashboard's sales are of products, already less returns. Nil without the cost or the merma.
    public init?(goods sales: SalesSummary, merma: String?) {
        guard let sold = StoreMonthResult.decimal(sales.totalRevenue), let cost = StoreMonthResult.decimal(sales.totalCOGS),
              let merma = StoreMonthResult.decimal(merma) else { return nil }
        self.init(sales: sold, returns: 0, cost: cost, yastas: 0, merma: merma, expenses: nil)
    }

    /// Net of returns: every % is over this.
    public var sales: Decimal { grossSales - returns }
    public var gross: Decimal { sales - cost }
    public var expensesTotal: Decimal { (expenses ?? []).reduce(0) { $0 + $1.amount } }
    public var leaves: Decimal { expenses == nil ? gross - merma : gross + yastas - merma - expensesTotal }

    /// Pesos of every $100 sold; nil without sales.
    public func perHundred(_ amount: Decimal) -> Int? {
        sales > 0 ? StoreMonthResult.whole(amount / sales * 100) : nil
    }

    private func percent(_ amount: Decimal) -> String? {
        perHundred(amount).map { $0 < 0 ? "−\(-$0)%" : "\($0)%" }
    }

    // MARK: One store

    public func lines(seesMermaDetail: Bool) -> [Line] {
        let isGoodsOnly = expenses == nil
        func line(_ kind: Kind, _ label: String, _ signed: Decimal, share: Decimal? = nil, plus: Bool = false, tone: Tone = .neutral,
                  note: String? = nil, detail: Detail? = nil) -> Line {
            Line(kind: kind, label: label, amount: StoreMonthResult.money(signed, plus: plus), percent: share.flatMap(percent),
                 bar: sales > 0 ? share.map { min(1, max(0, NSDecimalNumber(decimal: $0 / sales).doubleValue)) } : nil,
                 tone: tone, note: note, detail: detail)
        }

        var lines = [
            line(.sales, isGoodsOnly ? "Ventas de productos" : "Ventas", sales,
                 note: returns == 0 ? nil : "Ventas \(StoreMonthResult.money(grossSales)) − devoluciones \(StoreMonthResult.money(returns))",
                 detail: .salesAndCost),
            line(.cost, "Costo de lo vendido", -cost, share: cost, detail: .salesAndCost),
            line(.gross, "Ganancia en mercancía", gross, share: gross, detail: .gross),
        ]
        if !isGoodsOnly, yastas != 0 {
            lines.append(line(.yastas, "Comisiones Yastás", yastas, plus: true))
        }
        lines.append(line(.merma, "Merma", -merma, share: merma, plus: true, tone: Self.mermaTone(merma),
                          note: "Vencido, dañado y faltantes, menos lo que apareció."
                              + (seesMermaDetail ? "" : " El detalle lo ven dueño y encargado."),
                          detail: seesMermaDetail ? .merma : nil))
        lines += (expenses ?? []).map {
            line(.expense($0.type), $0.type, -$0.amount, share: $0.amount, tone: .caution, detail: .expenses)
        }
        let hundred = perHundred(leaves).map { $0 < 0 ? "De cada $100 que vende, pierde $\(-$0)." : "De cada $100 que vende, le quedan $\($0)." }
        lines.append(line(.leaves, isGoodsOnly ? "Queda de la mercancía" : "Lo que deja la sucursal", leaves, share: leaves,
                          tone: Self.leavesTone(leaves), note: isGoodsOnly ? "Antes de renta, nómina y demás gastos." : hundred))
        return lines
    }

    private static func mermaTone(_ merma: Decimal) -> Tone { merma > 0 ? .critical : merma < 0 ? .positive : .neutral }
    private static func leavesTone(_ leaves: Decimal) -> Tone { leaves > 0 ? .positive : leaves < 0 ? .critical : .neutral }

    // MARK: Comparar

    public static func compare(_ stores: [StoreResult?], seesMermaDetail: Bool) -> [ComparisonRow] {
        func row(_ kind: Kind, _ label: String, _ hint: String, detail: Detail? = nil, _ cell: (StoreResult) -> Cell) -> ComparisonRow {
            ComparisonRow(kind: kind, label: label, hint: hint, cells: stores.map { $0.map(cell) }, detail: detail)
        }
        func cell(_ store: StoreResult, _ signed: Decimal, share: Decimal? = nil, plus: Bool = false, tone: Tone = .neutral) -> Cell {
            Cell(amount: StoreMonthResult.money(signed, plus: plus), percent: share.flatMap(store.percent), tone: tone)
        }

        var rows = [
            row(.sales, "Ventas", "menos devoluciones", detail: .salesAndCost) { cell($0, $0.sales) },
            row(.cost, "Costo de lo vendido", "lo que costó la mercancía", detail: .salesAndCost) { cell($0, -$0.cost, share: $0.cost) },
            row(.gross, "Ganancia en mercancía", "margen", detail: .gross) { cell($0, $0.gross, share: $0.gross) },
        ]
        if stores.contains(where: { ($0?.yastas ?? 0) != 0 }) {
            rows.append(row(.yastas, "Comisiones Yastás", "servicios cobrados") { cell($0, $0.yastas, plus: true) })
        }
        rows += [
            row(.merma, "Merma", seesMermaDetail ? "vencido, dañado, faltantes" : "detalle: dueño y encargado",
                detail: seesMermaDetail ? .merma : nil) { cell($0, -$0.merma, share: $0.merma, plus: true, tone: mermaTone($0.merma)) },
            row(.expenses, "Gastos de la sucursal", "renta, nómina, servicios…", detail: .expenses) {
                cell($0, -$0.expensesTotal, share: $0.expensesTotal)
            },
            row(.leaves, "Lo que deja la sucursal", "antes de gastos generales") {
                cell($0, $0.leaves, share: $0.leaves, tone: leavesTone($0.leaves))
            },
        ]
        return rows
    }
}
