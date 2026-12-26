import Foundation
import Testing
@testable import FarmaciaKit

struct MoreMenuTests {
    static let today = StoreDay(year: 2026, month: 12, day: 25)

    @Test("given 1 overdue bill among 5, should say both, in red")
    func overdue() {
        let days = [22, 25, 26, 27, 31].map { StoreDay(year: 2026, month: 12, day: $0) }
        #expect(MoreMenu.bills(due: days, today: Self.today) == .init(text: "1 vencido · 5 por pagar", tone: .critical))
        #expect(MoreMenu.bills(due: Array(days.prefix(1)) + [days[0]], today: Self.today)?.text == "2 vencidos · 2 por pagar")
    }

    @Test("given a bill due today, shouldn't call it overdue")
    func dueToday() {
        #expect(MoreMenu.bills(due: [Self.today], today: Self.today) == .init(text: "1 por pagar", tone: .neutral))
    }

    @Test("given nothing to say, should show no badge")
    func nothing() {
        #expect(MoreMenu.bills(due: [], today: Self.today) == nil)
        #expect(MoreMenu.onShift(0) == nil)
        #expect(MoreMenu.missingPIN(0) == nil)
    }

    @Test("given people on shift or without a PIN, should count them")
    func people() {
        #expect(MoreMenu.onShift(2) == .init(text: "2 en turno", tone: .positive))
        #expect(MoreMenu.missingPIN(1) == .init(text: "1 sin PIN", tone: .caution))
    }

    @Test("given how many stores a person has, should say it beside their role", arguments: [
        (StaffRole.owner, 2, "Dueño · las dos sucursales"), (.accountant, 3, "Contador · 3 sucursales"), (.cashier, 1, "Cajero"),
    ])
    func role(role: StaffRole, stores: Int, text: String) {
        #expect(MoreMenu.roleLine(role, storeCount: stores) == text)
    }

    @Test("given the role and its stores, the note under the list should say only what applies")
    func note() {
        #expect(MoreMenu.note(.cashier, storeCount: 1)
                == "Ves productos, existencias y alertas. Gastos, nómina y reportes los ven el dueño, el encargado y el contador.")
        #expect(MoreMenu.note(.owner, storeCount: 2)
                == "Todo lo que registras es de la sucursal de arriba. Toca su nombre para cambiarla.")
        #expect(MoreMenu.note(.manager, storeCount: 1) == nil)
    }
}
