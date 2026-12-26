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
        var lastLogin: Date?
        public init(id: String, name: String, stores: [Store], hasPIN: Bool, isActive: Bool, lastLogin: Date? = nil) {
            (self.id, self.name, self.stores, self.hasPIN, self.isActive, self.lastLogin) = (id, name, stores, hasPIN, isActive, lastLogin)
        }
    }

    public struct Row: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let initials: String
        public let tags: [Tag]
        public let lastLogin: String
    }

    /// "Oriente · Cajero"
    public struct Tag: Hashable, Sendable {
        public let label: String
        /// The store the session is in.
        public let isHere: Bool
    }

    public let active: [Row]
    public let inactive: [Row]
    public enum Missing: Sendable { case store, pin }
    public struct Need: Identifiable, Sendable {
        public let row: Row
        public let missing: Missing
        public var id: String { row.id }
    }

    /// Active, but can't get in yet.
    public let needs: [Need]

    /// `here`: the name of the store the session is in.
    public init(_ people: [Person], here: String? = nil) {
        let sorted = people.sorted { a, b in
            let x = Self.rank(a), y = Self.rank(b)
            return x == y ? a.name.localizedStandardCompare(b.name) == .orderedAscending : x < y
        }
        active = sorted.filter(\.isActive).map { Self.row($0, here) }
        inactive = sorted.filter { !$0.isActive }.map { Self.row($0, here) }
        needs = sorted.filter(\.isActive).compactMap { person in
            if person.stores.isEmpty { return Need(row: Self.row(person, here), missing: .store) }
            return person.hasPIN ? nil : Need(row: Self.row(person, here), missing: .pin)
        }
    }

    public var intro: String {
        let people = active.count == 1 ? "1 persona" : "\(active.count) personas"
        if needs.isEmpty { return "\(people) \(active.count == 1 ? "puede" : "pueden") entrar con su PIN." }
        if active.count == 1 { return "\(people). Le falta algo para entrar." }
        return "\(people). A \(needs.count) le\(needs.count == 1 ? "" : "s") falta algo para entrar."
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

    /// "Entró hoy 9:02 a.m.", "Entró hace 6 días"
    public static func lastLogin(_ date: Date?, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        guard let date else { return "Todavía no entra" }
        let day = DisplayDate.relative(date, now: now, timeZone: timeZone)
        return "Entró \(day)" + (["hoy", "ayer"].contains(day) ? " \(DisplayDate.time(date, timeZone: timeZone))" : "")
    }

    /// To confirm a role change in one store.
    public static func roleChange(store: String, from old: StaffRole, to new: StaffRole, otherStores: [String]) -> String {
        let others = otherStores.map { PayrollEntry.shortStore($0) }.formatted(.list(type: .and).locale(Locale(identifier: "es_MX")))
        return "En \(PayrollEntry.shortStore(store)): \(old.displayName) → \(new.displayName). \(access(new))"
            + (otherStores.isEmpty ? "" : " En \(others) no cambia.")
    }

    private static func row(_ person: Person, _ here: String?) -> Row {
        let stores = person.stores.filter { $0.name == here } + person.stores.filter { $0.name != here }
        let tags = stores.map { Tag(label: "\(PayrollEntry.shortStore($0.name)) · \($0.role.displayName)", isHere: $0.name == here) }
        return Row(id: person.id, name: person.name, initials: PayrollStaff.initials(person.name),
                   tags: tags.isEmpty ? [Tag(label: "Sin sucursal", isHere: false)] : tags, lastLogin: lastLogin(person.lastLogin))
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
