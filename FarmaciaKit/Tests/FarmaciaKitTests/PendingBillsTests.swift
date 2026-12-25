import Foundation
import Testing
@testable import FarmaciaKit

/// Board Resultados, "Falta pagar": the report's bills that aren't paid. Never subtracted from what a store leaves.
@Suite("Unpaid bills in the results")
struct PendingBillsTests {
    private func bills(_ items: String, squareDown: Bool = false) throws -> PendingBills {
        try JSONDecoder().decode(PendingBills.self, from: Data(#"{"total":"0","count":0,"items":[\#(items)],"payrollUnavailable":\#(squareDown)}"#.utf8))
    }

    private static let water = #"{"name":"Agua","type":"UTILITIES","dueDate":"2026-12-20","locationId":"o","amount":"320","amountIsEstimate":false}"#
    private static let power = #"{"name":"Luz","type":"UTILITIES","dueDate":"2026-12-28","locationId":"o","amount":"736.89","amountIsEstimate":true}"#
    private static let trash = #"{"name":"Basura","type":"UTILITIES","dueDate":"2026-12-28","locationId":"o","amount":null,"amountIsEstimate":false}"#
    private static let payroll = #"{"name":"Nómina","type":"PAYROLL","dueDate":"2026-12-24","locationId":"o","amount":null,"amountIsEstimate":true}"#
    private static let software = #"{"name":"Software","type":"SOFTWARE","dueDate":"2026-12-28","locationId":null,"amount":"1299","amountIsEstimate":false}"#

    @Test("each bill: when it's due, and ~ on an estimate")
    func rows() throws {
        let rows = try bills([Self.water, Self.power, Self.trash].joined(separator: ",")).rows(today: "2026-12-24")
        #expect(rows.map(\.name) == ["Agua", "Luz", "Basura"])
        #expect(rows.map(\.amount) == ["$320.00", "~$736.89", "sin monto"])
        #expect(rows.map(\.detail) == ["Venció el 20 dic", "Vence el 28 dic", "Vence el 28 dic"])
    }

    @Test("a bill due today")
    func dueToday() throws {
        #expect(try bills(Self.water).rows(today: "2026-12-20").first?.detail == "Vence hoy")
    }

    @Test("given Square down, payroll isn't a bill without an amount: it's not available")
    func squareDown() throws {
        let pending = try bills([Self.water, Self.payroll].joined(separator: ","), squareDown: true)
        #expect(pending.rows(today: "2026-12-24").last?.amount == "No disponible")
        #expect(pending.rows(today: "2026-12-24").last?.detail == "Square no respondió: sin monto por ahora")
        #expect(pending.unpaid == .init(total: 320, unknown: 0, isPayrollMissing: true))
        // Square's flag without a payroll week to pay: nothing is missing.
        #expect(try bills(Self.water, squareDown: true).unpaid == .init(total: 320, unknown: 0))
    }

    @Test("the heading adds up every group on screen")
    func heading() throws {
        let all = [try bills([Self.water, Self.trash].joined(separator: ",")), try bills(Self.power), try bills(Self.payroll, squareDown: true)]
        #expect(PendingBills.heading(all, month: .init(name: "diciembre", isOver: false))
            == "El mes no ha terminado: falta pagar $1,056.89, 1 gasto sin monto y la nómina.")
        #expect(PendingBills.heading([all[1]], month: .init(name: "noviembre", isOver: true)) == "Noviembre ya cerró, pero falta pagar $736.89.")
        #expect(PendingBills.heading([try bills("")], month: .init(name: "diciembre", isOver: false)) == nil)
    }

    @Test("from the whole business, only the general ones")
    func general() throws {
        #expect(try bills([Self.water, Self.software].joined(separator: ",")).general.rows(today: "2026-12-24").map(\.name) == ["Software"])
    }
}

/// What Resultados covers: Inicio's periods, or any dates.
@Suite("The dates of the results")
struct ResultsRangeTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        calendar.firstWeekday = 2
        return calendar
    }()
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
    private let now = day(2026, 12, 24)

    @Test("only a month has unpaid bills, and last month is over")
    func month() {
        func month(_ range: ResultsRange) -> ResultsReading.Month? { range.month(now: now, calendar: Self.calendar) }
        #expect(month(.period(.thisMonth)) == .init(name: "diciembre", isOver: false))
        #expect(month(.period(.lastMonth)) == .init(name: "noviembre", isOver: true))
        for period in [DashboardPeriod.today, .yesterday, .thisWeek, .lastWeek, .thisYear] { #expect(month(.period(period)) == nil) }
        #expect(month(.dates(Self.day(2026, 11, 1), Self.day(2026, 11, 30))) == nil)
    }

    @Test("other dates: what's asked for, and put in order")
    func dates() {
        let range = ResultsRange.dates(Self.day(2026, 11, 20), Self.day(2026, 11, 3))
        let days = range.days(now: now, calendar: Self.calendar)
        #expect(days.start == "2026-11-03" && days.end == "2026-11-20")
    }

    @Test("two ranges with the same days have the same figures: on a Monday, today and this week")
    func sameDays() {
        let monday = Self.day(2026, 12, 21)
        func same(_ a: ResultsRange, _ b: ResultsRange, now: Date) -> Bool { a.hasSameDays(as: b, now: now, calendar: Self.calendar) }
        #expect(same(.period(.today), .period(.thisWeek), now: monday))
        #expect(!same(.period(.today), .period(.thisWeek), now: now))
        #expect(same(.period(.thisMonth), .dates(Self.day(2026, 12, 1), Self.day(2026, 12, 24)), now: now))
    }
}
