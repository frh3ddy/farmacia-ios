import Foundation
import Testing
@testable import FarmaciaKit

private let week = StoreDay(year: 2026, month: 11, day: 16)...StoreDay(year: 2026, month: 11, day: 22)
private let today = StoreDay(year: 2026, month: 11, day: 23)
private func money(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private let jaquelin = PayrollSummaryInput(
    teamMemberId: "tm-1", name: "Jaquelín Pérez", hourlyRate: money("25"),
    stores: [
        .init(locationId: "loc-oriente", locationName: "Oriente", workedMinutes: 2101, cost: money("875.43")),
        .init(locationId: "loc-lolita", locationName: "Farmacia Lolita", workedMinutes: 418, cost: money("174.17")),
    ])

private func occurrence() -> UpcomingExpense {
    upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
             amount: "1000", ruleId: "rule", people: [person("tm-1", "Jaquelín Pérez", minutes: 2101, amount: "875.43")])
}

private func entry(upcoming: [UpcomingExpense] = [], config: PayrollConfigInput = .init(fixed: [:]),
                   summary: PayrollSummaryInput = jaquelin, location: String = "loc-oriente", role: StaffRole = .owner) -> PayrollEntry {
    PayrollEntry.make(summary: summary, upcoming: upcoming, config: config, week: week, locationId: location, role: role)
}

/// Jaquelín on a $3,000.00 fixed salary at Lolita.
private let fixedAtLolita = PayrollConfigInput(fixed: ["tm-1": .init(homeLocationId: "loc-lolita", homeName: "Farmacia Lolita", amount: money("3000"))])

struct PayrollEntryTests {
    @Test("given 2101 min in Oriente and 418 in Lolita, should have total $1,049.60 and two lines")
    func lines() {
        let e = entry()
        #expect(e.total == money("1049.60"))
        #expect(e.lines.count == 2)
        #expect(e.lines[0].text == "35:01 h en Oriente × $25.00 · $875.43")
        #expect(e.lines[1].text == "6:58 h en Farmacia Lolita · $174.17 · se registra en Lolita")
        #expect(e.fillText == "Nómina Jaquelín · 16 – 22 nov")
    }

    @Test("given the store's payroll occurrence lists her, should route to the occurrence with people and amount")
    func occurrenceRoute() throws {
        let e = entry(upcoming: [occurrence()])
        #expect(e.route == .occurrence("rule:2026-11-23"))
        let body = try #require(e.payRequest(date: today, reference: nil, clientRequestId: "c1"))
        #expect(body.people == [.init(teamMemberId: "tm-1", amount: money("1049.60"))])
        #expect(body.date == "2026-11-23")
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        #expect(json.contains("\"teamMemberId\":\"tm-1\""))
        #expect(json.contains("\"amount\":1049.6"))
    }

    @Test("given an occurrence of another store or week, should not use it")
    func otherOccurrence() {
        let elsewhere = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                                 amount: "1", location: "loc-lolita", ruleId: "x", people: [person("tm-1", "J", amount: "1")])
        let otherWeek = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-30", periodStart: "2026-11-23", periodEnd: "2026-11-29",
                                 amount: "1", ruleId: "y", people: [person("tm-1", "J", amount: "1")])
        let notListed = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                                 amount: "1", ruleId: "z", people: [person("tm-9", "Otro", amount: "1")])
        #expect(entry(upcoming: [elsewhere, otherWeek, notListed]).route == .payrollEndpoint)
    }

    @Test("given no occurrence, should route to the payroll endpoint with the week as the period")
    func endpointRoute() throws {
        let e = entry()
        #expect(e.route == .payrollEndpoint)
        let body = try #require(e.payrollRequest(date: today, reference: "R1", clientRequestId: "c1"))
        #expect(body.periodStart.string == "2026-11-16")
        #expect(body.periodEnd.string == "2026-11-22")
        #expect(body.amount == money("1049.60"))
        #expect(body.locationId == nil)
        #expect(entry(upcoming: [occurrence()]).payrollRequest(date: today, reference: nil, clientRequestId: "c") == nil)
    }

    @Test("given a FIXED person (ask 25), should pay through the endpoint, whole at the home store, with no locationId")
    func fixedAtHome() throws {
        let e = entry(config: fixedAtLolita)
        #expect(e.route == .payrollEndpoint)
        #expect(e.lines.map(\.text) == ["Sueldo fijo · $3,000.00 · se registra en Lolita"])
        #expect(e.total == money("3000"))
        #expect(e.storesText(total: money("2500")) == "$2,500.00 en Lolita")
        let body = try #require(e.payrollRequest(date: today, reference: nil, total: money("2500"), clientRequestId: "c"))
        #expect(body.amount == money("2500"))
        #expect(body.locationId == nil)
    }

    @Test("given a FIXED person whose home is this store, should show one line here and no other store")
    func fixedHere() {
        let e = entry(config: fixedAtLolita, location: "loc-lolita")
        #expect(e.lines.map(\.text) == ["Sueldo fijo · $3,000.00"])
        #expect(e.storesText(total: nil) == nil)
    }

    @Test("given a FIXED person with an occurrence, should still pay through it")
    func fixedWithOccurrence() {
        #expect(entry(upcoming: [occurrence()], config: fixedAtLolita).route == .occurrence("rule:2026-11-23"))
    }

    @Test("given a manager (config unknown), should not block anyone")
    func managerNoConfig() {
        #expect(entry(role: .manager).route == .payrollEndpoint)
    }

    @Test("given a manager or accountant (payroll-summary is their store only), should book only this store's share",
          arguments: [StaffRole.manager, .accountant])
    func oneStoreBooking(role: StaffRole) throws {
        let e = entry(role: role)
        #expect(e.lines.map(\.locationId) == ["loc-oriente"])
        #expect(e.total == money("875.43"))
        #expect(e.storesText(total: money("900")) == nil)
        let body = try #require(e.payrollRequest(date: today, reference: nil, total: money("900"), clientRequestId: "c"))
        #expect(body.locationId == "loc-oriente")
        #expect(body.amount == money("900"))
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        #expect(json.contains("\"locationId\":\"loc-oriente\""))
    }

    @Test("given the owner, should book every store (no locationId) and say where each part goes")
    func ownerAllStores() throws {
        let e = entry()
        #expect(e.lines.count == 2)
        #expect(try #require(e.payrollRequest(date: today, reference: nil, clientRequestId: "c")).locationId == nil)
        #expect(e.storesText(total: money("1000.00")) == "$834.06 en Oriente y $165.94 en Lolita")
    }

    @Test("given the owner and hours at another store only, should name that store, not this one")
    func ownerOtherStoreOnly() {
        let lolita = PayrollSummaryInput(teamMemberId: "t", name: "Ana López", hourlyRate: nil,
                                         stores: [.init(locationId: "loc-lolita", locationName: "Farmacia Lolita", workedMinutes: 60, cost: money("25"))])
        #expect(entry(summary: lolita).storesText(total: nil) == "$25.00 en Lolita")
        #expect(entry(summary: lolita, location: "loc-lolita").storesText(total: nil) == nil)
    }

    @Test("given an edited total $1,000.00, should split by minutes and add up to the cent")
    func editedTotal() {
        let e = entry()
        let parts = e.split(total: money("1000.00"))
        #expect(parts.reduce(Decimal(0)) { $0 + $1.amount } == money("1000.00"))
        #expect(parts.map(\.amount) == [money("834.06"), money("165.94")])
        #expect(e.summary(total: money("1000.00")) == "$834.06 en Oriente y $165.94 en Lolita")
        #expect(e.summary(total: nil) == "$875.43 en Oriente y $174.17 en Lolita")
    }

    @Test("given one store only, should summarize with that store")
    func oneStore() {
        let one = PayrollSummaryInput(teamMemberId: "t", name: "Ana López", hourlyRate: money("25"),
                                      stores: [.init(locationId: "loc-oriente", locationName: "Oriente", workedMinutes: 60, cost: money("25"))])
        #expect(entry(summary: one).summary(total: nil) == "$25.00 en Oriente")
    }
}

