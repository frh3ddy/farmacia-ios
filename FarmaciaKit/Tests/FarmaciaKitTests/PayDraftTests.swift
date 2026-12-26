import Foundation
import Testing
@testable import FarmaciaKit

// The pay sheet (docs/design/boards/Gastos.dc.html, sheet states), today = Monday 23 Nov 2026.

private let today = StoreDay(year: 2026, month: 11, day: 23)
private func money(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }
private func day(_ s: String) -> StoreDay { StoreDay(s)! }

private func draft(_ u: UpcomingExpense, rule r: RecurringRule? = nil, canJoin: Bool = true, id: String = "req-1") -> PayDraft {
    PayDraft(u, rule: r, storeName: "Oriente", today: today, canJoinOtherStores: canJoin, clientRequestId: id)
}

private func json(_ r: PayRequest) -> [String: Any] {
    let data = try! JSONEncoder().encode(r)
    return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
}

private let renta = upcoming("Renta", type: "RENT", due: "2026-12-01", periodStart: "2026-12-01", periodEnd: "2026-12-31", amount: "8500", vendor: "Sr. Jiménez", ruleId: "r-renta")
private let luz = upcoming("Luz (CFE)", kind: "VARIES", due: "2026-11-25", periodStart: "2026-09-01", periodEnd: "2026-10-31", amount: "1450", estimate: true, ruleId: "r-luz")
private let luzRule = rule("r-luz", freq: "BIMONTHLY", day: 25, kind: "VARIES", periodRule: "BILL_MONTHS")

private func crew(others: Bool = true) -> UpcomingExpense {
    let lolita = #"[{"locationId":"loc-lolita","locationName":"Farmacia Lolita","minutes":418,"amount":"174.17"}]"#
    return upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: "4004.60", ruleId: "r-nom", people: [
        person("t1", "Jaquelín Perez", minutes: 2101, amount: "875.43", rate: "25", others: others ? lolita : "[]"),
        person("t2", "Maribel Santamaria", minutes: 2530, amount: "1054.17", rate: "25"),
        person("t3", "Maria Dolores Santamaria", mode: "FIXED", amount: "1000.00"),
        person("t4", "Nohemi Chico", minutes: 2580, amount: "1075.00", rate: "25"),
    ])
}

struct PayDraftHeaderTests {
    @Test("should settle a bill always, and payroll only with everyone in")
    func settles() {
        #expect(draft(renta).settlesOccurrence)
        var d = draft(crew())
        #expect(d.settlesOccurrence)
        d.togglePerson("t1")
        #expect(!d.settlesOccurrence)
    }

    @Test("should title the sheet 'Pagar renta' with the store, and add when it fell due if overdue")
    func titles() {
        let d = draft(renta)
        #expect(d.title == "Pagar renta")
        #expect(d.subtitle == "Renta · gasto de Oriente")
        let late = draft(upcoming("Agua", due: "2026-11-20", amount: "320"))
        #expect(late.subtitle == "Agua · gasto de Oriente · venció el 20 nov")
        #expect(draft(luz, rule: luzRule).title == "Pagar luz")
        #expect(draft(crew()).title == "Pagar nómina")
        #expect(draft(crew()).subtitle == "Nómina de Oriente · 16 – 22 nov · gasto de Oriente")
    }

    @Test("given a general bill, should say it is the business's expense")
    func general() {
        let d = draft(upcoming("Contador", type: "PROFESSIONAL", due: "2026-12-10", amount: "2500", location: nil))
        #expect(d.subtitle == "Contador · gasto general del negocio")
    }
}

struct PayDraftAmountTests {
    @Test("given FIXED, should read the amount, label 'Marcar pagado · $8,500.00', enabled, and send no amount")
    func fixed() {
        let d = draft(renta)
        #expect(d.editsAmount == false)
        #expect(d.amountText == "$8,500.00")
        #expect(d.payLabel == "Marcar pagado · $8,500.00")
        #expect(d.canPay)
        #expect(json(d.requests[0])["amount"] == nil)
    }

    @Test("given VARIES with no amount typed, should say 'Escribe el monto del recibo' and be disabled")
    func variesEmpty() {
        let d = draft(luz, rule: luzRule)
        #expect(d.editsAmount)
        #expect(d.payLabel == "Escribe el monto del recibo")
        #expect(d.canPay == false)
        #expect(d.amountNote == "El monto cambia cada recibo. Escribe el del recibo: el estimado (~$1,450) sale de los últimos 3 pagos.")
    }

