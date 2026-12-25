import Foundation

// MARK: - Results Reading
//
// Board Resultados, "En pocas palabras": what the numbers on screen say, in sentences. A sentence
// that needs a figure we don't have (no sales, a store that didn't load) isn't there.

public enum ResultsReading {
    /// A store's bills of the month that aren't paid.
    public struct Unpaid: Equatable, Sendable {
        public let total: Decimal
        /// Bills without an amount.
        public let unknown: Int
        /// Square didn't answer: payroll has no amounts.
        public let isPayrollMissing: Bool

        public init(total: Decimal, unknown: Int, isPayrollMissing: Bool = false) {
            self.total = total
            self.unknown = unknown
            self.isPayrollMissing = isPayrollMissing
        }
    }

    public struct Store: Sendable {
        /// Short: "Oriente".
        public let name: String
        /// Nil: it didn't load.
        public let result: StoreResult?
        public let unpaid: Unpaid?

        public init(name: String, result: StoreResult?, unpaid: Unpaid? = nil) {
            self.name = name
            self.result = result
            self.unpaid = unpaid
        }
    }

    /// Unpaid bills are only counted by month; nil for any other period.
    public struct Month: Equatable, Sendable {
        public let name: String
        public let isOver: Bool

        public init(name: String, isOver: Bool) {
            self.name = name
            self.isOver = isOver
        }
    }

    // MARK: Comparar

    /// `netProfit`: the whole business's, which can have a store that isn't in the list (closed, or not the reader's).
    public static func compare(_ stores: [Store], general: Decimal, netProfit: Decimal, month: Month?) -> [String] {
        let loaded = stores.compactMap { store in store.result.map { (name: store.name, result: $0) } }
        guard loaded.count == stores.count, !stores.isEmpty else { return [] }
        guard loaded.contains(where: { $0.result.sales > 0 }) else { return ["No hubo ventas en este periodo."] }

        var reads: [String] = []
        // ponytail: with three or more stores only the total is read; a pairwise sentence needs its own wording.
        if loaded.count == 2 {
            reads += pair(loaded[0], loaded[1])
        }
        if let ojo = unpaidRead(stores, month: month, isCompare: true) {
            reads.insert(ojo, at: min(1, reads.count))
        }
        reads.append(together(loaded, general: general, netProfit: netProfit))
        return reads
    }

    private typealias Loaded = (name: String, result: StoreResult)

    private static func pair(_ a: Loaded, _ b: Loaded) -> [String] {
        let silent = [a, b].filter { $0.result.sales <= 0 }
        if let store = silent.first { return ["\(store.name) no tuvo ventas en este periodo."] }

        let (more, less) = a.result.sales >= b.result.sales ? (a, b) : (b, a)
        guard let keepsMore = more.result.perHundred(more.result.leaves), let keepsLess = less.result.perHundred(less.result.leaves) else { return [] }
        let drop = StoreMonthResult.whole((1 - less.result.sales / more.result.sales) * 100)

        var reads: [String] = []
        if drop == 0 {
            reads.append("\(a.name) y \(b.name) vendieron casi lo mismo. De cada $100 que venden, "
                + "\(keeps(more.name, keepsMore)) y \(keeps(less.name, keepsLess)).")
        } else {
            let own = keepsLess < 0 ? "pierde $\(-keepsLess)" : "le quedan $\(keepsLess)"
            let other = keepsLess >= 0 && keepsMore >= 0 ? "a \(more.name), $\(keepsMore)" : keeps(more.name, keepsMore)
            reads.append("\(less.name) vendió \(drop)% menos que \(more.name), \(keepsLess > keepsMore ? "pero" : "y") "
                + "de cada $100 que vende \(own) (\(other)).")
        }
        if keepsLess != keepsMore { reads.append(difference(a, b)) }
        return reads
    }

    private static func keeps(_ name: String, _ pesos: Int) -> String {
        pesos < 0 ? "\(name) pierde $\(-pesos)" : "a \(name) le quedan $\(pesos)"
    }

