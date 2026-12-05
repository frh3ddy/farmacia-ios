import Foundation

// MARK: - Archive text (S38 #21, Editar producto)
//
// Board: farmacia-design boards/Editar.dc.html (archive confirm and refusal) and
// Productos.dc.html (the toast). POST /products/:id/archive answers 409 while any
// store has stock; the 409 has no code, so the refusal is told apart by status plus
// GET /products/:id/stock, never by the message.

public enum ArchiveText {
    public struct StockRefusal: Equatable, Sendable {
        public struct Row: Equatable, Sendable {
            public let store: String
            public let units: String
        }

        public let title: String
        public let rows: [Row]
        public let hint: String
    }

    /// The board's refusal: the stores with stock and how to clear them. Nil for any other
    /// failure (also a 409 "Ya está archivado", which leaves no stock), shown as the API's Spanish.
    public static func stockRefusal(after error: Error, stock: [StoreStock], currentLocationId: String?) -> StockRefusal? {
        let stocked = stock.filter { $0.quantity > 0 }
        guard case .httpError(409, _) = error as? NetworkError, !stocked.isEmpty else { return nil }
        let others = stocked.filter { $0.locationId != currentLocationId }.map(\.locationName)
        var hint = "Déjalas en 0 en cada sucursal y vuelve a archivar."
        if !others.isEmpty {
            let names = others.count == 1 ? others[0] : others.dropLast().joined(separator: ", ") + " y " + others.last!
            hint += " Para \(names), cambia a \(others.count == 1 ? "esa" : "cada") sucursal."
        }
        return StockRefusal(
            title: "Tiene existencias; ajústalas antes de archivar",
            rows: stocked.map { .init(store: $0.locationName, units: $0.quantity == 1 ? "1 ud" : "\($0.quantity) uds") },
            hint: hint
        )
    }

    public static func confirm(name: String) -> String {
        "«\(name)» sale de la lista, la búsqueda, el escaneo y Square en todas las sucursales. Su historial se queda."
    }

    public static func toast(name: String) -> String {
        "«\(name)» archivado · Puedes desarchivarlo en Productos › Archivados"
    }
}
