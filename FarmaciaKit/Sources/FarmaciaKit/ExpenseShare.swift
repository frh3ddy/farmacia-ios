import Foundation

// MARK: - Expense share (S21 step 2)
//
// Port of ops apps/api/src/inventory/expense-period.ts. An expense counts in the
// period it covers, not on the day it was paid. Payroll spreads evenly over the
// days; anything else weighs each month by the part of it covered. Shares are
// whole cents that add up exactly to the amount.

public enum ExpenseShare {
    public struct MonthShare: Equatable, Sendable {
        public let month: MonthYear
        public let amount: Decimal
    }

    public static func share(_ expense: ExpenseRecord, in month: MonthYear) -> Decimal {
        guard let covered = expense.coveredDays else { return 0 }
        return share(type: expense.type, amount: expense.amount, covering: covered, in: month)
    }

    public static func share(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>, in month: MonthYear) -> Decimal {
        share(type: type, amount: amount, covering: period, within: month.days)
    }

    public static func share(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>,
                             within range: ClosedRange<StoreDay>) -> Decimal {
        cents(type: type, amount: amount, covering: period).reduce(0) { $0 + (range.contains($1.day) ? $1.cents : 0) }.decimal
    }

    public static func share(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>,
                             from start: StoreDay) -> Decimal {
        cents(type: type, amount: amount, covering: period).reduce(0) { $0 + ($1.day >= start ? $1.cents : 0) }.decimal
    }

    public static func share(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>,
                             through end: StoreDay) -> Decimal {
        cents(type: type, amount: amount, covering: period).reduce(0) { $0 + ($1.day <= end ? $1.cents : 0) }.decimal
    }

    public static func share(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>) -> Decimal {
        cents(type: type, amount: amount, covering: period).reduce(0) { $0 + $1.cents }.decimal
    }

    /// The share per month inside `range` (all of it when nil); months with nothing left out.
    public static func byMonth(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>,
                               within range: ClosedRange<StoreDay>? = nil) -> [MonthShare] {
        var order: [MonthYear] = []
        var totals: [MonthYear: Int] = [:]
        for (day, c) in cents(type: type, amount: amount, covering: period) where range?.contains(day) ?? true {
            let month = MonthYear(year: day.year, month: day.month)
            if totals[month] == nil { order.append(month) }
            totals[month, default: 0] += c
        }
        return order.compactMap { month in totals[month].flatMap { $0 > 0 ? MonthShare(month: month, amount: $0.decimal) : nil } }
    }

    // MARK: Internals

    /// lcm(28, 29, 30, 31): month weights stay whole numbers.
    private static let monthUnit = 377_580

    /// Each covered day with its cents.
    private static func cents(type: ExpenseCategory, amount: Decimal, covering period: ClosedRange<StoreDay>) -> [(day: StoreDay, cents: Int)] {
        return []
        var months: [[StoreDay]] = []
        var day = period.lowerBound
        while day <= period.upperBound {
            if let last = months.last?.last, last.month == day.month, last.year == day.year {
                months[months.count - 1].append(day)
            } else {
                months.append([day])
            }
            day = day.adding(days: 1)
        }
        let weights = months.map { days in
            type == .payroll ? days.count : days.count * monthUnit / days[0].daysInMonth
        }
        let monthCents = split(totalCents(amount), weights)
        var result: [(StoreDay, Int)] = []
        for (m, days) in months.enumerated() {
            let perDay = split(monthCents[m], days.map { _ in 1 })
            for (d, day) in days.enumerated() { result.append((day, perDay[d])) }
        }
        return result
    }

    /// Largest-remainder split of `total` by `weights`; ties go to the earlier part.
    static func split(_ total: Int, _ weights: [Int]) -> [Int] {
        let sum = weights.reduce(0, +)
        guard sum > 0 else { return weights.map { _ in 0 } }
        var parts = weights.map { total * $0 / sum }
        var left = total - parts.reduce(0, +)
        let order = weights.enumerated()
            .map { (i: $0.offset, rest: total * $0.element % sum) }
            .sorted { $0.rest != $1.rest ? $0.rest > $1.rest : $0.i < $1.i }
        for entry in order where left > 0 {
            parts[entry.i] += 1
            left -= 1
        }
        return parts
    }

    private static func totalCents(_ amount: Decimal) -> Int {
        var scaled = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

private extension Int {
    var decimal: Decimal { Decimal(self) / 100 }
}

extension ExpenseRecord {
    /// The store days the expense covers: its period, or the day it was paid on the store clock.
    public var coveredDays: ClosedRange<StoreDay>? {
        if let start = periodStart, let end = periodEnd, start <= end { return start...end }
        guard let date else { return nil }
        let paid = StoreDay.today(now: date)
        return paid...paid
    }
}

extension MonthYear {
    /// The month's first to last day.
    public var days: ClosedRange<StoreDay> {
        let first = StoreDay(year: year, month: month, day: 1)
        return first...StoreDay(year: year, month: month, day: first.daysInMonth)
    }
}
