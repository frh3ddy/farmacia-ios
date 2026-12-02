import Foundation
import Testing
@testable import FarmaciaKit

// Fixtures: Jaquelín, $25.00/h, 16–21 nov 2026 (Saturday at Farmacia Lolita); now = lunes 23 nov 3:42 p.m.
enum NominaFixtures {
    static let names = ["ori": "Oriente", "lol": "Farmacia Lolita"]
    static let today = StoreDay(year: 2026, month: 11, day: 23)
    static let now = StoreClock.date("2026-11-23T15:42:00-06:00")!

    static func at(_ day: Int, _ hm: String, month: Int = 11) -> Date {
        StoreClock.date(String(format: "2026-%02d-%02dT%@:00-06:00", month, day, hm))!
    }

    static func shift(_ id: String, day: Int, _ start: String, _ end: String?, at loc: String? = "ori",
                      cost: String, rate: Decimal = 25) -> PayrollSummaryRecord.Shift {
        let s = at(day, start), e = end.map { at(day, $0) }
        let minutes = Int(((e ?? now).timeIntervalSince(s)) / 60)
        return .init(id: id, day: StoreDay(year: 2026, month: 11, day: day), startAt: s, endAt: e, workedMinutes: minutes,
                     hourlyRate: rate, cost: Decimal(string: cost)!, locationId: loc, locationName: loc.flatMap { names[$0] })
    }

    static let week: [PayrollSummaryRecord.Shift] = [
        shift("mon", day: 16, "08:00", "14:48", cost: "170.00"),
        shift("tue", day: 17, "07:58", "15:02", cost: "176.67"),
        shift("wed", day: 18, "08:05", "15:06", cost: "175.42"),
        shift("thu", day: 19, "07:56", "15:03", cost: "177.92"),
        shift("fri", day: 20, "08:02", "15:03", cost: "175.42"),
        shift("sat", day: 21, "08:00", "14:58", at: "lol", cost: "174.17"),
    ]

    static func config(_ json: String) -> PayrollConfigRow {
        try! JSONDecoder().decode(PayrollConfigRow.self, from: Data(json.utf8))
    }
    static let doloresFixed = config(#"{"teamMemberId":"dol","included":true,"mode":"FIXED","fixedAmount":"1000.00","homeLocationId":"ori"}"#)

    static func summary(_ shifts: [PayrollSummaryRecord.Shift] = week, name: String = "Jaquelín", rate: Decimal = 25,
                        config: PayrollConfigRow? = nil, role: StaffRole = .owner, scope: NominaScope = .store("ori"),
                        period: NominaPeriod = .week(offset: 1), offline: Bool = false) -> NominaSummary {
        NominaSummary.make(.init(shifts: shifts, hourlyRate: rate, name: name, config: config, role: role, scope: scope,
                                 sessionStoreId: "ori", storeNames: names, period: period, today: today, offline: offline))
    }
}

// S24 step 4 (D2, D4, D5, D6): rows, totals, notes and who can edit.
struct NominaSummaryTests {
    typealias F = NominaFixtures

    @Test("given Jaquelín's week in Oriente (owner), 5 rows, total $875.43, facts and the Lolita note")
    func ownerStore() {
        let s = F.summary()
        #expect(s.rows.map(\.cost) == ["$170.00", "$176.67", "$175.42", "$177.92", "$175.42"])
        #expect(s.total == Decimal(string: "875.43"))
        #expect(s.totalText == "$875.43")
        #expect(s.caption == "Se carga a Oriente")
        #expect(s.facts == "5 días · 35:01 h · $25.00 por hora · solo en Oriente")
        #expect(s.elsewhere == "Jaquelín también trabajó en Farmacia Lolita: 1 turno, 6:58 h ($174.17). Eso se carga a Farmacia Lolita; velo en «Todas».")
        #expect(s.countText == "5")
    }

    @Test("given the same as manager, no también trabajó note")
    func managerNoNote() {
        #expect(F.summary(role: .manager).elsewhere == nil)
        #expect(F.summary(role: .accountant).elsewhere == nil)
    }

