import Foundation
import Testing
@testable import FarmaciaKit

/// What Inicio says about the period its figures cover.
@Suite("Naming Inicio's period")
struct PeriodLabelTests {
    private func label(_ period: DashboardPeriod, _ year: Int, _ month: Int, _ day: Int) throws -> PeriodLabel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Mexico_City"))
        calendar.firstWeekday = 2
        let date = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 21)))
        return PeriodLabel(period, now: date, calendar: calendar)
    }

    @Test("given a period still running, should say the figures change with each sale", arguments: [
        (DashboardPeriod.today, "Jueves 24 de diciembre"),
        (.thisWeek, "Del lunes 21 al jueves 24 de diciembre"),
        (.thisMonth, "Diciembre va al jueves 24"),
        (.thisYear, "2026 va al jueves 24 de diciembre"),
    ])
    func running(period: DashboardPeriod, text: String) throws {
        let label = try label(period, 2026, 12, 24)
        #expect(label.text == text)
        #expect(label.intro == "Los números cambian con cada venta.")
    }

    @Test("given a period that's over, should only name it", arguments: [
        (DashboardPeriod.yesterday, "Miércoles 23 de diciembre"),
        (.lastWeek, "Del lunes 14 al domingo 20 de diciembre"),
        (.lastMonth, "Noviembre completo"),
    ])
    func over(period: DashboardPeriod, text: String) throws {
        let label = try label(period, 2026, 12, 24)
        #expect(label.text == text && label.intro == "Este periodo ya terminó.")
    }

    @Test("given a week across two months or two years, should name both months")
    func acrossMonths() throws {
        #expect(try label(.lastWeek, 2027, 1, 5).text == "Del lunes 28 de diciembre al domingo 3 de enero")
    }

    @Test("given January, last month is the year before's December")
    func lastMonthInJanuary() throws {
        #expect(try label(.lastMonth, 2027, 1, 5).text == "Diciembre de 2026 completo")
    }

    @Test("given Monday, this week is only today")
    func monday() throws {
        #expect(try label(.thisWeek, 2026, 12, 21).text == "Lunes 21 de diciembre")
    }

    @Test("only this month says what's still unpaid, and names the month")
    func unpaid() throws {
        #expect(try label(.thisMonth, 2026, 12, 24).unpaidMonth == "diciembre")
        #expect(try label(.today, 2026, 12, 24).unpaidMonth == nil)
        #expect(try label(.lastMonth, 2026, 12, 24).unpaidMonth == nil)
    }

    @Test("day, week, month or year opens on the current one; the arrows step back and forward")
    func steps() {
        #expect(DashboardPeriod.Grain.allCases.map(\.current) == [.today, .thisWeek, .thisMonth, .thisYear])
        #expect(DashboardPeriod.Grain.allCases.map(\.name) == ["Día", "Semana", "Mes", "Año"])
        #expect([DashboardPeriod.today, .thisWeek, .thisMonth].map(\.previous) == [.yesterday, .lastWeek, .lastMonth])
        #expect([DashboardPeriod.yesterday, .lastWeek, .lastMonth].map(\.next) == [.today, .thisWeek, .thisMonth])
        #expect(DashboardPeriod.thisYear.previous == nil && DashboardPeriod.yesterday.previous == nil)
        #expect(DashboardPeriod.today.next == nil && DashboardPeriod.thisYear.next == nil)
        #expect(DashboardPeriod.allCases.allSatisfy { $0.grain.current == $0 || $0.next == $0.grain.current })
    }
}
