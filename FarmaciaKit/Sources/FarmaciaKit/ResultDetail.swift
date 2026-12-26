import Foundation

// MARK: - Result Detail
//
// Board ResultadosDetalle: the products, types, days or months behind a line of Resultados. The
// list always adds up to the line, and `sum` says so only when it does.

/// GET /inventory/reports/cogs?groupByCategory=true, net of returns.
public struct SoldGoods: Decodable, Sendable {
    public struct Product: Decodable, Sendable {
        let productId: String
        let productName: String
        let unitsSold: Int
        let totalRevenue: String
        let totalCost: String
    }

    public struct Category: Decodable, Sendable {
        let categoryName: String
        let totalRevenue: String
        let totalCost: String
    }

    let byProduct: [Product]
    let byCategory: [Category]?
}

/// GET /inventory/reports/profit-margin.
public struct MarginDays: Decodable, Sendable {
    struct Day: Decodable, Sendable {
        /// yyyy-MM-dd
        let date: String
        let revenue: String
        let cost: String
    }

    let trends: [Day]?
}

/// GET /inventory/reports/adjustment-impact.
public struct MermaImpact: Decodable, Sendable {
    struct Summary: Decodable, Sendable {
        let totalLoss: String
        let recovered: String
        let shrinkage: String
    }

    struct Kind: Decodable, Sendable {
        let type: String
        let count: Int
        let lossCost: String
        let gainCost: String
    }

    struct Product: Decodable, Sendable {
        let productId: String
        let productName: String
        let adjustmentCount: Int
        let totalLoss: String
    }

    let summary: Summary
    let byType: [Kind]
    let byProduct: [Product]?
}

/// GET /expenses/summary, each expense by the part that falls in the range.
public struct ExpenseShares: Decodable, Sendable {
    struct Kind: Decodable, Sendable {
        let type: String
        let total: String
        let count: Int
    }

    struct Month: Decodable, Sendable {
        /// yyyy-MM
        let month: String
        let total: String
        let count: Int
    }

    let byType: [Kind]
    let byMonth: [Month]?
}