    @Test("given Todas, the split per store and the total = their sum")
    func split() {
        let s = F.summary(scope: .all)
        #expect(s.split == [.init(name: "Oriente · 35:01 h", amount: "$875.43"),
                            .init(name: "Farmacia Lolita · 6:58 h", amount: "$174.17")])
        #expect(s.total == Decimal(string: "1049.60"))
        #expect(s.caption == "Total a pagar · las dos sucursales")
        #expect(s.facts == "6 días · 41:59 h · $25.00 por hora · las dos sucursales")
        #expect(s.elsewhere == nil)
    }

    @Test("given 3 shifts of 20 min at $25.00 ($8.33 each), the total should be $24.99, the rows, not 1 h × rate")
    func sumOfRows() {
        let shifts = [F.shift("a", day: 16, "08:00", "08:20", cost: "8.33"),
                      F.shift("b", day: 17, "08:00", "08:20", cost: "8.33"),
                      F.shift("c", day: 18, "08:00", "08:20", cost: "8.33")]
        #expect(F.summary(shifts).total == Decimal(string: "24.99"))
    }

    @Test("given Dolores FIXED $1,000 in Semana, Sueldo de la semana $1,000.00 and rows —; in Mes, total — and the note")
    func fixed() {
        let week = F.summary(Array(F.week.prefix(5)), name: "Dolores", config: F.doloresFixed)
        #expect(week.caption == "Sueldo de la semana")
        #expect(week.totalText == "$1,000.00")
        #expect(week.rows.allSatisfy { $0.cost == "—" })
        #expect(week.facts == "5 días · 35:01 h · sueldo fijo · solo en Oriente")
        #expect(week.fixedNote == "Dolores tiene sueldo fijo de $1,000.00 por semana (Recurrentes › Nómina). Sus turnos se ven aquí, pero no cambian el pago. Se carga a Oriente, su sucursal.")
        #expect(week.paysByHour == false)
        let month = F.summary(Array(F.week.prefix(5)), name: "Dolores", config: F.doloresFixed, period: .month(offset: 0))
        #expect(month.total == nil)
        #expect(month.totalText == "—")
        #expect(month.fixedNote != nil)
    }

    @Test("given Dolores fixed with a Lolita shift (owner, Oriente), the note says nothing changes")
    func fixedElsewhere() {
        let s = F.summary(name: "Dolores", config: F.doloresFixed)
        #expect(s.elsewhere == "Dolores también marcó 1 turno en Farmacia Lolita (6:58 h). Con sueldo fijo no cambia nada: todo se carga a Oriente.")
    }

    @Test("given Dolores as manager (no config), hours × rate and no note")
    func fixedManager() {
        let s = F.summary(Array(F.week.prefix(5)), name: "Dolores", config: nil, role: .manager)
        #expect(s.fixedNote == nil)
        #expect(s.total == Decimal(string: "875.43"))
    }

    @Test("given a person switched off in Recurrentes, the note and hours × rate")
    func excluded() {
        let off = F.config(#"{"teamMemberId":"noh","included":false,"mode":"HOURS"}"#)
        let s = F.summary(Array(F.week.prefix(1)), name: "Nohemi", config: off)
        #expect(s.excludedNote == "Nohemi no entra en la nómina (Recurrentes › Nómina). Sus turnos se ven aquí, pero no se pagan por nómina.")
        #expect(s.total == Decimal(string: "170.00"))
    }

    @Test("given hourlyRate 0 with shifts, the sin tarifa note")
    func noRate() {
        let s = F.summary([F.shift("a", day: 16, "08:00", "14:48", cost: "0", rate: 0)], rate: 0)
        #expect(s.noRateNote == "Jaquelín no tiene tarifa por hora en Square, así que todo sale en $0. Ponla en Square › Personal › Jaquelín › Pago.")
        #expect(s.paysByHour == false)
        #expect(F.summary().noRateNote == nil)
    }

    @Test("given an open shift, y sigue sumando, its row and the open-shift footer")
    func open() throws {
        let s = F.summary([F.shift("now", day: 23, "08:00", nil, cost: "192.50")], period: .week(offset: 0))
        #expect(s.growing)
        let row = try #require(s.rows.first)
        #expect(row.range == "8:00 a.m. – en turno")
        #expect(row.sub == "Oriente · En turno ahora · cuenta hasta que marque salida")
        #expect(row.isOpen)
        #expect(s.footer == "El turno abierto cuenta hasta ahora; el total cambia hasta que marque salida. Toca un turno para corregir la entrada o la salida.")
    }

    @Test("given a closed row, day, range, sub and duration as drawn")
    func row() throws {
        let row = try #require(F.summary().rows.first)
        #expect(row.weekday == "LUN")
        #expect(row.day == "16")
        #expect(row.range == "8:00 a.m. – 2:48 p.m.")
        #expect(row.sub == "Oriente · Marcado en Square")
        #expect(row.duration == "6:48")
        #expect(row.accessibilityLabel == "lunes 16 de noviembre, 6:48 horas, ajustar")
    }

    @Test("given a manager and a Lolita shift, canEdit false; Oriente, true")
    func managerEdit() {
        let s = F.summary(role: .manager, scope: .store("ori"))
        #expect(s.rows.allSatisfy { $0.canEdit })
        let all = NominaSummary.make(.init(shifts: F.week, hourlyRate: 25, name: "Jaquelín", config: nil, role: .manager,
                                           scope: .all, sessionStoreId: "ori", storeNames: F.names,
                                           period: .week(offset: 1), today: F.today, offline: false))
        #expect(all.rows.last?.canEdit == false)
    }

    @Test("given the accountant, no row editable and the read-only footer")
    func accountant() {
        let s = F.summary(role: .accountant)
        #expect(s.rows.allSatisfy { !$0.canEdit })
        #expect(s.footer == "Solo el dueño o el encargado ajustan turnos.")
    }

    @Test("given offline, no row editable and the offline footer")
    func offline() {
        let s = F.summary(offline: true)
        #expect(s.rows.allSatisfy { !$0.canEdit })
        #expect(s.footer == "Sin conexión: los turnos no se pueden ajustar.")
    }

    @Test("given a shift at a Square location that isn't ours (owner, Todas), otra ubicación de Square, not editable")
    func notOurs() throws {
        let s = F.summary([F.shift("x", day: 16, "08:00", "09:00", at: nil, cost: "25.00")], scope: .all)
        let row = try #require(s.rows.first)
        #expect(row.sub == "otra ubicación de Square · Marcado en Square")
        #expect(row.canEdit == false)
    }

    @Test("given no shifts, the empty text names the period")
    func empty() {
        let s = F.summary([], name: "Karla", period: .week(offset: 2))
        #expect(s.rows.isEmpty)
        #expect(s.emptyText == "Karla no marcó entrada en Square entre el 9 y el 15 nov. Si trabajó, que marque en Square: desde aquí solo se ajustan turnos que ya existen.")
        #expect(s.countText == "")
    }

    @Test("given a shift that ends the next day, the row says +1 día")
    func overnight() {
        let s = NominaFixtures.shift("n", day: 16, "22:00", nil, cost: "200.00")
        let closed = PayrollSummaryRecord.Shift(id: "n", day: s.day, startAt: s.startAt,
                                                endAt: F.at(17, "06:00"), workedMinutes: 480, hourlyRate: 25,
                                                cost: 200, locationId: "ori", locationName: "Oriente")
        #expect(F.summary([closed]).rows.first?.range == "10:00 p.m. – 6:00 a.m. +1 día")
    }

    @Test("given a shift that ends two days later, the row says +2 días")
    func twoDays() {
        let s = PayrollSummaryRecord.Shift(id: "n", day: StoreDay(year: 2026, month: 11, day: 16), startAt: F.at(16, "22:00"),
                                           endAt: F.at(18, "06:00"), workedMinutes: 1920, hourlyRate: 25, cost: 800,
                                           locationId: "ori", locationName: "Oriente")
        #expect(F.summary([s]).rows.first?.range == "10:00 p.m. – 6:00 a.m. +2 días")
    }

    // Board sync (canvas 59de776) and Fredy 2026-12-01.
    static let nohemiOff = F.config(#"{"teamMemberId":"noh","included":false,"mode":"HOURS"}"#)

    @Test("given Nohemi out of payroll, caption Horas × tarifa and the Lolita note without Eso se carga")
    func nohemi() {
        let s = F.summary(name: "Nohemi", config: Self.nohemiOff)
        #expect(s.caption == "Horas × tarifa")
        #expect(s.elsewhere == "Nohemi también trabajó en Farmacia Lolita: 1 turno, 6:58 h ($174.17).")
    }

    @Test("given Dolores fixed in Mes, facts without · sueldo fijo; in Semana, with it")
    func fixedFacts() {
        let five = Array(F.week.prefix(5))
        #expect(F.summary(five, name: "Dolores", config: F.doloresFixed, period: .month(offset: 0)).facts
                == "5 días · 35:01 h · solo en Oriente")
        #expect(F.summary(five, name: "Dolores", config: F.doloresFixed).facts == "5 días · 35:01 h · sueldo fijo · solo en Oriente")
    }

    @Test("given no shifts, the totals card hides; given only other-store shifts (owner, Oriente), it shows for the note")
    func showsTotals() {
        #expect(!F.summary([]).showsTotals)
        #expect(F.summary().showsTotals)
        #expect(F.summary([F.week[5]]).showsTotals)
        #expect(!F.summary([F.week[5]], role: .manager).showsTotals)
    }

    @Test("given a fixed salary with an open shift, no open-shift footer sentence")
    func fixedOpenFooter() {
        let s = F.summary([F.shift("now", day: 23, "08:00", nil, cost: "192.50")], name: "Dolores", config: F.doloresFixed,
                          period: .week(offset: 0))
        #expect(s.footer == "Toca un turno para corregir la entrada o la salida.")
    }

    @Test("given Todas and shifts at one store only, facts say solo en that store")
    func allOneStore() {
        let s = F.summary(Array(F.week.prefix(5)), scope: .all)
        #expect(s.facts == "5 días · 35:01 h · $25.00 por hora · solo en Oriente")
        #expect(s.caption == "Total a pagar · las dos sucursales")
    }
}
