import Foundation

// MARK: - Store Setup
//
// GET /store-setup/checklist: the owner's "Configurar {sucursal}" (board Configurar). Inicio shows
// it until the four items are done.

public struct StoreSetup: Decodable, Sendable {
    public struct Person: Decodable, Sendable {
        public let name: String
    }

    public struct Review: Decodable, Sendable {
        public let at: Date
        public let by: Person?
    }

    private struct Item: Decodable, Sendable {
        let key: String
        let done: Bool
        let missingPin: [Person]?
        let activeRules: Int?
        let endedAt: Date?
        let reviewed: Review?
    }

    public enum Kind: Sendable { case pins, recurring, count, receiving }

    public struct Row: Equatable, Sendable {
        public let kind: Kind
        public let isDone: Bool
        public let title: String
        public let detail: String
        public let why: String?
        /// The button; nil: nothing to do or see.
        public let action: String?
    }

    public let done: Int
    public let total: Int
    private let items: [Item]

    public var isPending: Bool { done < total }
    public var countText: String { "\(done) de \(total)" }
    public var listTitle: String {
        !isPending ? "Todo listo" : total - done == 1 ? "Falta 1" : "Faltan \(total - done)"
    }

    public func lead(storeName: String) -> String {
        isPending ? "\(countText) listos. Cuando estén los cuatro, esta lista deja de aparecer en Inicio."
            : "\(storeName) está lista. Esta lista ya no aparece en Inicio."
    }

    /// `plan`: who receives now, nil if unknown. An item this version doesn't know has no row.
    public func rows(storeName: String, plan: String?, storeCount: Int, now: Date = Date()) -> [Row] {
        items.compactMap { item in
            switch item.key {
            case "EMPLOYEE_PINS":
                return Row(kind: .pins, isDone: item.done, title: "Empleados con PIN",
                           detail: item.done ? "Todos los que entran a \(storeName) tienen PIN." : Self.missing(item.missingPin ?? []),
                           why: nil, action: item.done ? "Ver" : "Poner PIN")
            case "RECURRING_EXPENSES":
                let count = item.activeRules ?? 0
                return Row(kind: .recurring, isDone: item.done, title: "Gastos recurrentes",
                           detail: !item.done ? "Aún no hay gastos de \(storeName)." : count == 1 ? "1 activo." : "\(count) activos.",
                           why: item.done ? nil : "Renta, luz, agua: sin ellos no se sabe lo que deja la sucursal.",
                           action: item.done ? "Ver" : "Agregar")
            case "STOCK_COUNT":
                return Row(kind: .count, isDone: item.done, title: "Conteo general",
                           detail: item.endedAt.map { "Terminado el \(DisplayDate.shortDay($0, now: now))." } ?? "Aún no se hace en \(storeName).",
                           why: item.done ? nil : "Corrige las existencias. Al terminar eliges si las diferencias cuentan como merma.",
                           action: item.done ? nil : "Empezar")
            case "RECEIVING":
                let who = item.reviewed?.by.map { " por \($0.name)" } ?? ""
                let state = item.reviewed.map { "revisado\(who), \(DisplayDate.shortDay($0.at, now: now))." } ?? "falta confirmar."
                let detail = plan.map { "\($0) · \(state)" } ?? state.prefix(1).uppercased() + state.dropFirst()
                let scope = storeCount > 1 ? "vale para todas las sucursales." : ""
                return Row(kind: .receiving, isDone: item.done, title: "Quién recibe a los proveedores", detail: detail,
                           why: storeCount < 2 ? nil : item.done ? "V\(scope.dropFirst())" : "Ya funciona así. Confírmalo o cámbialo: \(scope)",
                           action: item.done ? "Cambiar" : "Revisar")
            default:
                return nil
            }
        }
    }

    private static func missing(_ people: [Person]) -> String {
        let names = people.map(\.name)
        switch names.count {
        case 0: return "Alguien no tiene PIN: no puede entrar."
        case 1: return "\(names[0]) no tiene PIN: no puede entrar."
        case 2: return "\(names[0]) y \(names[1]) no tienen PIN: no pueden entrar."
        default: return "\(names[0]), \(names[1]) y \(names.count - 2) más no tienen PIN: no pueden entrar."
        }
    }
}
