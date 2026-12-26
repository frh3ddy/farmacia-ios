import Foundation

// MARK: - Más
//
// What the Más tab says beside each row (board Mas). The store's name is already at the top, so it isn't repeated.

public enum MoreMenu {
    public struct Badge: Equatable, Sendable {
        public let text: String
        public let tone: Tone
    }

    /// Gastos: `due`, the due dates of everything in Por pagar.
    public static func bills(due: [StoreDay], today: StoreDay) -> Badge? {
        guard !due.isEmpty else { return nil }
        let overdue = due.filter { $0 < today }.count
        guard overdue > 0 else { return Badge(text: "\(due.count) por pagar", tone: .neutral) }
        return Badge(text: "\(overdue) \(overdue == 1 ? "vencido" : "vencidos") · \(due.count) por pagar", tone: .critical)
    }

    public static func onShift(_ count: Int) -> Badge? {
        count > 0 ? Badge(text: "\(count) en turno", tone: .positive) : nil
    }

    public static func missingPIN(_ count: Int) -> Badge? {
        count > 0 ? Badge(text: "\(count) sin PIN", tone: .caution) : nil
    }

    public static func roleLine(_ role: StaffRole, storeCount: Int) -> String {
        switch storeCount {
        case ...1: role.displayName
        case 2: "\(role.displayName) · las dos sucursales"
        default: "\(role.displayName) · \(storeCount) sucursales"
        }
    }

    public static func note(_ role: StaffRole, storeCount: Int) -> String? {
        if role == .cashier {
            return "Ves productos, existencias y alertas. Gastos, nómina y reportes los ven el dueño, el encargado y el contador."
        }
        return storeCount > 1 ? "Todo lo que registras es de la sucursal de arriba. Toca su nombre para cambiarla." : nil
    }
}