    /// The line that explains most of the gap in what each keeps, if one does (1.5 points or more).
    private static func difference(_ a: Loaded, _ b: Loaded) -> String {
        func share(_ store: Loaded, _ amount: Decimal) -> Decimal { amount / store.result.sales * 100 }
        func expense(_ store: Loaded, _ type: String) -> Decimal {
            (store.result.expenses ?? []).filter { $0.type == type }.reduce(0) { $0 + $1.amount }
        }
        var parts = [("el costo de la mercancía", a.result.cost, b.result.cost), ("la merma", a.result.merma, b.result.merma),
                     ("las comisiones Yastás", -a.result.yastas, -b.result.yastas)]
        var types: [String] = []
        for item in (a.result.expenses ?? []) + (b.result.expenses ?? []) where !types.contains(item.type) { types.append(item.type) }
        parts += types.map { (expenseName($0), expense(a, $0), expense(b, $0)) }

        let gaps = parts.map { (name: $0.0, a: share(a, $0.1), b: share(b, $0.2)) }
        let aKeepsLess = share(a, a.result.leaves) < share(b, b.result.leaves)
        // Only a line that goes the same way as the gap can explain it.
        guard let biggest = gaps.filter({ ($0.a > $0.b) == aKeepsLess }).max(by: { abs($0.a - $0.b) < abs($1.a - $1.b) }),
              abs(biggest.a - biggest.b) >= 1.5
        else { return "Ningún gasto explica solo la diferencia: son varios pequeños." }
        if biggest.name == "la merma", biggest.a < 0 || biggest.b < 0 {
            func merma(_ store: Loaded, _ share: Decimal) -> String {
                "\(store.name) \(share < 0 ? "recuperó" : "perdió") \(abs(StoreMonthResult.whole(share)))%"
            }
            return "La mayor diferencia está en la merma: \(merma(a, biggest.a)) de lo que vende y \(merma(b, biggest.b))."
        }
        // Yastás comes in negative, as it adds; its share reads the same.
        return "La mayor diferencia está en \(biggest.name): \(abs(StoreMonthResult.whole(biggest.a)))% de lo que vende \(a.name) "
            + "y \(abs(StoreMonthResult.whole(biggest.b)))% en \(b.name)."
    }

    private static func expenseName(_ type: String) -> String {
        switch type {
        case "RENT": "la renta"
        case "UTILITIES": "los servicios"
        case "PAYROLL": "la nómina"
        case "INSURANCE": "el seguro"
        case "SUPPLIES": "los insumos"
        case "MARKETING": "la publicidad"
        case "MAINTENANCE": "el mantenimiento"
        case "TAXES": "los impuestos"
        case "BANK_FEES": "las comisiones bancarias"
        case "SOFTWARE": "el software"
        case "PROFESSIONAL": "los servicios profesionales"
        default: "otros gastos"
        }
    }

    private static func together(_ stores: [Loaded], general: Decimal, netProfit: Decimal) -> String {
        let winners = stores.filter { $0.result.leaves > 0 }.map(\.name)
        let sum = stores.reduce(Decimal(0)) { $0 + $1.result.leaves }
        let isWholeBusiness = StoreMonthResult.money(sum - general) == StoreMonthResult.money(netProfit)
        let after = general == 0 || !isWholeBusiness ? "." : ", y \(StoreMonthResult.money(sum - general)) después de gastos generales."
        if stores.count == 1 { return "\(stores[0].name) deja \(StoreMonthResult.money(sum))\(after)" }
        let start = winners.count == stores.count ? "Las \(count(stores.count)) dejan dinero: juntas "
            : winners.isEmpty ? "Ninguna deja dinero. Juntas: "
            : "Solo \(list(winners)) \(winners.count == 1 ? "deja" : "dejan") dinero. Juntas: "
        return start + StoreMonthResult.money(sum) + after
    }

    private static func count(_ stores: Int) -> String {
        stores == 2 ? "dos" : stores == 3 ? "tres" : "\(stores)"
    }

    // MARK: One store