struct PayrollConflictTests {
    private static let doublePay = NetworkError.httpError(
        statusCode: 409, message: "Ya se le pagó a Ana López en Oriente por un periodo que se cruza")

    private static let reusedRequest = NetworkError.httpError(
        statusCode: 409, message: "This clientRequestId was already used for a different expense")

    @Test("given a payroll 409, should show the server's own (Spanish) message")
    func payrollConflict() {
        #expect(GastoNuevoSave.message(for: Self.doublePay, payroll: true) == nil)
    }

    @Test("given a plain 409 (same request id, other amount, type or store), should say so in Spanish, not as saved")
    func plainConflict() {
        #expect(GastoNuevoSave.message(for: Self.reusedRequest, payroll: false)
                == "Ya se guardó un gasto con otros datos (monto, tipo o sucursal). Revísalo en Gastos antes de guardar otra vez.")
    }

    @Test("given a payroll 403 (a store this payer can't book), should say so in Spanish, not \"Acceso no autorizado\"")
    func payrollForbidden() {
        #expect(GastoNuevoSave.message(for: .unauthorized(message: nil), payroll: true)
                == "No tienes acceso a la sucursal donde se registra este pago. Pídele al dueño que lo registre.")
        #expect(GastoNuevoSave.message(for: .unauthorized(message: nil), payroll: false) == nil)
    }

    @Test("given a payroll 400 or 404 from ask 25, should show the server's text",
          arguments: ["locationId debe ser texto", "Sucursal no encontrada", "Ana López tiene sueldo fijo en Lolita; se paga ahí"])
    func payrollServerText(message: String) {
        let error = NetworkError.httpError(statusCode: message.hasPrefix("Sucursal") ? 404 : 400, message: message)
        #expect(GastoNuevoSave.message(for: error, payroll: true) == nil)
        #expect(error.errorDescription == message)
    }

    @Test("given any other error, should leave the usual message")
    func otherErrors() {
        #expect(GastoNuevoSave.message(for: .httpError(statusCode: 500, message: nil), payroll: false) == nil)
        #expect(GastoNuevoSave.message(for: .networkUnavailable, payroll: false) == nil)
    }
}

struct PayrollConfigInputTests {
    @Test("given payroll-config rows, should keep only FIXED with a home store (the server's rule), with the amount and store name")
    func fromRows() throws {
        let config = PayrollConfigInput(rows: [
            .init(teamMemberId: "a", mode: "FIXED", homeLocationId: "loc-lolita", fixedAmount: "3000.50"),
            .init(teamMemberId: "b", mode: "FIXED", homeLocationId: nil, fixedAmount: "100"),
            .init(teamMemberId: "c", mode: "HOURS", homeLocationId: "loc-lolita", fixedAmount: nil),
        ], storeNames: ["loc-lolita": "Farmacia Lolita"])
        #expect(Set(config.fixed.keys) == ["a"])
        let a = try #require(config.fixed["a"])
        #expect(a == .init(homeLocationId: "loc-lolita", homeName: "Farmacia Lolita", amount: money("3000.50")))
    }
}
