import Foundation
import Testing
@testable import FarmaciaKit

struct GastoNuevoSupportTests {
    static let sat28 = StoreDay(year: 2026, month: 11, day: 28)

    @Test("given saturday 28 nov, the newest closed week should be lunes 16 – domingo 22 nov, and 8 weeks back to 28 sep")
    func closedWeeks() {
        let weeks = PayrollWeeks.closed(today: Self.sat28)
        #expect(weeks.count == 8)
        #expect(weeks.first == StoreDay(year: 2026, month: 11, day: 16)...StoreDay(year: 2026, month: 11, day: 22))
        #expect(weeks.last == StoreDay(year: 2026, month: 9, day: 28)...StoreDay(year: 2026, month: 10, day: 4))
    }

    @Test("given monday 23 nov, the week that just ended (16 – 22 nov) should be the newest")
    func mondayToday() {
        #expect(PayrollWeeks.closed(today: StoreDay(year: 2026, month: 11, day: 23)).first?.lowerBound
                == StoreDay(year: 2026, month: 11, day: 16))
    }

    @Test("given sunday 22 nov, that week isn't over, so the newest should be 9 – 15 nov")
    func sundayToday() {
        #expect(PayrollWeeks.closed(today: StoreDay(year: 2026, month: 11, day: 22)).first?.lowerBound
                == StoreDay(year: 2026, month: 11, day: 9))
    }

    @Test("given a payroll summary, should keep known stores and label hours at an unknown Square location")
    func summaryInput() throws {
        let json = """
        {"teamMemberId":"tm1","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},"hourlyRate":25,
         "totalWorkedMinutes":2600,"totalCost":1083.33,"stores":[
          {"locationId":"oriente","locationName":"Oriente","workedMinutes":2101,"cost":875.43},
          {"locationId":null,"locationName":null,"workedMinutes":81,"cost":33.75}]}
        """
        let record = try JSONDecoder().decode(PayrollSummaryRecord.self, from: Data(json.utf8))
        let input = record.input(name: "Jaquelín Pérez")
        #expect(input.name == "Jaquelín Pérez")
        #expect(input.hourlyRate == 25)
        #expect(input.stores.map(\.locationName) == ["Oriente", "otra ubicación de Square"])
        #expect(input.stores.map(\.locationId) == ["oriente", ""])
    }

    @Test("given a zero hourly rate, the summary input should have no rate")
    func zeroRate() throws {
        let json = """
        {"teamMemberId":"tm1","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},"hourlyRate":0,"totalCost":0,"stores":[]}
        """
        let record = try JSONDecoder().decode(PayrollSummaryRecord.self, from: Data(json.utf8))
        #expect(record.input(name: "X").hourlyRate == nil)
    }

    @Test("remind options should read as the board draws them", arguments: [
        (Int?.none, "Sin aviso"), (0, "El mismo día, 9:00 a.m."), (1, "1 día antes, 9:00 a.m."), (3, "3 días antes, 9:00 a.m."),
    ])
    func remindLabel(days: Int?, label: String) {
        #expect(ReminderOption.label(days) == label)
        #expect(ReminderOption.all.contains(days))
    }

    @Test("given an owed bill due 30 nov and 1 day before, the reminder should be 29 nov 9:00 Mexico City (15:00 UTC)")
    func reminderDate() throws {
        let date = try #require(ReminderOption.fireDate(due: StoreDay(year: 2026, month: 11, day: 30), daysBefore: 1))
        #expect(ISO8601DateFormatter().string(from: date) == "2026-11-29T15:00:00Z")
        #expect(ReminderOption.fireDate(due: StoreDay(year: 2026, month: 11, day: 30), daysBefore: nil) == nil)
    }

    @Test("toast should name the type, amount and where it counts", arguments: [
        (false, false, "Gasto guardado: Insumos · $240.00 · Oriente"),
        (true, false, "Gasto guardado: Insumos · $240.00 · general"),
        (false, true, "Se envía cuando vuelva la señal"),
    ])
    func toast(general: Bool, queued: Bool, text: String) {
        #expect(GastoNuevoToast.text(type: .supplies, amount: 240, general: general, storeName: "Oriente", queued: queued) == text)
    }

    static let storeNames = ["loc-oriente": "Oriente", "loc-lolita": "Lolita"]

    @Test("given a fixed salary booked whole at its home store, the payroll toast should name that store, not the session store")
    func payrollToastHomeStore() {
        let booked = [expense("e1", type: "PAYROLL", amount: "3500", date: "2026-11-23T18:00:00.000Z", location: "loc-lolita")]
        #expect(GastoNuevoToast.payroll(booked: booked, storeNames: Self.storeNames) == "Gasto guardado: Nómina · $3,500.00 · Lolita")
    }

    @Test("given hours split across two stores, the payroll toast should say how much went to each")
    func payrollToastSplit() {
        let booked = [
            expense("e1", type: "PAYROLL", amount: "500", date: "2026-11-23T18:00:00.000Z"),
            expense("e2", type: "PAYROLL", amount: "174.17", date: "2026-11-23T18:00:00.000Z", location: "loc-lolita"),
            expense("e3", type: "PAYROLL", amount: "375.43", date: "2026-11-23T18:00:00.000Z"),
        ]
        #expect(GastoNuevoToast.payroll(booked: booked, storeNames: Self.storeNames)
                == "Gasto guardado: Nómina · $875.43 en Oriente y $174.17 en Lolita")
    }

    @Test("given a store the app can't name, the payroll toast should say otra sucursal, never an id")
    func payrollToastUnknownStore() {
        let booked = [expense("e1", type: "PAYROLL", amount: "100", date: "2026-11-23T18:00:00.000Z", location: "loc-x")]
        #expect(GastoNuevoToast.payroll(booked: booked, storeNames: Self.storeNames) == "Gasto guardado: Nómina · $100.00 · otra sucursal")
        #expect(GastoNuevoToast.payroll(booked: [], storeNames: Self.storeNames) == nil)
    }

    @Test("given the rule saved and its payment queued offline, the toast should say both, not that the payment failed")
    func queuedAfterRule() {
        #expect(GastoNuevoToast.queuedAfterRule == "Se agregó a Recurrentes. El pago se envía cuando vuelva la señal")
    }
}
