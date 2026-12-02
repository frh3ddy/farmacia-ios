import Foundation
import Testing
@testable import FarmaciaKit

// S24 step 2 (D3): Semana / Mes / Rango, what is sent and what the bar says.
struct NominaPeriodTests {
    let today = StoreDay(year: 2026, month: 11, day: 23) // lunes

    @Test("given Semana offset 0 on lunes 23 nov, should send 23–29 nov and not go forward")
    func thisWeek() {
        let p = NominaPeriod.week(offset: 0)
        #expect(p.params(today: today) == ["startDate": "2026-11-23", "endDate": "2026-11-29"])
        #expect(p.label(today: today) == "23 – 29 nov 2026")
        #expect(p.sub(today: today) == "Esta semana · lunes a domingo")
        #expect(p.canGoNext == false)
    }

    @Test("given Semana offset 1 and 3, should read Semana pasada and Hace 3 semanas")
    func pastWeeks() {
        #expect(NominaPeriod.week(offset: 1).label(today: today) == "16 – 22 nov 2026")
        #expect(NominaPeriod.week(offset: 1).sub(today: today) == "Semana pasada")
        #expect(NominaPeriod.week(offset: 3).sub(today: today) == "Hace 3 semanas")
        #expect(NominaPeriod.week(offset: 1).canGoNext)
    }

    @Test("given Mes on 23 nov, should send the whole month and read Este mes · al lunes 23")
    func month() {
        let p = NominaPeriod.month(offset: 0)
        #expect(p.params(today: today) == ["startDate": "2026-11-01", "endDate": "2026-11-30"])
        #expect(p.label(today: today) == "Noviembre 2026")
        #expect(p.sub(today: today) == "Este mes · al lunes 23")
        #expect(NominaPeriod.month(offset: 11).label(today: today) == "Diciembre 2025")
        #expect(NominaPeriod.month(offset: 1).sub(today: today) == "Mes completo")
    }

    @Test("given Rango 1 – 15 nov, should read 1 – 15 nov 2026; given an end after today, should be refused")
    func range() throws {
        let p = try #require(NominaPeriod.range(StoreDay(year: 2026, month: 11, day: 1),
                                                StoreDay(year: 2026, month: 11, day: 15), today: today))
        #expect(p.label(today: today) == "1 – 15 nov 2026")
        #expect(p.sub(today: today) == "Rango · toca para cambiar fechas")
        #expect(p.canGoNext == false)
        #expect(NominaPeriod.range(today, today.adding(days: 1), today: today) == nil)
        #expect(NominaPeriod.range(today, today.adding(days: -1), today: today) == nil)
    }

    @Test("given a week across years (28 dic – 3 ene), should name both years")
    func acrossYears() {
        let jan = StoreDay(year: 2027, month: 1, day: 6)
        #expect(NominaPeriod.week(offset: 1).label(today: jan) == "28 dic 2026 – 3 ene 2027")
    }

    @Test("given prev and next, should move by one period and stop at the current one")
    func stepping() {
        #expect(NominaPeriod.week(offset: 0).previous == .week(offset: 1))
        #expect(NominaPeriod.week(offset: 1).next == .week(offset: 0))
        #expect(NominaPeriod.week(offset: 0).next == .week(offset: 0))
        #expect(NominaPeriod.month(offset: 0).previous == .month(offset: 1))
    }

    @Test("given a past week, isBeforeThisWeek should be true for its days; this week's, false")
    func pastDay() {
        #expect(NominaPeriod.isBeforeThisWeek(StoreDay(year: 2026, month: 11, day: 22), today: today))
        #expect(!NominaPeriod.isBeforeThisWeek(today, today: today))
    }
}
