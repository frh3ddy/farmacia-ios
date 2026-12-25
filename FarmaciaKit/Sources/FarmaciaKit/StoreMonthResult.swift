import Foundation

// MARK: - Store Month Result
//
// Inicio's "Lo que deja {sucursal}" (board Inicio): the month's result and the lines behind it,
// in whole pesos, with each line's share of net sales. The server decides who gets what: only
// owner and accountant get expenses and net profit, and the cashier's report has no costs. A
// line whose figure didn't come isn't there.

public struct StoreMonthResult: Equatable, Sendable {
    public struct Figure: Equatable, Sendable {
        public let text: String
        public let tone: Tone
    }

    public struct Row: Equatable, Sendable {
        public let label: String
        public let amount: String
        public let percent: String?
        public let tone: Tone
        /// Below the label: "342 ventas".
        public let detail: String?

        public init(label: String, amount: String, percent: String? = nil, tone: Tone = .neutral, detail: String? = nil) {
            self.label = label
            self.amount = amount
            self.percent = percent
            self.tone = tone
            self.detail = detail
        }
    }

    /// Nil for the roles that don't see the result.
    public let leaves: Figure?
    /// "$25 de cada $100 vendidos"; nil without sales or without a gain.
    public let perHundred: String?
    public let rows: [Row]
    /// For "Este mes": "$0" when nothing was lost, nil when the server didn't send it.
    public let merma: String?

    public init(_ report: DashboardReport) {
        let profit = report.netProfit
        // The profit's own sales and cost when they come: `sales` adds up sale items, which differ with
        // a discount on the whole sale, and the lines have to add up to the result.
        let sales = Self.decimal(profit?.salesRevenue) ?? Self.decimal(report.sales.totalRevenue) ?? 0
        let gross = Self.decimal(profit?.costOfSales).map { sales - $0 } ?? Self.decimal(report.sales.grossProfit)
        func percent(_ amount: Decimal) -> String? {
            sales > 0 && amount > 0 ? "\(Self.whole(amount / sales * 100))%" : nil
        }

        let count = report.sales.totalSales
        var rows = [Row(label: "Ventas", amount: Self.money(sales), detail: count == 1 ? "1 venta" : "\(count.formatted(.number.locale(Locale(identifier: "es_MX")))) ventas")]
        if let gross {
            rows.append(Row(label: "Ganancia en mercancía", amount: Self.money(gross), percent: percent(gross)))
        }
        if let yastas = Self.decimal(profit?.yastasServiceRevenue), yastas != 0 {
            rows.append(Row(label: "Comisiones Yastás", amount: Self.money(yastas, plus: true)))
        }
        let sentMerma = Self.decimal(report.operatingExpenses?.shrinkage ?? report.shrinkage)
        self.merma = sentMerma.map { Self.money(-$0, plus: true) }
        let merma = sentMerma ?? 0
        if merma != 0 {
            rows.append(Row(label: "Merma", amount: Self.money(-merma, plus: true), percent: percent(merma),
                            tone: merma > 0 ? .critical : .neutral))
        }
        if let total = Self.decimal(report.operatingExpenses?.total) {
            rows.append(Row(label: "Gastos de la sucursal", amount: Self.money(merma - total), percent: percent(total - merma)))
        }
        self.rows = rows

        let leaves = Self.decimal(profit?.amount)
        self.leaves = leaves.map { Figure(text: Self.money($0), tone: $0 > 0 ? .positive : $0 < 0 ? .critical : .neutral) }
        perHundred = leaves.flatMap { amount in
            sales > 0 && amount > 0 ? "$\(Self.whole(amount / sales * 100)) de cada $100 vendidos" : nil
        }
    }

    /// A server amount in whole pesos: "$74,266".
    public static func pesos(_ text: String) -> String {
        decimal(text).map { money($0) } ?? "—"
    }

    public static func pesos(_ amount: Decimal) -> String { money(amount) }

    /// A server amount; 0 when it didn't come.
    public static func amount(_ text: String?) -> Decimal { decimal(text) ?? 0 }

    static func decimal(_ text: String?) -> Decimal? {
        text.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }
    }

    static func whole(_ value: Decimal) -> Int {
        var value = value, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    /// "$46,625", "−$1,320", and "+$1,850" with `plus`.
    static func money(_ value: Decimal, plus: Bool = false) -> String {
        let pesos = whole(value)
        let sign = pesos < 0 ? "−" : plus && pesos > 0 ? "+" : ""
        return "\(sign)$\(abs(pesos).formatted(.number.locale(Locale(identifier: "es_MX"))))"
    }
}
