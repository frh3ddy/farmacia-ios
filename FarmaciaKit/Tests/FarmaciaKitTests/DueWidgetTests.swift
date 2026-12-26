import Foundation
import Testing
@testable import FarmaciaKit

@Suite("DueWidget: what's due, on the home and lock screens")
struct DueWidgetTests {
    func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    /// lunes 23 nov, 9:02 a.m. in Mexico City: the board's day.
    var now: Date { at("2026-11-23T15:02:00Z") }
    let names = ["loc-oriente": "Oriente", "loc-lolita": "Farmacia Lolita"]

    var items: [UpcomingExpense] {
        [upcoming("Renta", due: "2026-12-01", amount: "8500", ruleId: "renta"),
         upcoming("Agua", due: "2026-11-20", amount: "320", ruleId: "agua"),
         upcoming("Luz (CFE)", kind: "VARIES", due: "2026-11-25", amount: "1450", estimate: true, ruleId: "luz"),
         upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                  amount: "4004.60", ruleId: "nom", people: [person("a", "Ana", amount: "4004.60")]),
         upcoming("Internet", due: "2026-11-27", amount: "399", location: "loc-lolita", ruleId: "net")]
    }

    func widget(_ items: [UpcomingExpense]? = nil, snoozes: Snoozes = Snoozes()) -> DueWidget {
        DueWidget(items ?? self.items, snoozes: snoozes, storeNames: names, now: now)
    }

    @Test("given a store, should count its bills of the next 7 days, overdue ones too, the soonest first")
    func store() {
        let r = widget().reading(storeId: "loc-oriente", showsLockAmounts: false, now: now)
        #expect(r.count == 3)
        #expect(r.store == "Oriente")
        #expect(r.first == "Agua venció hace 3 d")
        #expect(r.firstTone == .critical)
        #expect(r.rows.map(\.name) == ["Agua", "Nómina 16 – 22 nov", "Luz (CFE)"])
        #expect(r.rows.map(\.when) == ["venció", "hoy", "en 2 d"])
        #expect(r.rows.map(\.tone) == [.critical, .caution, .caution])
        #expect(r.rows.map(\.amount) == ["$320.00", "", "~$1,450.00"])
        #expect(r.total == "$1,770.00 + nómina · 7 días")
    }

    @Test("given both stores, should say which one each bill is of")
    func both() {
        let r = widget(items + [upcoming("Contador", due: "2026-11-24", amount: "900", location: nil, ruleId: "cont")])
            .reading(storeId: nil, showsLockAmounts: false, now: now)
        #expect(r.store == "Las dos")
        #expect(r.count == 5)
        #expect(r.rows.map(\.name) == ["Agua · Oriente", "Nómina 16 – 22 nov · Oriente", "Contador · Negocio"])
        #expect(r.rows[2].when == "mañana")
    }

    @Test("given a store, should bring the general bills too, as Gastos does")
    func general() {
        let r = widget([upcoming("Contador", due: "2026-11-24", amount: "900", location: nil)]).reading(storeId: "loc-lolita", showsLockAmounts: false, now: now)
        #expect(r.store == "Lolita")
        #expect(r.rows.map(\.name) == ["Contador"])
    }

    @Test("should never keep wages")
    func wages() throws {
        let saved = String(decoding: try JSONEncoder().encode(widget()), as: UTF8.self)
        #expect(!saved.contains("4004") && !saved.contains("Ana"))
        #expect(saved.contains("8500"))
    }

    @Test("should say when it was read, and ask to open the app from two days on")
    func age() {
        let w = widget()
        func r(_ date: String) -> DueWidget.Reading { w.reading(storeId: "loc-oriente", showsLockAmounts: false, now: at(date)) }
        #expect(r("2026-11-23T20:00:00Z").age == "act. 9:02 a.m.")
        #expect(r("2026-11-24T20:00:00Z").age == "act. ayer 9:02 a.m.")
        #expect(!r("2026-11-24T20:00:00Z").isStale)
        let old = r("2026-11-25T20:00:00Z")
        #expect(old.isStale)
        #expect(old.age == "Abre la app · datos del 23 nov")
        #expect(old.lockLines.last == "Abre la app")
        #expect(old.rows.map(\.when) == ["venció", "venció", "hoy"]) // the days go on without a new reading
    }

    @Test("given the lock screen, should show amounts only when turned on, and never payroll's")
    func lock() {
        let w = widget()
        #expect(w.reading(storeId: "loc-oriente", showsLockAmounts: false, now: now).lockLines == ["Agua venció", "Nómina hoy"])
        #expect(w.reading(storeId: "loc-oriente", showsLockAmounts: true, now: now).lockLines == ["Agua venció · $320.00", "Nómina hoy"])
    }

    @Test("given nothing due, should say so; a later bill is still announced")
    func empty() {
        let none = widget([]).reading(storeId: nil, showsLockAmounts: false, now: now)
        #expect(none.count == 0 && none.first == "Nada por pagar" && none.total == "" && none.lockLines == ["Nada por pagar"])
        let later = widget([items[0]]).reading(storeId: "loc-oriente", showsLockAmounts: false, now: now)
        #expect(later.count == 0 && later.first == "Renta en 8 d" && later.total == "")
    }

    @Test("given a snoozed bill, should hide it until 9:00; a paid one goes at once")
    func hidden() {
        var snoozes = Snoozes()
        snoozes.snooze("agua:2026-11-20", now: now)
        let w = widget(snoozes: snoozes)
        #expect(w.reading(storeId: "loc-oriente", showsLockAmounts: false, now: now).count == 2)
        #expect(w.reading(storeId: "loc-oriente", showsLockAmounts: false, now: at("2026-11-24T15:01:00Z")).rows.first?.name == "Agua")
        #expect(widget().hiding("agua:2026-11-20", until: at("2026-11-24T15:00:00Z")) == w) // without reading again
        #expect(w.without("luz:2026-11-25").reading(storeId: "loc-oriente", showsLockAmounts: false, now: now).rows.count == 2)
    }

    @Test("given a bill the server charges by itself, should never call it overdue on a later day, unless the server gave up on it")
    func charges() {
        let w = widget([upcoming("Internet", due: "2026-11-24", amount: "399", auto: true, ruleId: "net"),
                        upcoming("Seguro", due: "2026-11-20", amount: "700", auto: true, ruleId: "seg"),
                        upcoming("Alarma", due: "2026-11-10", amount: "250", auto: true, ruleId: "ala")])
        func rows(_ date: String) -> [String] { w.reading(storeId: "loc-oriente", showsLockAmounts: false, now: at(date)).rows.map { "\($0.name) \($0.when)" } }
        #expect(rows("2026-11-23T15:02:00Z") == ["Alarma venció", "Seguro venció", "Internet mañana"]) // as Gastos says
        #expect(rows("2026-11-24T15:00:00Z") == ["Alarma venció", "Internet se cobra hoy"])
        #expect(rows("2026-11-25T15:00:00Z") == ["Alarma venció"])
    }

    @Test("given a wage saved as a fixed bill, should not keep its amount either")
    func fixedWage() throws {
        let w = widget([upcoming("Sueldo", type: "PAYROLL", due: "2026-11-24", amount: "2500")])
        #expect(!String(decoding: try JSONEncoder().encode(w), as: UTF8.self).contains("2500"))
        #expect(w.reading(storeId: nil, showsLockAmounts: true, now: now).total == "nómina · 7 días")
    }

    @Test("given both stores, the lock screen should say which one")
    func lockBoth() {
        let w = widget([upcoming("Renta", due: "2026-11-23", amount: "10", ruleId: "a"),
                        upcoming("Renta", due: "2026-11-23", amount: "20", location: "loc-lolita", ruleId: "b")])
        #expect(Set(w.reading(storeId: nil, showsLockAmounts: false, now: now).lockLines) == ["Renta hoy · Oriente", "Renta hoy · Lolita"])
    }

    @Test("should change by itself at the store's midnights and at 9:00, when a snooze ends")
    func moments() {
        let all = DueWidget.moments(from: now)
        #expect(all.first == now)
        #expect(all.contains(at("2026-11-24T06:00:00Z")))
        #expect(all.contains(at("2026-11-24T15:00:00Z")))
        #expect(all == all.sorted() && all.count == 15)
    }

    @Test("the app and its widget should find the same shared storage", arguments: ["com.farmacia.ios.dev", "com.farmacia.ios.dev.widget"])
    func group(bundle: String) {
        #expect(DueWidget.group(bundleId: bundle) == "group.com.farmacia.ios.dev")
    }
}