    public static func store(_ store: Store, month: Month?) -> [String] {
        guard let result = store.result else { return [] }
        guard let gross = result.perHundred(result.gross) else { return ["\(store.name) no tuvo ventas en este periodo."] }

        let isGoodsOnly = result.expenses == nil
        let expenses = result.perHundred(result.expensesTotal) ?? 0
        let merma = result.merma > 0 ? tenths(result.merma / result.sales * 100) : nil
        var takes: [String] = []
        if expenses > 0 { takes.append("los gastos se llevan $\(expenses)") }
        if let merma { takes.append(takes.isEmpty ? "la merma se lleva $\(merma)" : "la merma $\(merma)") }
        let tail = takes.isEmpty ? "" : (expenses > 0 ? "; " : " y ") + takes.joined(separator: " y ")
        let goods = gross < 0 ? "se pierden $\(-gross) en mercancía" : "$\(gross) son ganancia en mercancía"

        let first = "De cada $100 que vende \(store.name)\(isGoodsOnly ? " en productos" : ""), \(goods)\(tail)."
        return [first, unpaidRead([store], month: month, isCompare: false)].compactMap { $0 }
    }

    /// "0.7"; nil when it rounds to nothing.
    private static func tenths(_ value: Decimal) -> String? {
        let tenths = StoreMonthResult.whole(value * 10)
        guard tenths > 0 else { return nil }
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
    }

    // MARK: Unpaid bills

    private static func unpaidRead(_ stores: [Store], month: Month?, isCompare: Bool) -> String? {
        guard let month else { return nil }
        let owing = stores.compactMap { store in
            store.unpaid.flatMap { $0.total > 0 || $0.unknown > 0 || $0.isPayrollMissing ? (store: store, unpaid: $0) : nil }
        }
        guard !owing.isEmpty else { return nil }

        let known = owing.contains { $0.unpaid.total > 0 }
        let owed = owing.map { store, unpaid in
            let name = isCompare ? "\(store.name) " : ""
            guard unpaid.total > 0 else {
                return unpaid.isPayrollMissing ? (isCompare ? "la nómina de \(store.name)" : "la nómina") : name + withoutAmount(unpaid.unknown)
            }
            return name + StoreMonthResult.money(unpaid.total) + (unpaid.isPayrollMissing ? " más \(isCompare ? "su" : "la") nómina" : "")
        }
        // Bills without an amount already named on their own don't go in the parenthesis again.
        let unknown = owing.filter { $0.unpaid.total > 0 || $0.unpaid.isPayrollMissing }.reduce(0) { $0 + $1.unpaid.unknown }

        let start = month.isOver ? "Ojo: \(month.name) ya cerró, pero faltan gastos sin pagar: " : "Ojo: faltan gastos de \(month.name) sin pagar: "
        return start + list(owed) + (unknown > 0 ? " (y \(withoutAmount(unknown)))" : "") + "."
            + (known ? afterPaying(owing.filter { $0.unpaid.total > 0 }, isCompare: isCompare,
                                   isPayrollMissing: owing.contains { $0.unpaid.isPayrollMissing }) : "")
    }

    private static func afterPaying(_ owing: [(store: Store, unpaid: Unpaid)], isCompare: Bool, isPayrollMissing: Bool) -> String {
        let after = owing.compactMap { store, unpaid in
            store.result.flatMap { result in result.perHundred(result.leaves - unpaid.total).map { (name: store.name, pesos: $0) } }
        }
        guard !after.isEmpty else { return "" }
        let caveat = isPayrollMissing ? ", sin contar la nómina" : ""
        let losing = after.filter { $0.pesos < 0 }.map(\.name)
        guard losing.isEmpty else { return " Con eso, \(list(losing)) \(losing.count == 1 ? "perdería" : "perderían") dinero\(caveat)." }
        return " Con eso, de cada $100 le quedarían "
            + (isCompare ? list(after.map { "$\($0.pesos) a \($0.name)" }) : "$\(after[0].pesos)") + caveat + "."
    }

    static func withoutAmount(_ count: Int) -> String {
        count == 1 ? "1 gasto sin monto" : "\(count) gastos sin monto"
    }

    static func list(_ parts: [String]) -> String {
        parts.count < 2 ? parts.joined() : parts.dropLast().joined(separator: ", ") + " y " + parts[parts.count - 1]
    }
}
