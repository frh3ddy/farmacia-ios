import Foundation
import Testing
@testable import FarmaciaKit

// Fredy (2026-12-02): "Revisar turnos" in Por pagar opens Nómina on that person and that week.
struct NominaStartTests {
    typealias F = NominaFixtures
    let chips = ["mar", "jaq", "dol"]
    let lastWeek = StoreDay(year: 2026, month: 11, day: 16)...StoreDay(year: 2026, month: 11, day: 22)

    @Test("given a person in the chips and last week, that person and Semana pasada")
    func person() {
        let start = NominaStart.make(memberId: "jaq", week: lastWeek, chips: chips, today: F.today)
        #expect(start.memberId == "jaq")
        #expect(start.period == .week(offset: 1))
    }

    @Test("given a person not in the chips, the first chip, still on that week")
    func missing() {
        let start = NominaStart.make(memberId: "zz", week: lastWeek, chips: chips, today: F.today)
        #expect(start.memberId == "mar")
        #expect(start.period == .week(offset: 1))
    }

    @Test("given nothing (opened from Más), the first chip and this week")
    func plain() {
        let start = NominaStart.make(memberId: nil, week: nil, chips: chips, today: F.today)
        #expect(start.memberId == "mar")
        #expect(start.period == .week(offset: 0))
    }
}

struct PayDraftReviewTests {
    static func payroll(_ people: [String]) -> UpcomingExpense {
        let list = people.map { #"{"teamMemberId":"\#($0)","name":"\#($0)","mode":"HOURS","minutes":60,"amount":"25.00","rate":"25.00","otherStores":[]}"# }
        let json = #"{"id":"occ","ruleId":"r","locationId":"ori","type":"PAYROLL","name":"Nómina","kind":"PAYROLL","amount":"50.00","dueDate":"2026-11-23","periodStart":"2026-11-16","periodEnd":"2026-11-22","payroll":[\#(list.joined(separator: ","))]}"#
        return try! JSONDecoder().decode(UpcomingExpense.self, from: Data(json.utf8))
    }

    @Test("given a payroll week, Revisar turnos targets the first person still checked and that week")
    func target() {
        var draft = PayDraft(Self.payroll(["jaq", "mar"]), rule: nil, storeName: "Oriente", today: NominaFixtures.today,
                             canJoinOtherStores: false)
        #expect(draft.reviewTarget.memberId == "jaq")
        #expect(draft.reviewTarget.week == StoreDay(year: 2026, month: 11, day: 16)...StoreDay(year: 2026, month: 11, day: 22))
        draft.togglePerson("jaq")
        #expect(draft.reviewTarget.memberId == "mar")
    }
}
