import Testing
@testable import FarmaciaKit

struct StoreSwitcherTests {
    let oriente = StoreSwitcher.Location(id: "loc-oriente", name: "Oriente", role: .owner)
    let lolita = StoreSwitcher.Location(id: "loc-lolita", name: "Farmacia Lolita", role: .manager)

    @Test("given two stores, should mark the current one selected and give each its own role label, in the server's order")
    func twoStores() {
        let rows = StoreSwitcher.rows(locations: [oriente, lolita], currentId: "loc-lolita")
        #expect(rows.map(\.id) == ["loc-oriente", "loc-lolita"])
        #expect(rows.map(\.name) == ["Oriente", "Farmacia Lolita"])
        #expect(rows.map(\.roleLabel) == ["Dueño", "Encargado"])
        #expect(rows.map(\.isSelected) == [false, true])
    }

    @Test("given no store matches the session, should select none")
    func noneSelected() {
        let rows = StoreSwitcher.rows(locations: [oriente, lolita], currentId: nil)
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { !$0.isSelected })
    }

    @Test("given two or more stores, footer should say the whole app switches")
    func footerMany() {
        #expect(StoreSwitcher.footer(locations: [oriente, lolita], currentName: "Oriente")
            == "Toda la app cambia a la sucursal que elijas: listas, alertas y movimientos.")
    }

    @Test("given one store, footer should name it and say the owner gives access")
    func footerOne() {
        #expect(StoreSwitcher.footer(locations: [lolita], currentName: "Farmacia Lolita")
            == "Solo tienes acceso a Farmacia Lolita. El dueño da acceso a otras sucursales.")
    }

    @Test("given a store name, the button's accessibility label should name it and say it switches")
    func accessibilityLabel() {
        #expect(StoreSwitcher.accessibilityLabel(currentName: "Oriente") == "Sucursal: Oriente. Cambiar de sucursal")
    }
}
