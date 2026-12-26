import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Welcome: what each role sees the first time")
struct WelcomeTests {
    private func welcome(_ role: StaffRole, _ name: String = "Karla Ruiz", store: String = "Farmacia Oriente", stores: Int = 2) -> Welcome? {
        Welcome(role: role, name: name, store: store, storeCount: stores)
    }

    @Test("A cashier looks up products and alerts at the store, and starts in Productos")
    func cashier() throws {
        let w = try #require(welcome(.cashier))
        #expect(w.hello == "Hola, Karla")
        #expect(w.lead == "Entraste como cajero en Oriente. Esto es lo que vas a usar.")
        #expect(w.items.map(\.title) == ["Buscar un producto", "Escanear un código", "Ver las alertas"])
        #expect(w.firstTab == .productos)
        #expect(w.tips.first == "Tu PIN es solo tuyo. Si se bloquea por intentos, el dueño lo desbloquea.")
    }

    @Test("A manager is not told about Empleados, which is the owner's")
    func manager() throws {
        let w = try #require(welcome(.manager, "Maria Dolores Santos"))
        #expect(w.hello == "Hola, Maria Dolores")
        #expect(w.items.map(\.title) == ["Recibir a los proveedores", "Contar y ajustar", "Traspasar a otra sucursal", "Pagar los gastos de Oriente"])
        #expect(w.limits.contains("empleados"))
        #expect(w.firstTab == .inicio)
    }

    @Test("An accountant goes by the whole name, and isn't promised Recepciones")
    func accountant() throws {
        let w = try #require(welcome(.accountant, "Despacho Fiscal Ramos"))
        #expect(w.hello == "Hola, Despacho Fiscal Ramos")
        #expect(w.lead == "Entraste como contador de las dos sucursales. Esto es lo que vas a usar.")
        #expect(!w.items.contains { $0.detail.lowercased().contains("recepciones") })
        #expect(w.tips == ["Para ver otra sucursal, toca el nombre de la sucursal arriba en cualquier pestaña."])
    }

    @Test("An owner can do everything; with one store there is nowhere to switch to")
    func owner() throws {
        #expect(try #require(welcome(.owner, "Fredy")).lead == "Entraste como dueño de las dos sucursales. Todo está disponible para ti.")
        #expect(try #require(welcome(.owner, stores: 3)).lead.contains("de las 3 sucursales"))
        let one = try #require(welcome(.owner, stores: 1))
        #expect(one.lead == "Entraste como dueño de Oriente. Todo está disponible para ti.")
        #expect(one.tips.isEmpty && one.limits.isEmpty)
    }

    @Test("Someone with access to one store can still transfer from it, as Inventario offers")
    func transfers() throws {
        #expect(try #require(welcome(.manager, stores: 1)).items.contains { $0.title == "Traspasar a otra sucursal" })
        #expect(try #require(welcome(.owner, stores: 1)).items.contains { $0.detail.contains("traspasar") })
    }

    @Test("A role this version doesn't know gets no welcome; an empty name, no name")
    func unknown() throws {
        #expect(welcome(.unknown) == nil)
        #expect(try #require(welcome(.cashier, " ")).hello == "Hola")
    }

    @Test("What the store still needs, in one sentence; nothing once it's ready")
    func setup() throws {
        func setup(_ done: Int, _ keys: [(String, Bool)]) throws -> StoreSetup {
            let items = keys.map { #"{"key":"\#($0.0)","done":\#($0.1)}"# }.joined(separator: ",")
            return try JSONDecoder().decode(StoreSetup.self, from: Data(#"{"done":\#(done),"total":\#(keys.count),"items":[\#(items)]}"#.utf8))
        }
        let half = try setup(2, [("EMPLOYEE_PINS", false), ("RECURRING_EXPENSES", true), ("STOCK_COUNT", true), ("RECEIVING", false)])
        #expect(Welcome.pending(half, store: "Farmacia Oriente") == "Oriente tiene 2 de 4 cosas listas. Falta: empleados con PIN y quién recibe a los proveedores.")
        let one = try setup(0, [("STOCK_COUNT", false)])
        #expect(Welcome.pending(one, store: "Oriente") == "Oriente tiene 0 de 1 cosas listas. Falta: conteo general.")
        #expect(Welcome.pending(try setup(1, [("STOCK_COUNT", true)]), store: "Oriente") == nil)
        #expect(Welcome.pending(nil, store: "Oriente") == nil)
    }
}