    @Test("given VARIES with an amount typed like '$1,450.50', should label it and send it exactly")
    func variesTyped() {
        var d = draft(luz, rule: luzRule)
        d.amountInput = "$1,450.50"
        #expect(d.payLabel == "Marcar pagado · $1,450.50")
        #expect(d.canPay)
        #expect(d.typedAmount == money("1450.50"))
        let body = try! String(decoding: JSONEncoder().encode(d.requests[0]), as: UTF8.self)
        #expect(body.contains("\"amount\":1450.5"))
    }

    @Test("given cents like 584.07, should not drift in the request")
    func exact() throws {
        var d = draft(luz, rule: luzRule)
        d.amountInput = "584.07"
        let body = String(decoding: try JSONEncoder().encode(d.requests[0]), as: UTF8.self)
        #expect(body.contains("\"amount\":584.07"))
    }

    @Test("given VARIES with no estimate, the note should skip the estimate")
    func noEstimate() {
        let d = draft(upcoming("Luz", kind: "VARIES", due: "2026-11-25", amount: nil, estimate: true), rule: luzRule)
        #expect(d.amountNote == "El monto cambia cada recibo. Escribe el del recibo.")
    }

    @Test("given text that isn't a positive amount in cents, should stay disabled")
    func invalidAmounts() {
        for text in ["", "abc", "0", "-5", "12.345", "1,2,3x"] {
            var d = draft(luz, rule: luzRule)
            d.amountInput = text
            #expect(d.canPay == false, "\(text)")
            #expect(d.payLabel == "Escribe el monto del recibo", "\(text)")
        }
    }
}

struct PayDraftDateTests {
    @Test("should default 'Pagado el' to today, never go after today, and send it")
    func payDate() {
        var d = draft(renta)
        #expect(d.payDate == today)
        d.setPayDate(day("2026-11-30"))
        #expect(d.payDate == today)
        d.setPayDate(day("2026-11-20"))
        #expect(d.payDate == day("2026-11-20"))
        #expect(json(d.requests[0])["date"] as? String == "2026-11-20")
    }

    @Test("should send the reference trimmed, and none when empty")
    func reference() {
        var d = draft(renta)
        #expect(json(d.requests[0])["reference"] == nil)
        d.reference = "  SPEI 4471 "
        #expect(json(d.requests[0])["reference"] as? String == "SPEI 4471")
        d.reference = "   "
        #expect(json(d.requests[0])["reference"] == nil)
    }
}

struct PayDraftPeriodTests {
    @Test("given rent due 1 dic paid today in November, 'Corresponde a' should be December and say it counts ahead")
    func ahead() {
        let d = draft(renta)
        #expect(d.isBill == false)
        #expect(d.periodText == "Diciembre 2026")
        #expect(d.periodHint == "Se paga por adelantado: cuenta en diciembre")
    }

    @Test("given a bill for this month, the hint should be 'El mes del servicio'")
    func sameMonth() {
        let d = draft(upcoming("Agua", due: "2026-11-20", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "320"))
        #expect(d.periodText == "Noviembre 2026")
        #expect(d.periodHint == "El mes del servicio")
    }

    @Test("given a BILL_MONTHS rule, should fill Del and Al from the occurrence and split the estimate by month")
    func bill() {
        let d = draft(luz, rule: luzRule)
        #expect(d.isBill)
        #expect(d.periodFrom == day("2026-09-01"))
        #expect(d.periodTo == day("2026-10-31"))
        #expect(d.periodToggleLabel == "Cambiar a las del recibo")
        #expect(d.periodHint == "Se reparte igual entre septiembre y octubre: $725.00 cada mes con el estimado. Pon las fechas que trae el recibo si no coinciden.")
    }

    @Test("given the amount typed, the split should use it and drop 'con el estimado'; uneven cents list each month")
    func splitTyped() {
        var d = draft(luz, rule: luzRule)
        d.amountInput = "100"
        d.setPeriod(from: day("2026-09-14"), to: day("2026-11-13"))
        #expect(d.periodHint.hasPrefix("Se reparte igual entre septiembre, octubre y noviembre: $"))
        #expect(!d.periodHint.contains("con el estimado"))
        var even = draft(luz, rule: luzRule)
        even.amountInput = "100"
        even.setPeriod(from: day("2026-10-01"), to: day("2026-12-31"))
        #expect(even.periodHint.contains("$33.34 + $33.33 + $33.33"))
    }

