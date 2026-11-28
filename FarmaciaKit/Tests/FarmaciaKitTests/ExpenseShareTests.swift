import Foundation
import Testing
@testable import FarmaciaKit

// Cases copied from ops apps/api/src/inventory/expense-period.spec.ts (main 4f67b12),
// plus the epic's $4,088.49 payroll example.

private func day(_ s: String) -> StoreDay { StoreDay(s)! }
private func span(_ a: String, _ b: String) -> ClosedRange<StoreDay> { day(a)...day(b) }
private func money(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }
private let nov = MonthYear(year: 2026, month: 11)
private let dec = MonthYear(year: 2026, month: 12)
private let oct = MonthYear(year: 2026, month: 10)

struct ExpenseShareTests {
    @Test("given no period, paid late at night on 30 Nov store time, should count whole in November, not December")
    func noPeriod() throws {
        let json = """
        {"id":"e","type":"UTILITIES","amount":"100","date":"2026-12-01T04:00:00.000Z","isPaid":true}
        """
        let e = try JSONDecoder().decode(ExpenseRecord.self, from: Data(json.utf8))
        #expect(e.coveredDays == span("2026-11-30", "2026-11-30"))
        #expect(ExpenseShare.share(e, in: nov) == 100)
        #expect(ExpenseShare.share(e, in: dec) == 0)
    }

    @Test("given rent paid in November for December, should count in December only")
    func rentPaidAhead() {
        let period = span("2026-12-01", "2026-12-31")
        #expect(ExpenseShare.share(type: .rent, amount: 8000, covering: period, in: nov) == 0)
        #expect(ExpenseShare.share(type: .rent, amount: 8000, covering: period, in: dec) == 8000)
    }

    @Test("given a bimonthly bill for Oct (31 days) and Nov (30 days), should give each half, not a share by days")
    func twoWholeMonths() {
        let period = span("2026-10-01", "2026-11-30")
        #expect(ExpenseShare.share(type: .utilities, amount: 1000, covering: period, in: oct) == 500)
        #expect(ExpenseShare.share(type: .utilities, amount: 1000, covering: period, in: nov) == 500)
    }

    @Test("given a payroll week 30 Nov to 6 Dec, should split by days: one in November, six in December")
    func payrollAcrossMonths() {
        let period = span("2026-11-30", "2026-12-06")
        #expect(ExpenseShare.share(type: .payroll, amount: 700, covering: period, in: nov) == 100)
        #expect(ExpenseShare.share(type: .payroll, amount: 700, covering: period, in: dec) == 600)
    }

    @Test("given $4,088.49 of payroll 26 Oct to 1 Nov, should give November $584.07 and the parts add up")
    func epicPayrollExample() {
        let period = span("2026-10-26", "2026-11-01")
        let november = ExpenseShare.share(type: .payroll, amount: money("4088.49"), covering: period, in: nov)
        let october = ExpenseShare.share(type: .payroll, amount: money("4088.49"), covering: period, in: oct)
        #expect(november == money("584.07"))
        #expect(october + november == money("4088.49"))
    }

    @Test("given a $100 bill over three months, should give $33.34 + $33.33 + $33.33 in whole cents")
    func cents() {
        let period = span("2026-10-01", "2026-12-31")
        let shares = [oct, nov, dec].map { ExpenseShare.share(type: .utilities, amount: 100, covering: period, in: $0) }
        #expect(shares == [money("33.34"), money("33.33"), money("33.33")])
        #expect(shares.reduce(0, +) == 100)
    }

    @Test("given a November bill and a range of the first ten days, should count ten of thirty days")
    func partialRange() {
        let period = span("2026-11-01", "2026-11-30")
        #expect(ExpenseShare.share(type: .utilities, amount: 3000, covering: period, within: span("2026-11-01", "2026-11-10")) == 1000)
    }

    @Test("given a bill from 17 Oct to 16 Dec, should weigh each month by the part covered and add up")
    func midMonthStart() {
        let period = span("2026-10-17", "2026-12-16")
        let parts = [oct, nov, dec].map { ExpenseShare.share(type: .utilities, amount: 1000, covering: period, in: $0) }
        #expect(parts[1] > parts[0] && parts[1] > parts[2])
        #expect(parts.reduce(0, +) == 1000)
    }

    @Test("given an open-ended range, should count every day on the open side")
    func openRange() {
        let period = span("2026-10-01", "2026-11-30")
        func share(_ r: PartialRangeThrough<StoreDay>) -> Decimal { ExpenseShare.share(type: .utilities, amount: 1000, covering: period, through: r.upperBound) }
        #expect(share(...day("2026-10-31")) == 500)
        #expect(ExpenseShare.share(type: .utilities, amount: 1000, covering: period, from: day("2026-11-01")) == 500)
        #expect(ExpenseShare.share(type: .utilities, amount: 1000, covering: period) == 1000)
    }

    @Test("given a payroll week across two months and a range ending 3 Dec, should list each month with its share inside it")
    func byMonth() {
        let period = span("2026-11-30", "2026-12-06")
        let months = ExpenseShare.byMonth(type: .payroll, amount: 700, covering: period, within: span("2026-11-01", "2026-12-03"))
        #expect(months.map(\.month) == [nov, dec])
        #expect(months.map(\.amount) == [100, 300])
    }

    @Test("given a month with no share, byMonth should leave it out")
    func byMonthSkipsEmpty() {
        let months = ExpenseShare.byMonth(type: .utilities, amount: 0.01, covering: span("2026-10-01", "2026-12-31"))
        #expect(months.map(\.amount) == [0.01])
        #expect(months.map(\.month) == [oct])
    }

    @Test("given a record with a period, should use it over the paid day")
    func recordWithPeriod() throws {
        let json = """
        {"id":"e","type":"RENT","amount":"8000","date":"2026-11-28T18:00:00.000Z",
         "periodStart":"2026-12-01T00:00:00.000Z","periodEnd":"2026-12-31T00:00:00.000Z","isPaid":true}
        """
        let e = try JSONDecoder().decode(ExpenseRecord.self, from: Data(json.utf8))
        #expect(ExpenseShare.share(e, in: nov) == 0)
        #expect(ExpenseShare.share(e, in: dec) == 8000)
    }
}
