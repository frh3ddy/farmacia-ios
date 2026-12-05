import Foundation
import Testing
@testable import FarmaciaKit

/// Editar's archive (S38 step 0): the board's 409 refusal with stock per store, and the toast.
struct ArchiveTextTests {
    let stock = [
        StoreStock(locationId: "lolita", locationName: "Farmacia Lolita", quantity: 7),
        StoreStock(locationId: "centro", locationName: "Centro", quantity: 0),
        StoreStock(locationId: "oriente", locationName: "Oriente", quantity: 26),
    ]

    let conflict = NetworkError.httpError(statusCode: 409, message: "Tiene existencias; ajústalas antes de archivar")

    @Test("given a 409 and stock in some stores, should list only the stores with stock, with units")
    func rows() {
        let refusal = ArchiveText.stockRefusal(after: conflict, stock: stock, currentLocationId: "oriente")
        #expect(refusal?.title == "Tiene existencias; ajústalas antes de archivar")
        #expect(refusal?.rows.map(\.store) == ["Farmacia Lolita", "Oriente"])
        #expect(refusal?.rows.map(\.units) == ["7 uds", "26 uds"])
    }

    @Test("given stock in other stores, the hint should name them to switch to")
    func hintOthers() {
        let refusal = ArchiveText.stockRefusal(after: conflict, stock: stock, currentLocationId: "oriente")
        #expect(refusal?.hint == "Déjalas en 0 en cada sucursal y vuelve a archivar. Para Farmacia Lolita, cambia a esa sucursal.")
    }

    @Test("given stock in two other stores, the hint should name both")
    func hintTwoOthers() {
        let refusal = ArchiveText.stockRefusal(after: conflict, stock: stock, currentLocationId: "centro")
        #expect(refusal?.hint == "Déjalas en 0 en cada sucursal y vuelve a archivar. Para Farmacia Lolita y Oriente, cambia a cada sucursal.")
    }

    @Test("given stock only here, the hint should not ask to switch stores")
    func hintHereOnly() {
        let one = [StoreStock(locationId: "oriente", locationName: "Oriente", quantity: 1)]
        let refusal = ArchiveText.stockRefusal(after: conflict, stock: one, currentLocationId: "oriente")
        #expect(refusal?.hint == "Déjalas en 0 en cada sucursal y vuelve a archivar.")
        #expect(refusal?.rows.map(\.units) == ["1 ud"])
    }

    @Test("given another refusal (not 409), or a 409 with no stock anywhere (already archived), should not be the stock refusal",
          arguments: [(NetworkError.httpError(statusCode: 400, message: "x"), 5),
                      (NetworkError.serverError(message: "No se pudo guardar en Square; no se cambió nada"), 5),
                      (NetworkError.networkUnavailable, 5),
                      (NetworkError.httpError(statusCode: 409, message: "Ya está archivado"), 0)])
    func notStock(error: NetworkError, quantity: Int) {
        let rows = [StoreStock(locationId: "a", locationName: "A", quantity: quantity)]
        #expect(ArchiveText.stockRefusal(after: error, stock: rows, currentLocationId: "a") == nil)
    }

    @Test("given a product name, the toast should say it's archived and where to undo it")
    func toast() {
        #expect(ArchiveText.toast(name: "Gasa 10x10 c/10")
                == "«Gasa 10x10 c/10» archivado · Puedes desarchivarlo en Productos › Archivados")
    }

    @Test("given a product name, the confirm should say what archiving does")
    func confirm() {
        #expect(ArchiveText.confirm(name: "Gasa")
                == "«Gasa» sale de la lista, la búsqueda, el escaneo y Square en todas las sucursales. Su historial se queda.")
    }
}
