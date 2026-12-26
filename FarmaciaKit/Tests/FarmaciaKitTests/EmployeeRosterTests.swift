import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Employee roster")
struct EmployeeRosterTests {
    private func person(_ name: String, _ stores: [(String, StaffRole)], pin: Bool = true, active: Bool = true) -> EmployeeRoster.Person {
        .init(id: name, name: name, stores: stores.map { .init(name: $0.0, role: $0.1) }, hasPIN: pin, isActive: active)
    }

    @Test("Active people by role, then by name; deactivated ones apart")
    func groups() {
        let roster = EmployeeRoster([
            person("Zoe", [("Farmacia Lolita", .cashier)]), person("Álvaro", [("Farmacia Lolita", .cashier)]),
            person("Luis", [("Oriente", .manager)]), person("Fredy", [("Farmacia Lolita", .owner)]),
            person("Eva", [], active: false),
        ])
        #expect(roster.active.map(\.name) == ["Fredy", "Luis", "Álvaro", "Zoe"])
        #expect(roster.inactive.map(\.name) == ["Eva"])
    }

    @Test("One tag per store with its role; the store you're in first and marked")
    func tags() {
        let roster = EmployeeRoster([person("Ana", [("Farmacia Lolita", .manager), ("Oriente", .cashier)])], here: "Oriente")
        #expect(roster.active[0].tags == [.init(label: "Oriente · Cajero", isHere: true), .init(label: "Lolita · Encargado", isHere: false)])
        #expect(EmployeeRoster([person("Ana", [])]).active[0].tags == [.init(label: "Sin sucursal", isHere: false)])
    }

    @Test("When they last got in, with the time only today and yesterday")
    func lastLogin() {
        let zone = TimeZone(identifier: "America/Mexico_City")!, now = Date(timeIntervalSince1970: 1_798_321_500)
        func meta(_ date: Date?) -> String { EmployeeRoster.lastLogin(date, now: now, timeZone: zone) }
        #expect(meta(now) == "Entró hoy 3:45 p.m.")
        #expect(meta(now.addingTimeInterval(-86_400)) == "Entró ayer 3:45 p.m.")
        #expect(meta(now.addingTimeInterval(-6 * 86_400)) == "Entró hace 6 días")
        #expect(meta(nil) == "Todavía no entra")
    }

    @Test("A role change says from what to what, what it opens there, and that the other stores stay the same")
    func roleChange() {
        let text = EmployeeRoster.roleChange(store: "Oriente", from: .cashier, to: .manager, otherStores: ["Farmacia Lolita"])
        #expect(text.hasPrefix("En Oriente: Cajero → Encargado."))
        #expect(text.contains(EmployeeRoster.access(.manager)))
        #expect(text.hasSuffix("En Lolita no cambia."))
        #expect(!EmployeeRoster.roleChange(store: "Oriente", from: .cashier, to: .manager, otherStores: []).contains("no cambia"))
    }

    @Test("Without a PIN or a store they can't get in; a deactivated person needs nothing")
    func missing() {
        let roster = EmployeeRoster([
            person("Ana", [("Oriente", .cashier)], pin: false), person("Beto", []), person("Caro", [], pin: false),
            person("Dora", [("Oriente", .cashier)]), person("Eva", [], pin: false, active: false),
        ])
        #expect(roster.needs.map(\.row.name) == ["Ana", "Beto", "Caro"])
        // The store first: a PIN alone wouldn't let Caro in.
        #expect(roster.needs.map(\.missing) == [.pin, .store, .store])
        #expect(roster.intro == "4 personas. A 3 les falta algo para entrar.")
    }

    @Test("The intro counts who can get in")
    func intro() {
        let a = person("Ana", [("Oriente", .cashier)]), b = person("Beto", [("Oriente", .cashier)], pin: false)
        #expect(EmployeeRoster([a]).intro == "1 persona puede entrar con su PIN.")
        #expect(EmployeeRoster([a, person("Caro", [("Oriente", .cashier)])]).intro == "2 personas pueden entrar con su PIN.")
        #expect(EmployeeRoster([a, b]).intro == "2 personas. A 1 le falta algo para entrar.")
        #expect(EmployeeRoster([b]).intro == "1 persona. Le falta algo para entrar.")
    }

    @Test("A PIN is exactly 4 digits: sign-in sends it at the fourth, so a longer one could never get in")
    func pin() {
        #expect(PINRule.isValid("1234"))
        #expect(!PINRule.isValid("123") && !PINRule.isValid("12345") && !PINRule.isValid("12a4") && !PINRule.isValid(""))
        #expect(PINRule.clean("12a 34-5678") == "1234")
    }

    @Test("What each role can do matches the app")
    func access() {
        #expect(EmployeeRoster.access(.manager).contains("gastos de su sucursal"))
        #expect(!EmployeeRoster.access(.cashier).contains("gastos"))
    }
}
