import Foundation

// MARK: - Welcome
//
// Board Bienvenida: what each role can do, shown once per person on each phone, right after their first PIN.
// It promises only what the role has in this app: Empleados and unlocking a PIN are the owner's.

public struct Welcome: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public let icon: String
        public let title: String
        public let detail: String
    }

    public let hello: String
    public let lead: String
    public let items: [Item]
    /// Who does the rest. Empty for the owner.
    public let limitsTitle: String
    public let limits: String
    public let tips: [String]
    public let firstTab: AppTab

    /// Nil for a role this version doesn't know.
    public init?(role: StaffRole, name: String, store: String, storeCount: Int) {
        let store = PayrollEntry.shortStore(store), hasMore = storeCount > 1
        let stores = !hasMore ? store : storeCount == 2 ? "las dos sucursales" : "las \(storeCount) sucursales"
        let use = "Esto es lo que vas a usar."
        firstTab = role == .cashier ? .productos : .inicio
        switch role {
        case .cashier:
            lead = "Entraste como cajero en \(store). \(use)"
            items = [Item(icon: "magnifyingglass", title: "Buscar un producto", detail: "Precio y existencias en \(store)."),
                     Item(icon: "barcode.viewfinder", title: "Escanear un código", detail: "Apunta la cámara a la caja para consultar el producto."),
                     Item(icon: "exclamationmark.triangle", title: "Ver las alertas", detail: "Lo que falta y lo que está vencido o por vencer.")]
            limitsTitle = "Lo hace el encargado"
            limits = "Recibir a los proveedores, contar, ajustar existencias y cambiar precios lo hacen el encargado o el dueño. Gastos, nómina y reportes tampoco aparecen en tu app."
            tips = ["Tu PIN es solo tuyo. Si se bloquea por intentos, el dueño lo desbloquea.", "Todo lo que ves es de \(store)."]
        case .manager:
            lead = "Entraste como encargado de \(store). \(use)"
            items = [Item(icon: "shippingbox", title: "Recibir a los proveedores", detail: "Escanea lo que llega, con lote y caducidad."),
                     Item(icon: "plusminus", title: "Contar y ajustar", detail: "Merma, dañados, vencidos y diferencias del conteo.")]
                + (hasMore ? [Item(icon: "arrow.left.arrow.right", title: "Traspasar a otra sucursal", detail: "Enviar lo que sobra y confirmar lo que llega.")] : [])
                + [Item(icon: "creditcard", title: "Pagar los gastos de \(store)", detail: "Por pagar, nómina de tu equipo y recibos.")]
            limitsTitle = "Lo hace el dueño"
            limits = "Los empleados y sus PIN, las reglas de alertas y quién recibe a los proveedores los cambia el dueño. Los gastos generales del negocio no aparecen en tu app."
            tips = ["Lo que registras entra o sale de \(store).", "Tu PIN es solo tuyo. Si se bloquea, el dueño lo desbloquea."]
        case .accountant:
            lead = "Entraste como contador de \(stores). \(use)"
            items = [Item(icon: "creditcard", title: "Registrar y revisar gastos", detail: hasMore ? "De cada sucursal y los generales del negocio." : "De \(store) y los generales del negocio."),
                     Item(icon: "arrow.trianglehead.2.clockwise", title: "Gastos recurrentes", detail: "Renta, luz, agua y nómina: montos y fechas."),
                     Item(icon: "person.2", title: "Nómina", detail: "Horas de Square por persona\(hasMore ? " y por sucursal" : "")."),
                     Item(icon: "chart.bar", title: "Reportes", detail: "Resultados y valor del inventario.")]
            limitsTitle = "No aparece en tu app"
            limits = "El inventario lo mueven el dueño y el encargado: no recibes, no ajustas ni traspasas. Empleados y PIN tampoco."
            tips = hasMore ? ["Para ver otra sucursal, \(Self.switching)"] : []
        case .owner:
            lead = "Entraste como dueño de \(stores). Todo está disponible para ti."
            items = [Item(icon: "chart.bar.xaxis", title: "Ver cómo va el negocio", detail: hasMore ? "Lo que deja cada sucursal y el negocio completo." : "Lo que vende, cuesta y deja \(store)."),
                     Item(icon: "shippingbox", title: "Mover el inventario", detail: hasMore ? "Recibir, ajustar, traspasar y el conteo general." : "Recibir, ajustar y el conteo general."),
                     Item(icon: "creditcard", title: "Gastos y nómina", detail: "Por pagar, recurrentes y generales del negocio."),
                     Item(icon: "person.2", title: "Tu equipo", detail: "Quién entra, con qué rol y en qué sucursal.")]
            limitsTitle = ""
            limits = ""
            tips = hasMore ? ["Para trabajar en otra sucursal, \(Self.switching)"] : []
        case .unknown:
            return nil
        }
        // An accountant is often a firm: its first word isn't a name.
        let words = name.split(separator: " ").map(String.init)
        let isDouble = words.count > 2 && words[0].folding(options: .diacriticInsensitive, locale: nil).lowercased() == "maria"
        let called = role == .accountant ? words.joined(separator: " ") : words.prefix(isDouble ? 2 : 1).joined(separator: " ")
        hello = called.isEmpty ? "Hola" : "Hola, \(called)"
    }

    /// "Falta configurar", for the owner; nil when the store is ready or it isn't known.
    public static func pending(_ setup: StoreSetup?, store: String) -> String? {
        guard let setup, setup.isPending else { return nil }
        let names = setup.rows(storeName: store, plan: nil, storeCount: 1).filter { !$0.isDone }.map {
            $0.title.prefix(1).lowercased() + $0.title.dropFirst()
        }
        let start = "\(PayrollEntry.shortStore(store)) tiene \(setup.countText) cosas listas."
        guard let last = names.last else { return start }
        return "\(start) Falta: \(names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " y " + last)."
    }

    private static let switching = "toca el nombre de la sucursal arriba en cualquier pestaña."
}
