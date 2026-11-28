import Foundation
import Testing
@testable import FarmaciaKit

private let today = StoreDay(year: 2026, month: 11, day: 23)

private func draft(_ role: StaffRole = .owner) -> ExpenseDraft {
    ExpenseDraft(role: role, storeName: "Oriente", today: today, clientRequestId: "req-1")
}

struct ExpenseDraftTests {
    @Test("given no type, should say Elige el tipo and disable Guardar")
    func noType() {
        let d = draft()
        #expect(d.summary == "Elige el tipo")
        #expect(d.saveLabel == "Guardar")
        #expect(!d.canSave)
    }

    @Test("given a type and no amount, should say Escribe el monto")
    func noAmount() {
        var d = draft()
        d.type = .supplies
        #expect(d.summary == "Escribe el monto")
        #expect(!d.canSave)
    }

    @Test("given Insumos $240 paid today in Oriente, should summarize it and label Guardar gasto pagado")
    func paidSummary() {
        var d = draft()
        d.type = .supplies
        d.amountText = "240"
        #expect(d.summary == "Insumos · $240.00 · pagado hoy · cuenta en noviembre · Oriente")
        #expect(d.saveLabel == "Guardar gasto pagado")
        #expect(d.canSave)
    }

    @Test("given owed and due 30 nov, should summarize por pagar with the due day and label Guardar por pagar")
    func owedSummary() {
        var d = draft()
        d.type = .maintenance
        d.amountText = "900"
        d.isPaid = false
        d.dueDate = StoreDay(year: 2026, month: 11, day: 30)
        #expect(d.summary == "Mantenimiento · $900.00 · por pagar · vence 30 nov · cuenta en noviembre · Oriente")
        #expect(d.saveLabel == "Guardar por pagar")
    }

    @Test("given paid on an earlier day, should say the day instead of hoy")
    func paidEarlier() {
        var d = draft()
        d.type = .rent
        d.amountText = "100"
        d.setPaidDate(StoreDay(year: 2026, month: 11, day: 20))
        #expect(d.summary.contains("pagado el 20 nov"))
    }

    @Test("given a paid date after today, should clamp to today")
    func noFuturePaid() {
        var d = draft()
        d.setPaidDate(StoreDay(year: 2026, month: 11, day: 30))
        #expect(d.paidDate == today)
    }

    @Test("given owed and untouched, should be due today + 7 days")
    func defaultDue() {
        #expect(draft().dueDate == StoreDay(year: 2026, month: 11, day: 30))
    }

    @Test("given role encargado, should not offer general or repeat, and ignore the general flag")
    func manager() {
        var d = draft(.manager)
        d.type = .supplies
        d.amountText = "10"
        d.isGeneral = true
        #expect(!d.canGeneral)
        #expect(!d.canRepeat)
        #expect(!d.isEffectivelyGeneral)
        #expect(d.summary.hasSuffix("Oriente"))
    }

    @Test("given owner or contador, should offer general and repeat")
    func ownerAndAccountant() {
        for role in [StaffRole.owner, .accountant] {
            let d = draft(role)
            #expect(d.canGeneral)
            #expect(d.canRepeat)
        }
    }

    @Test("given general, should summarize as general del negocio")
    func generalSummary() {
        var d = draft(.accountant)
        d.type = .professional
        d.amountText = "2500"
        d.isGeneral = true
        #expect(d.summary == "Contador o abogado · $2,500.00 · pagado hoy · cuenta en noviembre · general del negocio")
    }

    @Test("given payroll, should not allow general even for the owner, and not repeat")
    func payroll() {
        var d = draft()
        d.type = .payroll
        d.isGeneral = true
        #expect(!d.canGeneral)
        #expect(!d.canRepeat)
        #expect(!d.isEffectivelyGeneral)
    }

    @Test("given a text, should read the amount as a Decimal", arguments: [
        ("1,250.5", "1250.5"), ("240", "240"), ("$1,450.50", "1450.5"), ("0.99", "0.99"),
    ])
    func amountParsing(text: String, expected: String) {
        var d = draft()
        d.amountText = text
        #expect(d.amount == Decimal(string: expected, locale: Locale(identifier: "en_US_POSIX")))
    }

    @Test("given zero, letters, empty or 3 decimals, should have no amount and not save", arguments: ["0", "abc", "", "1.234", "-5", "0.00"])
    func badAmounts(text: String) {
        var d = draft()
        d.type = .rent
        d.amountText = text
        #expect(d.amount == nil)
        #expect(!d.canSave)
    }

    @Test("given offline, should label Guardar en el teléfono")
    func offline() {
        var d = draft()
        d.type = .rent
        d.amountText = "5"
        d.isOffline = true
        #expect(d.saveLabel == "Guardar en el teléfono")
    }

    @Test("given chips, should list them in the board's order and copy")
    func chips() {
        #expect(ExpenseDraft.chips.map(\.label) == ["Nómina", "Renta", "Luz, agua, internet", "Insumos", "Mantenimiento", "Impuestos",
                                                    "Seguro", "Publicidad", "Software", "Comisiones", "Contador o abogado", "Otro"])
        #expect(ExpenseDraft.chips.first?.type == .payroll)
    }
}
