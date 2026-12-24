import Foundation
import Testing
@testable import FarmaciaKit

/// GET /store-setup/checklist, the owner's "Configurar {sucursal}".
@Suite("What's left to set up a store")
struct StoreSetupTests {
    private func setup(missing: [String] = [], rules: Int = 5, endedAt: String? = "2026-11-08T18:00:00Z", reviewed: Bool = false) throws -> StoreSetup {
        let people = missing.map { #"{"id":"\#($0)","name":"\#($0)"}"# }.joined(separator: ",")
        let flags = [missing.isEmpty, rules > 0, endedAt != nil, reviewed]
        let json = """
            {"locationId":"o","done":\(flags.filter { $0 }.count),"total":4,"items":[
            {"key":"EMPLOYEE_PINS","done":\(flags[0]),"missingPin":[\(people)]},
            {"key":"RECURRING_EXPENSES","done":\(flags[1]),"activeRules":\(rules)},
            {"key":"STOCK_COUNT","done":\(flags[2]),"endedAt":\(endedAt.map { "\"\($0)\"" } ?? "null")},
            {"key":"RECEIVING","done":\(flags[3]),"reviewed":\(reviewed ? #"{"at":"2026-12-24T18:00:00Z","by":{"id":"f","name":"Fredy"}}"# : "null")},
            {"key":"SOMETHING_NEW","done":true}]}
            """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(StoreSetup.self, from: Data(json.utf8))
    }

    private func rows(_ setup: StoreSetup, plan: String? = "Cada sucursal compra lo suyo") -> [StoreSetup.Row] {
        setup.rows(storeName: "Oriente", plan: plan, storeCount: 2, now: Date(timeIntervalSince1970: 1_798_135_200))
    }

    @Test("given the board's store, should say what's done and what's missing, and skip an item it doesn't know")
    func board() throws {
        let setup = try setup(missing: ["Karla Ruiz"])
        #expect(setup.isPending && setup.countText == "2 de 4")
        #expect(setup.lead(storeName: "Oriente") == "2 de 4 listos. Cuando estén los cuatro, esta lista deja de aparecer en Inicio.")
        #expect(setup.listTitle == "Faltan 2")
        let rows = rows(setup)
        #expect(rows.map(\.title) == ["Empleados con PIN", "Gastos recurrentes", "Conteo general", "Quién recibe a los proveedores"])
        #expect(rows.map(\.isDone) == [false, true, true, false])
        #expect(rows.map(\.action) == ["Poner PIN", "Ver", nil, "Revisar"])
        #expect(rows[0].detail == "Karla Ruiz no tiene PIN: no puede entrar.")
        #expect(rows[1].detail == "5 activos.")
        #expect(rows[2].detail == "Terminado el 8 nov.")
        #expect(rows[3].detail == "Cada sucursal compra lo suyo · falta confirmar.")
        #expect(rows[3].why == "Ya funciona así. Confírmalo o cámbialo: vale para todas las sucursales.")
    }

    @Test("given everything done, should say the list leaves Inicio")
    func allDone() throws {
        let setup = try setup(reviewed: true)
        #expect(!setup.isPending && setup.listTitle == "Todo listo")
        #expect(setup.lead(storeName: "Oriente") == "Oriente está lista. Esta lista ya no aparece en Inicio.")
        #expect(rows(setup)[0].detail == "Todos los que entran a Oriente tienen PIN.")
        #expect(rows(setup)[3].detail == "Cada sucursal compra lo suyo · revisado por Fredy, 24 dic.")
        #expect(rows(setup)[3].action == "Cambiar")
    }

    @Test("given a new store, should say where to start")
    func nothingDone() throws {
        let setup = try setup(missing: ["Ana", "Beto", "Caro", "Dani"], rules: 0, endedAt: nil)
        let rows = rows(setup, plan: nil)
        #expect(setup.listTitle == "Faltan 4")
        #expect(rows[0].detail == "Ana, Beto y 2 más no tienen PIN: no pueden entrar.")
        #expect(rows[1].detail == "Aún no hay gastos de Oriente." && rows[1].action == "Agregar")
        #expect(rows[2].detail == "Aún no se hace en Oriente." && rows[2].action == "Empezar")
        #expect(rows[3].detail == "Falta confirmar.")
    }

    @Test("given two people without a PIN, should name both")
    func twoPeople() throws {
        #expect(rows(try setup(missing: ["Ana", "Beto"]))[0].detail == "Ana y Beto no tienen PIN: no pueden entrar.")
    }

    @Test("given one item left, should say it in singular")
    func oneLeft() throws {
        #expect(try setup().listTitle == "Falta 1")
    }
}

/// Who receives from the suppliers: one choice for every store (/inventory/receiving-plan).
@Suite("Who receives from the suppliers")
struct ReceivingPlanTests {
    private func stores(_ rows: [(String, String, String?)]) throws -> [StoreReceiving] {
        let json = rows.map { #"{"locationId":"\#($0)","name":"\#($1)","receivingLocationId":\#($2.map { "\"\($0)\"" } ?? "null")}"# }.joined(separator: ",")
        return try JSONDecoder().decode(StoresReceiving.self, from: Data(#"{"stores":[\#(json)]}"#.utf8)).stores
    }

    @Test("reads the plan the stores have now; nil when they don't follow one")
    func reads() throws {
        #expect(ReceivingPlan(try stores([("o", "Oriente", nil), ("l", "Lolita", nil)])) == .each)
        #expect(ReceivingPlan(try stores([("o", "Oriente", nil), ("l", "Lolita", "o")])) == .through("o"))
        #expect(ReceivingPlan(try stores([("o", "Oriente", nil), ("l", "Lolita", "o"), ("n", "Norte", nil)])) == nil)
    }

    @Test("sends the receiving store, or an explicit null: the server refuses a missing field")
    func body() throws {
        func json(_ plan: ReceivingPlan) throws -> String { String(decoding: try JSONEncoder().encode(plan), as: UTF8.self) }
        #expect(try json(.each) == #"{"receivingLocationId":null}"#)
        #expect(try json(.through("o")) == #"{"receivingLocationId":"o"}"#)
    }

    @Test("names each option for the stores there are")
    func titles() throws {
        let two = try stores([("l", "Lolita", nil), ("o", "Oriente", nil)])
        #expect(ReceivingPlan.options(two) == [.each, .through("l"), .through("o")])
        #expect(ReceivingPlan.options([two[0]]) == [.each])
        #expect(ReceivingPlan.through("o").title(two) == "Oriente recibe para las dos")
        #expect(ReceivingPlan.through("o").title(try stores([("l", "Lolita", nil), ("n", "Norte", nil), ("o", "Oriente", nil)])) == "Oriente recibe para todas")
        #expect(ReceivingPlan.through("o").how(two)
            == "Oriente pide también lo que le falta a Lolita, y se lo envía. En Lolita, Por pedir dice «Oriente envía · pide», no se pide al proveedor.")
    }
}
