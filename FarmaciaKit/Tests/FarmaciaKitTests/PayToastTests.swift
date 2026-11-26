import Foundation
import Testing
@testable import FarmaciaKit

// D4: one toast after paying. "Pagaste {nombre}: $X. Ya está en gastos de {sucursal} · {meses}."

private let names = ["loc-oriente": "Oriente", "loc-lolita": "Lolita"]

struct PayToastTests {
    @Test("given rent paid in November for December, should say it is in December's expenses")
    func rentAhead() {
        let booked = [expense("e1", type: "RENT", amount: "8500", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-12-01", periodEnd: "2026-12-31")]
        let text = PayToast.text(name: "Renta", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text == "Pagaste Renta: $8,500.00. Ya está en gastos de Oriente · diciembre.")
    }

    @Test("given a bill that covers two months, should list both, joined with y")
    func twoMonths() {
        let booked = [expense("e1", type: "UTILITIES", amount: "1450", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-09-15", periodEnd: "2026-10-14")]
        let text = PayToast.text(name: "Luz", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text == "Pagaste Luz: $1,450.00. Ya está en gastos de Oriente · septiembre y octubre.")
    }

    @Test("given a bill over three months, should list them with commas and y")
    func threeMonths() {
        let booked = [expense("e1", type: "UTILITIES", amount: "3000", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-09-15", periodEnd: "2026-11-14")]
        let text = PayToast.text(name: "Luz", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text.hasSuffix("· septiembre, octubre y noviembre."))
    }

    @Test("given an expense with no period, should use the month it was paid in on the store clock")
    func noPeriod() {
        // 2026-12-01 03:00Z is still 30 Nov 21:00 in Mexico City.
        let booked = [expense("e1", type: "OTHER", amount: "100", date: "2026-12-01T03:00:00.000Z")]
        let text = PayToast.text(name: "Papelería", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text.hasSuffix("· noviembre."))
    }

    @Test("given a general bill, should say it is in the business's general expenses")
    func general() {
        let booked = [expense("e1", type: "PROFESSIONAL", amount: "2500", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-11-01", periodEnd: "2026-11-30", location: nil)]
        let text = PayToast.text(name: "Contador", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text == "Pagaste Contador: $2,500.00. Ya está en los gastos generales del negocio · noviembre.")
    }

    @Test("given payroll booked at this store and another, should split the amount between the two")
    func payrollTwoStores() {
        let booked = [
            expense("e1", type: "PAYROLL", amount: "3830.43", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-11-16", periodEnd: "2026-11-22", team: "t1"),
            expense("e2", type: "PAYROLL", amount: "174.17", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-11-16", periodEnd: "2026-11-22", location: "loc-lolita", team: "t1"),
        ]
        let text = PayToast.text(name: "Nómina", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text == "Pagaste Nómina: $4,004.60. $3,830.43 quedan en gastos de Oriente y $174.17 en los de Lolita.")
    }

    @Test("given payroll for a week that spans two months, should name both months")
    func payrollSpansMonths() {
        let booked = [expense("e1", type: "PAYROLL", amount: "700", date: "2026-11-30T18:00:00.000Z", periodStart: "2026-11-24", periodEnd: "2026-11-30", team: "t1"),
                      expense("e2", type: "PAYROLL", amount: "700", date: "2026-12-07T18:00:00.000Z", periodStart: "2026-11-30", periodEnd: "2026-12-06", team: "t2")]
        let text = PayToast.text(name: "Nómina", booked: booked, storeId: "loc-oriente", locationNames: names)
        #expect(text.hasSuffix("· noviembre y diciembre."))
    }

    @Test("given a store with no known name, should still read well")
    func unknownStore() {
        let booked = [expense("e1", type: "RENT", amount: "100", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-11-01", periodEnd: "2026-11-30")]
        let text = PayToast.text(name: "Renta", booked: booked, storeId: "loc-x", locationNames: [:])
        #expect(text == "Pagaste Renta: $100.00. Ya está en gastos de esta sucursal · noviembre.")
    }

    @Test("given nothing booked, should still confirm the payment without inventing a destination")
    func nothingBooked() {
        #expect(PayToast.text(name: "Renta", booked: [], storeId: "loc-oriente", locationNames: names) == "Pagaste Renta.")
    }
}

struct AlreadyRegisteredTests {
    @Test("given the API's 409 for a replayed payment, should be recognised")
    func yes() {
        #expect(NetworkError.httpError(statusCode: 409, message: "Este pago ya se registró").isAlreadyRegistered)
    }

    @Test("given other errors, should not be mistaken for it")
    func no() {
        #expect(!NetworkError.httpError(statusCode: 400, message: "x").isAlreadyRegistered)
        #expect(!NetworkError.timeout.isAlreadyRegistered)
        #expect(!NetworkError.unauthorized.isAlreadyRegistered)
    }
}
