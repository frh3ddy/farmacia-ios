import Foundation
import Testing
@testable import FarmaciaKit

private let today = StoreDay(year: 2026, month: 11, day: 23)
private func draft() -> ExpenseDraft { ExpenseDraft(role: .owner, storeName: "Oriente", today: today, clientRequestId: "r") }
private let renta = LastExpenseInput(amount: Decimal(string: "8500")!, vendor: "Sr. Jiménez", description: "Renta del local")

struct LastExpenseTests {
    @Test("given last Renta $8,500 to Sr. Jiménez, should hint it and offer the chip")
    func hintAndChip() {
        var d = draft()
        d.type = .rent
        d.last = renta
        #expect(d.lastHint == "La última vez: $8,500.00 a Sr. Jiménez")
        #expect(d.useLastChip == "Usar $8,500.00")
    }

    @Test("given a last one without vendor, should hint the amount alone")
    func noVendor() {
        var d = draft()
        d.type = .rent
        d.last = LastExpenseInput(amount: Decimal(string: "120.5")!, vendor: nil, description: nil)
        #expect(d.lastHint == "La última vez: $120.50")
    }

    @Test("given no last one, should say Escribe cuánto fue and have no chip")
    func none() {
        var d = draft()
        d.type = .rent
        #expect(d.lastHint == "Escribe cuánto fue")
        #expect(d.useLastChip == nil)
    }

    @Test("given payroll, should say it is calculated from Square")
    func payroll() {
        var d = draft()
        d.type = .payroll
        #expect(d.lastHint == "Calculado de Square · cámbialo si pagaste distinto")
        #expect(d.useLastChip == nil)
    }

    @Test("given offline, should skip the last one")
    func offline() {
        var d = draft()
        d.type = .rent
        d.last = renta
        d.isOffline = true
        #expect(d.useLastChip == nil)
        #expect(d.lastHint == "Escribe cuánto fue")
    }

    @Test("given empty Qué fue and A quién, should fill them from the last one")
    func fills() {
        var d = draft()
        d.type = .rent
        d.applyLast(renta)
        #expect(d.what == "Renta del local")
        #expect(d.vendor == "Sr. Jiménez")
        #expect(d.last == renta)
    }

    @Test("given Qué fue already typed, should not overwrite it (A quién still fills)")
    func keepsTyped() {
        var d = draft()
        d.type = .rent
        d.what = "Renta noviembre"
        d.applyLast(renta)
        #expect(d.what == "Renta noviembre")
        #expect(d.vendor == "Sr. Jiménez")
    }

    @Test("given Usar, should put the amount in Monto")
    func useChip() {
        var d = draft()
        d.type = .rent
        d.last = renta
        d.useLast()
        #expect(d.amount == Decimal(string: "8500"))
    }

    @Test("given the last-expense query, should ask for the newest paid one of the type, store or general")
    func query() {
        #expect(ExpenseQuery.last(type: .rent, locationId: "loc-1") == ["locationId": "loc-1", "type": "RENT", "isPaid": "true", "limit": "1"])
        #expect(ExpenseQuery.last(type: .professional, locationId: nil, general: true)
                == ["scope": "general", "type": "PROFESSIONAL", "isPaid": "true", "limit": "1"])
    }
}
