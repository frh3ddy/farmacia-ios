import Foundation

// MARK: - Employee Roster
//
// Empleados' list (owner only): who can get in, with which role in which store, and who still has no PIN.

public struct EmployeeRoster: Sendable {
    public struct Store: Sendable {
        let name: String
        let role: StaffRole
        public init(name: String, role: StaffRole) { (self.name, self.role) = (name, role) }
    }

    public struct Person: Sendable {
        let id: String
        let name: String
        let stores: [Store]
        let hasPIN: Bool
        let isActive: Bool
        public init(id: String, name: String, stores: [Store], hasPIN: Bool, isActive: Bool) {
            (self.id, self.name, self.stores, self.hasPIN, self.isActive) = (id, name, stores, hasPIN, isActive)
        }
    }

    public struct Row: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let initials: String
        public let detail: String
        public let warning: String?
    }

    public let active: [Row]
    public let inactive: [Row]
    private let withoutPIN: Int

    public init(_ people: [Person]) {
        let sorted = people.sorted { a, b in
            let x = Self.rank(a), y = Self.rank(b)
            return x == y ? a.name.localizedStandardCompare(b.name) == .orderedAscending : x < y
        }
        active = sorted.filter(\.isActive).map(Self.row)
        inactive = sorted.filter { !$0.isActive }.map(Self.row)
        withoutPIN = people.count { $0.isActive && !$0.hasPIN }
    }

    public var intro: String {
        let people = active.count == 1 ? "1 persona" : "\(active.count) personas"
        if withoutPIN == 0 { return "\(people) \(active.count == 1 ? "puede" : "pueden") entrar con su PIN." }
        return active.count == 1 ? "\(people). Le falta el PIN para entrar." : "\(people). A \(withoutPIN) le\(withoutPIN == 1 ? "" : "s") falta el PIN para entrar."
    }

    /// What the role opens in the app, for the new employee form.
    public static func access(_ role: StaffRole) -> String {
        switch role {
        case .owner: "Ve y cambia todo, en todas sus sucursales."
        case .manager: "Mueve el inventario, ve ventas y reportes, y paga los gastos de su sucursal y la nómina."
        case .accountant: "Registra gastos y nómina, y ve los reportes. No mueve el inventario."
        case .cashier: "Busca y escanea productos y ve las alertas. No cambia nada."
        case .unknown: "Rol no reconocido: sin acceso."
        }
    }

    private static func row(_ person: Person) -> Row {
        Row(id: person.id, name: person.name, initials: PayrollStaff.initials(person.name), detail: detail(person.stores),
            warning: person.isActive && !person.hasPIN ? "Sin PIN" : nil)
    }

    private static func detail(_ stores: [Store]) -> String {
        guard let first = stores.first else { return "Sin sucursal" }
        let names = stores.map { PayrollEntry.shortStore($0.name) }
        if stores.allSatisfy({ $0.role == first.role }) {
            let list = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1]
            return "\(first.role.displayName) · \(list)"
        }
        return zip(stores, names).map { "\($0.role.displayName) en \($1)" }.joined(separator: ", ")
    }

    private static func rank(_ person: Person) -> Int {
        let order: [StaffRole] = [.owner, .manager, .accountant, .cashier]
        return person.stores.compactMap { order.firstIndex(of: $0.role) }.min() ?? order.count
    }
}

// MARK: - PIN Rule

public enum PINRule {
    /// The server takes 4 to 6, but sign-in sends the PIN at this digit: a longer one could never get in.
    public static let length = 4

    public static func isValid(_ pin: String) -> Bool { pin.count == length && clean(pin) == pin }

    /// What a PIN field keeps of what was typed or pasted.
    public static func clean(_ text: String) -> String { String(text.filter { $0.isASCII && $0.isNumber }.prefix(length)) }
}