    @Test("given the period unchanged, the body should have no periodStart or periodEnd")
    func periodUnchanged() {
        let body = json(draft(luz, rule: luzRule).requests[0])
        #expect(body["periodStart"] == nil)
        #expect(body["periodEnd"] == nil)
    }

    @Test("given the receipt's dates, should send both; and 'Usar el de siempre' should go back and send neither")
    func periodChanged() {
        var d = draft(luz, rule: luzRule)
        d.setPeriod(from: day("2026-09-14"), to: day("2026-11-13"))
        #expect(d.periodToggleLabel == "Usar el de siempre")
        let body = json(d.requests[0])
        #expect(body["periodStart"] as? String == "2026-09-14")
        #expect(body["periodEnd"] as? String == "2026-11-13")
        d.useDefaultPeriod()
        #expect(d.periodToggleLabel == "Cambiar a las del recibo")
        #expect(d.periodFrom == day("2026-09-01"))
        #expect(json(d.requests[0])["periodStart"] == nil)
    }

    @Test("given an end before the start, should not allow paying")
    func badPeriod() {
        var d = draft(luz, rule: luzRule)
        d.amountInput = "1450"
        d.setPeriod(from: day("2026-10-31"), to: day("2026-09-01"))
        #expect(d.canPay == false)
    }

    @Test("given a payroll occurrence, should send no period (the API refuses one)")
    func payrollNoPeriod() {
        let body = json(draft(crew()).requests[0])
        #expect(body["periodStart"] == nil)
    }
}

struct PayDraftPayrollTests {
    @Test("given four people, should check all, label 'Pagar a 4 · $4,004.60' and send all four")
    func all() {
        let d = draft(crew(others: false))
        #expect(d.people.count == 4)
        #expect(d.people.allSatisfy { $0.isOn })
        #expect(d.payLabel == "Pagar a 4 · $4,004.60")
        #expect(d.canPay)
        let people = json(d.requests[0])["people"] as? [[String: Any]]
        #expect(people?.compactMap { $0["teamMemberId"] as? String } == ["t1", "t2", "t3", "t4"])
    }

    @Test("given Jaquelín unchecked, should label 'Pagar a 3 · …' and send the other three")
    func uncheck() {
        var d = draft(crew(others: false))
        d.togglePerson("t1")
        #expect(d.payLabel == "Pagar a 3 · $3,129.17")
        let people = json(d.requests[0])["people"] as? [[String: Any]]
        #expect(people?.compactMap { $0["teamMemberId"] as? String } == ["t2", "t3", "t4"])
    }

    @Test("given nobody checked, should say 'Elige a quién pagas' and be disabled")
    func none() {
        var d = draft(crew(others: false))
        for id in ["t1", "t2", "t3", "t4"] { d.togglePerson(id) }
        #expect(d.payLabel == "Elige a quién pagas")
        #expect(d.canPay == false)
    }

    @Test("should describe each person: hours and rate, or the fixed salary")
    func facts() {
        let d = draft(crew())
        #expect(d.people[0].facts == "35:01 h en Oriente · $25.00 por hora")
        #expect(d.people[1].facts == "42:10 h · $25.00 por hora")
        #expect(d.people[2].facts == "Sueldo fijo por semana · se carga a Oriente")
        #expect(d.people[2].name == "Maria Dolores Santamaria")
        #expect(d.people[0].amountText == "$875.43")
    }

    @Test("given a person with hours at another store, should offer the switch with the board's words")
    func offer() {
        let d = draft(crew())
        let p = d.people[0]
        #expect(p.hasOther)
        #expect(p.otherTitle == "También ganó $174.17 en Farmacia Lolita (6:58 h)")
        #expect(p.otherHint == "Actívalo para pagarle todo junto. Si no, Lolita lo paga desde su Por pagar.")
        #expect(d.people[1].hasOther == false)
        #expect(d.people[2].hasOther == false)
    }

    @Test("given the switch on, should add the other store's pay, say so, and send includeOtherStores")
    func join() {
        var d = draft(crew())
        d.toggleJoin("t1")
        let p = d.people[0]
        #expect(p.joined)
        #expect(p.amountText == "$1,049.60")
        #expect(p.otherTitle == "Incluye $174.17 de Farmacia Lolita")
        #expect(p.otherHint == "Se registra $875.43 en Oriente y $174.17 en Lolita, y ya no aparece en Por pagar de Lolita.")
        #expect(d.payLabel == "Pagar a 4 · $4,178.77 (incl. $174.17 de Lolita)")
        #expect(d.requests.count == 1)
        #expect(json(d.requests[0])["includeOtherStores"] as? Bool == true)
    }

