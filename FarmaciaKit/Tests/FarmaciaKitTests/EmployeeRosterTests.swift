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

    @Test("One role: the role and where; different roles: each with its store")
    func detail() {
        func text(_ stores: [(String, StaffRole)]) -> String { EmployeeRoster([person("Ana", stores)]).active[0].detail }
        #expect(text([("Farmacia Lolita", .cashier)]) == "Cajero · Lolita")
        #expect(text([("Farmacia Lolita", .owner), ("Oriente", .owner)]) == "Dueño · Lolita y Oriente")
        #expect(text([("Farmacia Lolita", .manager), ("Oriente", .cashier)]) == "Encargado en Lolita, Cajero en Oriente")
        #expect(text([]) == "Sin sucursal")
    }

    @Test("Without a PIN they can't get in; a deactivated person needs no warning")
    func pinWarning() {
        let roster = EmployeeRoster([person("Ana", [("Oriente", .cashier)], pin: false), person("Eva", [], pin: false, active: false)])
        #expect(roster.active[0].warning == "Sin PIN")
        #expect(roster.inactive[0].warning == nil)
        #expect(roster.intro == "1 persona. Le falta el PIN para entrar.")
    }

    @Test("The intro counts who can get in")
    func intro() {
        let a = person("Ana", [("Oriente", .cashier)]), b = person("Beto", [("Oriente", .cashier)], pin: false)
        #expect(EmployeeRoster([a]).intro == "1 persona puede entrar con su PIN.")
        #expect(EmployeeRoster([a, person("Caro", [("Oriente", .cashier)])]).intro == "2 personas pueden entrar con su PIN.")
        #expect(EmployeeRoster([a, b]).intro == "2 personas. A 1 le falta el PIN para entrar.")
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
