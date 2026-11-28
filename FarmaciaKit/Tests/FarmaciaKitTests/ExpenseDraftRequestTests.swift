import Foundation
import Testing
@testable import FarmaciaKit

private let today = StoreDay(year: 2026, month: 11, day: 23)

private func draft(_ role: StaffRole = .owner) -> ExpenseDraft {
    ExpenseDraft(role: role, storeName: "Oriente", today: today, clientRequestId: "req-1")
}

private func json<T: Encodable>(_ value: T) throws -> [String: Any] {
    let encoder = JSONEncoder()
    return try JSONSerialization.jsonObject(with: encoder.encode(value)) as! [String: Any]
}

struct CreateExpenseRequestTests {
    @Test("given general Contador $2,500, should send locationId null and type PROFESSIONAL")
    func general() throws {
        var d = draft(.accountant)
        d.type = .professional
        d.amountText = "2500"
        d.isGeneral = true
        let body = try json(try #require(d.expenseRequest))
        #expect(body["locationId"] is NSNull)
        #expect(body["type"] as? String == "PROFESSIONAL")
        #expect(body["amount"] as? Double == 2500)
        #expect(body["date"] as? String == "2026-11-23")
        #expect(body["clientRequestId"] as? String == "req-1")
        #expect(body["isPaid"] as? Bool == true)
    }

    @Test("given a store expense, should leave locationId out (the session store)")
    func store() throws {
        var d = draft()
        d.type = .supplies
        d.amountText = "240"
        let body = try json(try #require(d.expenseRequest))
        #expect(body["locationId"] == nil)
    }

    @Test("given por pagar vence 30 nov, should send isPaid false, date 2026-11-30 and no paidAt")
    func owed() throws {
        var d = draft()
        d.type = .maintenance
        d.amountText = "900"
        d.isPaid = false
        d.dueDate = StoreDay(year: 2026, month: 11, day: 30)
        let body = try json(try #require(d.expenseRequest))
        #expect(body["isPaid"] as? Bool == false)
        #expect(body["date"] as? String == "2026-11-30")
        #expect(body["paidAt"] == nil)
    }

    @Test("given empty texts, should leave them out; given filled ones, should trim and send them")
    func texts() throws {
        var d = draft()
        d.type = .rent
        d.amountText = "8500"
        d.what = "  "
        var body = try json(try #require(d.expenseRequest))
        for key in ["description", "vendor", "reference", "notes", "periodStart", "periodEnd"] { #expect(body[key] == nil) }
        d.what = " Renta nov "
        d.vendor = "Sr. Jiménez"
        d.reference = "F-12"
        d.notes = "ok"
        body = try json(try #require(d.expenseRequest))
        #expect(body["description"] as? String == "Renta nov")
        #expect(body["vendor"] as? String == "Sr. Jiménez")
        #expect(body["reference"] as? String == "F-12")
        #expect(body["notes"] as? String == "ok")
    }

    @Test("given counted in diciembre, should send the period; amount keeps cents")
    func period() throws {
        var d = draft()
        d.type = .rent
        d.amountText = "1,250.5"
        d.countsIn = MonthYear(year: 2026, month: 12)
        let body = try json(try #require(d.expenseRequest))
        #expect(body["periodStart"] as? String == "2026-12-01")
        #expect(body["periodEnd"] as? String == "2026-12-31")
        #expect(body["amount"] as? Double == 1250.5)
    }

    @Test("given a draft that can't save, should have no request")
    func cannotSave() {
        #expect(draft().expenseRequest == nil)
    }

    @Test("given the amount, should be a JSON number, not a string")
    func numberNotString() throws {
        var d = draft()
        d.type = .rent
        d.amountText = "240"
        let text = String(decoding: try JSONEncoder().encode(try #require(d.expenseRequest)), as: UTF8.self)
        #expect(text.contains("\"amount\":240"))
    }
}

struct PayrollRequestTests {
    @Test("given a payroll entry, should encode the week, total, date, and optional locationId")
    func body() throws {
        let week = StoreDay(year: 2026, month: 11, day: 16)...StoreDay(year: 2026, month: 11, day: 22)
        let request = CreatePayrollRequest(teamMemberId: "tm-1", week: week, amount: Decimal(string: "1049.60")!, date: today,
                                           reference: nil, locationId: "loc-1", clientRequestId: "req-1")
        let body = try json(request)
        #expect(body["teamMemberId"] as? String == "tm-1")
        #expect(body["periodStart"] as? String == "2026-11-16")
        #expect(body["periodEnd"] as? String == "2026-11-22")
        #expect(body["amount"] as? Double == 1049.6)
        #expect(body["locationId"] as? String == "loc-1")
        #expect(body["reference"] == nil)
    }
}