    @Test("given the switch off, should send includeOtherStores false")
    func noJoin() {
        #expect(json(draft(crew()).requests[0])["includeOtherStores"] as? Bool == false)
    }

    @Test("given a switch on for someone then unchecked, should drop their other-store pay")
    func joinThenUncheck() {
        var d = draft(crew())
        d.toggleJoin("t1")
        d.togglePerson("t1")
        #expect(d.payLabel == "Pagar a 3 · $3,129.17")
        #expect(d.requests.count == 1)
        #expect(json(d.requests[0])["includeOtherStores"] as? Bool == false)
    }

    @Test("given an encargado of one store, should not offer the switch and ignore a toggle")
    func noAccess() {
        var d = draft(crew(), canJoin: false)
        #expect(d.people[0].hasOther == false)
        d.toggleJoin("t1")
        #expect(d.people[0].joined == false)
        #expect(json(d.requests[0])["includeOtherStores"] as? Bool == false)
    }

    @Test("given one person joined and others not, should make two requests with different ids, the joined one first")
    func mixed() {
        var d = draft(crew(), id: "abc")
        d.toggleJoin("t1")
        // t1 is the only one with another store, so give t2 the same and leave it off.
        #expect(d.requests.count == 1)
        let lolita = #"[{"locationId":"loc-lolita","locationName":"Farmacia Lolita","minutes":60,"amount":"25.00"}]"#
        let u = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: "2000", people: [
            person("a", "Ana", minutes: 600, amount: "250", rate: "25", others: lolita),
            person("b", "Beto", minutes: 600, amount: "250", rate: "25", others: lolita),
            person("c", "Cata", minutes: 600, amount: "250", rate: "25"),
        ])
        var m = draft(u, id: "abc")
        m.toggleJoin("a")
        #expect(m.requests.count == 2)
        #expect(m.requests[0].clientRequestId != m.requests[1].clientRequestId)
        #expect(m.requests[0].includeOtherStores == true)
        #expect(m.requests[0].people?.map(\.teamMemberId) == ["a"])
        #expect(m.requests[1].includeOtherStores == false)
        #expect(m.requests[1].people?.map(\.teamMemberId) == ["b", "c"])
        #expect(m.requests.allSatisfy { $0.clientRequestId.hasPrefix("abc") })
    }

    @Test("should explain where the amounts come from")
    func note() {
        #expect(draft(crew()).payrollNote == "Por horas: turnos en Oriente del 16 al 22 nov × tarifa. Sueldo fijo: el monto acordado. Se registra un gasto por persona y por sucursal, pagado hoy.")
    }
}

struct PayDraftRetryTests {
    @Test("given a retry of the same draft, clientRequestId should be the same; a new sheet gets a new one")
    func stable() {
        let d = draft(renta, id: "fixed-id")
        #expect(d.requests[0].clientRequestId == "fixed-id")
        #expect(d.requests[0].clientRequestId == d.requests[0].clientRequestId)
        let a = PayDraft(renta, rule: nil, storeName: "Oriente", today: today, canJoinOtherStores: false)
        let b = PayDraft(renta, rule: nil, storeName: "Oriente", today: today, canJoinOtherStores: false)
        #expect(a.requests[0].clientRequestId != b.requests[0].clientRequestId)
    }

    @Test("given an edit between tries, the id should not change")
    func editKeepsId() {
        var d = draft(luz, rule: luzRule)
        d.amountInput = "1400"
        let first = d.requests[0].clientRequestId
        d.amountInput = "1450"
        #expect(d.requests[0].clientRequestId == first)
    }
}

struct PayDraftIdentityTests {
    @Test("should expose the occurrence id for the URL and its short name for the toast")
    func identity() {
        let u = upcoming("Renta", type: "RENT", due: "2026-12-01", amount: "8500", ruleId: "r1")
        let d = PayDraft(u, rule: rule("r1"), storeName: "Oriente", today: StoreDay(year: 2026, month: 11, day: 23), canJoinOtherStores: false)
        #expect(d.occurrenceId == "r1:2026-12-01")
        #expect(d.occurrenceName == "Renta")
    }
}