public struct ResultDetail: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        /// For an expense, its server type: the app names it.
        public let name: String
        public let amount: String
        public var detail: String?
        public var tag: String?
        /// A margin under the limit.
        public var isLow = false
        /// 0…1 of the largest.
        public var bar: Double?
        public var productId: String?
        /// For merma, where Movimientos lists it.
        public var movements: StoreMovements.Kind?
    }

    public struct More: Equatable, Sendable {
        public let name: String
        public let amount: String
    }

    public struct Day: Equatable, Sendable {
        public let date: String
        public let margin: Double
    }

    public struct Tab: Equatable, Sendable {
        public let name: String
        public let caption: String
        public var rows: [Row]
        /// The rest, so the list adds up.
        public var more: More?
        /// Merma that turned up again.
        public var recovered: [Row] = []
        /// The margin of each day with sales.
        public var days: [Day] = []
        /// The detail's `sum` is about this list; not about days or other months.
        public var showsSum = true
    }

    public let total: String
    public let totalNote: String
    public let tabs: [Tab]
    /// How the list adds up to the line; nil when it doesn't.
    public let sum: String?

    // ponytail: the server's default limit; use the store's own when Ajustes loads it here.
    static let lowMargin = Decimal(CostRiseWarning.defaultLowMarginPct)
    private static let shown = 8

    // MARK: Ventas y costo

    public static func salesAndCost(_ goods: SoldGoods, result: StoreResult) -> ResultDetail {
        func row(_ name: String, _ revenue: Decimal, _ cost: Decimal, units: Int?, max: Decimal, productId: String? = nil) -> Row {
            let margin = margin(revenue, cost)
            return Row(name: name, amount: money(revenue), detail: (units.map { "\(plural($0, "ud", "uds")) · costo " } ?? "Costo ") + money(cost),
                       tag: margin.map { "margen \(percent($0))" }, isLow: margin.map { $0 < lowMargin } ?? false,
                       bar: share(revenue, of: max), productId: productId)
        }
        let categories = (goods.byCategory ?? []).map { (name: $0.categoryName, revenue: value($0.totalRevenue), cost: value($0.totalCost)) }
            .sorted { $0.revenue > $1.revenue }
        let products = goods.byProduct.map { (item: $0, revenue: value($0.totalRevenue), cost: value($0.totalCost)) }
            .sorted { $0.revenue > $1.revenue }
        let sold = products.reduce(Decimal(0)) { $0 + $1.revenue }, cost = products.reduce(Decimal(0)) { $0 + $1.cost }

        let byCategory = Tab(name: "Por categoría", caption: "De más a menos venta", rows: categories.map {
            row($0.name, $0.revenue, $0.cost, units: nil, max: categories[0].revenue)
        })
        let byProduct = Tab(name: "Por producto", caption: "Los que más vendieron", rows: products.prefix(shown).map {
            row($0.item.productName, $0.revenue, $0.cost, units: $0.item.unitsSold, max: products[0].revenue, productId: $0.item.productId)
        }, more: more(products.dropFirst(shown).map(\.revenue)))

        return ResultDetail(total: "\(money(result.sales)) · \(money(-result.cost))",
                            totalNote: "Ventas menos devoluciones. El costo es el de los lotes que salieron en cada venta.",
                            tabs: [byCategory, byProduct], sum: salesSum(sold: sold, cost: cost, result: result))
    }

    private static func salesSum(sold: Decimal, cost: Decimal, result: StoreResult) -> String? {
        guard sold != 0 || cost != 0, money(cost) == money(result.cost) else { return nil }
        // Charges in Square without a product, or a discount on a whole sale: in the sales, in no product.
        let apart = result.sales - sold
        if money(sold) == money(result.sales) { return "Suman \(money(sold)) de ventas y \(money(cost)) de costo, igual que en Resultados." }
        let step = apart > 0 ? "+ montos sin producto \(money(apart))" : "− descuentos a toda la venta \(money(-apart))"
        return "Productos \(money(sold)) \(step) = \(money(result.sales)), las Ventas de Resultados."
    }

    // MARK: Ganancia en mercancía

    public static func gross(_ goods: SoldGoods, days: MarginDays?, result: StoreResult, lowestFirst: Bool) -> ResultDetail {
        let products = goods.byProduct.map { item -> (item: SoldGoods.Product, revenue: Decimal, profit: Decimal, margin: Decimal?) in
            let revenue = value(item.totalRevenue), cost = value(item.totalCost)
            return (item, revenue, revenue - cost, margin(revenue, cost))
        }
        // Without sales (only returns) there's no margin to rank.
        let sorted = lowestFirst ? products.sorted { ($0.margin ?? 1_000) < ($1.margin ?? 1_000) } : products.sorted { $0.profit > $1.profit }
        let largest = sorted.prefix(shown).map(\.profit).max() ?? 0
        let earned = products.reduce(Decimal(0)) { $0 + $1.profit }, sold = products.reduce(Decimal(0)) { $0 + $1.revenue }

        var tabs = [Tab(name: "Por producto",
                        caption: lowestFirst ? "Menor margen primero · en rojo, debajo de \(percent(lowMargin))" : "Los que más ganancia dejan",
                        rows: sorted.prefix(shown).map { product in
                            Row(name: product.item.productName, amount: money(product.profit),
                                detail: "\(plural(product.item.unitsSold, "ud", "uds")) · vendido \(money(product.revenue))",
                                tag: product.margin.map { "margen \(percent($0))" }, isLow: product.margin.map { $0 < lowMargin } ?? false,
                                bar: share(product.profit, of: largest), productId: product.item.productId)
                        }, more: more(sorted.dropFirst(shown).map(\.profit)))]
        let margins = (days?.trends ?? []).compactMap { day in
            margin(value(day.revenue), value(day.cost)).map { Day(date: day.date, margin: NSDecimalNumber(decimal: $0).doubleValue) }
        }
        if margins.count > 1 {
            let lowest = margins.sorted { $0.margin < $1.margin }.prefix(3)
            tabs.append(Tab(name: "Por día", caption: "Días con menor margen", rows: lowest.map {
                Row(name: dayName($0.date), amount: oneDecimal(Decimal($0.margin)) + "%")
            }, days: margins, showsSum: false))
        }

        let apart = result.gross - earned
        // Another cost: something was sold after Resultados loaded, so the gap has no cause to name.
        let note = money(sold - earned) != money(result.cost) ? "Lo que se vendió menos lo que costó."
            : money(result.gross) == money(earned) ? "Ventas de productos \(money(sold)) − costo \(money(sold - earned))."
            : "\(money(abs(apart))) \(apart > 0 ? "más" : "menos") que la suma de los productos, por \(apart > 0 ? "cobros sin producto" : "descuentos a toda la venta")."
        return ResultDetail(total: [money(result.gross), result.perHundred(result.gross).map { "\($0)%" }].compactMap { $0 }.joined(separator: " · "),
                            totalNote: note, tabs: tabs,
                            sum: products.isEmpty ? nil : "Los productos suman \(money(earned)) = ventas \(money(sold)) − costo \(money(sold - earned)).")
    }

    // MARK: Merma

    public static func merma(_ impact: MermaImpact, result: StoreResult) -> ResultDetail {
        let lost = value(impact.summary.totalLoss), recovered = value(impact.summary.recovered)
        // A count finds less and more, and the server counts both together: then no number of movements.
        func movements(_ kind: MermaImpact.Kind) -> String? {
            value(kind.lossCost) > 0 && value(kind.gainCost) > 0 ? nil : plural(kind.count, "movimiento", "movimientos")
        }
        func name(_ type: String, isLoss: Bool) -> String {
            guard type != "COUNT_CORRECTION" else { return isLoss ? "Conteo: había menos" : "Conteo: había más" }
            return (AdjustmentType(rawValue: type) ?? .unknown).displayName
        }
        func movementKind(_ type: String) -> StoreMovements.Kind { .init(.adjustment(AdjustmentType(rawValue: type) ?? .unknown)) }
        let losses = impact.byType.filter { value($0.lossCost) > 0 }.sorted { value($0.lossCost) > value($1.lossCost) }
        // The server's own rule: a customer's return or a covered sale isn't merma that turned up again.
        let found = impact.byType.filter { ["FOUND", "COUNT_CORRECTION"].contains($0.type) && value($0.gainCost) > 0 }
            .sorted { value($0.gainCost) > value($1.gainCost) }
        let products = (impact.byProduct ?? []).filter { value($0.totalLoss) > 0 }.sorted { value($0.totalLoss) > value($1.totalLoss) }

        let byType = Tab(name: "Por tipo", caption: "Pérdidas por tipo", rows: losses.map {
            Row(name: name($0.type, isLoss: true), amount: money(-value($0.lossCost)), detail: movements($0),
                tag: lost > 0 ? percent(value($0.lossCost) / lost * 100) : nil, bar: share(value($0.lossCost), of: value(losses[0].lossCost)),
                movements: movementKind($0.type))
        }, recovered: found.map {
            Row(name: name($0.type, isLoss: false), amount: StoreMonthResult.money(value($0.gainCost), plus: true), detail: movements($0),
                movements: movementKind($0.type))
        })
        let byProduct = Tab(name: "Por producto", caption: "Productos con más pérdida", rows: products.prefix(shown).map {
            Row(name: $0.productName, amount: money(-value($0.totalLoss)), detail: plural($0.adjustmentCount, "movimiento", "movimientos"),
                bar: share(value($0.totalLoss), of: value(products[0].totalLoss)), productId: $0.productId)
        }, more: more(products.dropFirst(shown).map { -value($0.totalLoss) }))

        let ofSales = result.sales > 0 && result.merma > 0 ? " Es \(oneDecimal(result.merma / result.sales * 100))% de lo que vendió." : ""
        let split = "Pérdidas \(money(lost)) − recuperado \(money(recovered))"
        let isEmpty = lost == 0 && recovered == 0
        return ResultDetail(total: StoreMonthResult.money(-result.merma, plus: true),
                            totalNote: isEmpty ? "No se perdió nada en este periodo." : split + "." + ofSales, tabs: [byType, byProduct],
                            sum: !isEmpty && money(lost - recovered) == money(result.merma) ? "\(split) = \(money(result.merma)), la Merma de Resultados." : nil)
    }

    // MARK: Gastos

    /// `months`: the last four, a request of its own; nil if it didn't load.
    public static func expenses(_ shares: ExpenseShares, months: ExpenseShares?, result: StoreResult) -> ResultDetail {
        let kinds = shares.byType.filter { value($0.total) != 0 }.sorted { value($0.total) > value($1.total) }
        let total = kinds.reduce(Decimal(0)) { $0 + value($1.total) }
        var tabs = [Tab(name: "Por tipo", caption: "De mayor a menor", rows: kinds.map { kind in
            Row(name: kind.type, amount: money(-value(kind.total)), detail: plural(kind.count, "gasto", "gastos"),
                tag: result.sales > 0 ? "\(oneDecimal(value(kind.total) / result.sales * 100))% de ventas" : nil,
                bar: share(value(kind.total), of: value(kinds[0].total)))
        })]
        if let byMonth = months?.byMonth, !byMonth.isEmpty {
            let largest = byMonth.map { value($0.total) }.max() ?? 0
            tabs.append(Tab(name: "Por mes", caption: "Últimos meses", rows: byMonth.sorted { $0.month > $1.month }.map {
                Row(name: monthName($0.month), amount: money(-value($0.total)), detail: plural($0.count, "gasto", "gastos"),
                    bar: share(value($0.total), of: largest))
            }, showsSum: false))
        }
        return ResultDetail(total: money(-result.expensesTotal),
                            totalNote: "Por el periodo que cubre cada uno. Los generales no están aquí: restan al total del negocio.",
                            tabs: tabs,
                            sum: !kinds.isEmpty && money(total) == money(result.expensesTotal) ? "Suman \(money(total)), los gastos de la sucursal en Resultados." : nil)
    }

    /// The first day of the four months that end with `end`, yyyy-MM-dd.
    public static func monthsStart(end: String) -> String {
        let parts = end.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return end }
        let months = parts[0] * 12 + parts[1] - 1 - 3
        return String(format: "%04d-%02d-01", months / 12, months % 12 + 1)
    }

    // MARK: Text

    private static func value(_ text: String) -> Decimal { StoreMonthResult.decimal(text) ?? 0 }
    private static func money(_ amount: Decimal) -> String { StoreMonthResult.money(amount) }
    private static func percent(_ value: Decimal) -> String {
        let whole = StoreMonthResult.whole(value)
        return "\(whole < 0 ? "−" : "")\(abs(whole))%"
    }

    private static func margin(_ revenue: Decimal, _ cost: Decimal) -> Decimal? { revenue > 0 ? (revenue - cost) / revenue * 100 : nil }

    private static func share(_ amount: Decimal, of largest: Decimal) -> Double? {
        largest > 0 ? min(1, max(0, NSDecimalNumber(decimal: amount / largest).doubleValue)) : nil
    }

    private static func oneDecimal(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "es_MX")))
    }

    private static func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }

    private static func more(_ rest: [Decimal]) -> More? {
        rest.isEmpty ? nil : More(name: "y \(plural(rest.count, "producto", "productos")) más", amount: money(rest.reduce(0, +)))
    }

    private static func dayName(_ day: String) -> String {
        guard let date = LocalDay.date(from: String(day.prefix(10))) else { return day }
        let name = date.formatted(Date.FormatStyle(locale: Locale(identifier: "es_MX")).weekday(.wide))
        return name.prefix(1).uppercased() + name.dropFirst() + " "
            + date.formatted(Date.FormatStyle(locale: Locale(identifier: "es_MX")).day().month(.wide))
    }

    private static func monthName(_ month: String) -> String {
        guard let date = LocalDay.date(from: month + "-01") else { return month }
        let style = Date.FormatStyle(locale: Locale(identifier: "es_MX"))
        let name = date.formatted(style.month(.wide))
        return "\(name.prefix(1).uppercased())\(name.dropFirst()) \(month.prefix(4))"
    }
}
