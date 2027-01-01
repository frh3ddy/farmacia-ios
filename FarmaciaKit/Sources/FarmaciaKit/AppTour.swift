import Foundation

// MARK: - App tour
//
// What the app does, shown before this phone is activated. Everything in it is made up: no request, no store.

public enum AppTour {
    public struct Row: Equatable, Sendable {
        public let title: String
        public let detail: String
        public var value: String?
        public var badge: String?
        public var tone: Tone = .neutral
    }

    public struct Page: Equatable, Sendable {
        public let title: String
        public let lead: String
        public let cardTitle: String
        public let rows: [Row]
    }

    /// `now` only moves the sample lots, so they never look expired.
    public static func pages(now: Date = Date(), timeZone: TimeZone = .current) -> [Page] {
        func expires(in months: Int) -> String {
            Expiry.line(firstOfMonth(months, after: now, timeZone), now: now, timeZone: timeZone)
        }
        return [
            Page(title: "Tu farmacia, al día",
                 lead: "Ventas, ganancia y gastos de cada sucursal, aunque no estés en el mostrador.",
                 cardTitle: "Hoy en tu sucursal",
                 rows: [Row(title: "Ventas", detail: "42 tickets", value: "$8,450"),
                        Row(title: "Ganancia", detail: "31% de la venta", value: "$2,620"),
                        Row(title: "Gastos", detail: "Recibo de luz", value: "$900")]),
            Page(title: "Encuentra cualquier producto",
                 lead: "Búscalo por nombre o escanea su código para ver precio y existencias.",
                 cardTitle: "Productos",
                 rows: [Row(title: "Paracetamol 500 mg", detail: "20 tabletas · 38 piezas", value: "$35"),
                        Row(title: "Loratadina 10 mg", detail: "10 tabletas · 3 piezas", value: "$48", badge: "Por pedir", tone: .caution),
                        Row(title: "Suero oral", detail: "Frasco de 625 ml", value: "$28", badge: "Agotado", tone: .critical)]),
            Page(title: "Véndelo antes de que venza",
                 lead: "La app te avisa con tiempo y te sugiere cuándo dar descuento.",
                 cardTitle: "Por vencer",
                 rows: [Row(title: "Amoxicilina 500 mg", detail: "\(expires(in: 1)) · 6 piezas", badge: "Última oportunidad", tone: .caution),
                        Row(title: "Ibuprofeno 400 mg", detail: "\(expires(in: 2)) · 14 piezas", badge: "Vender pronto", tone: .caution)]),
            Page(title: "Recibe, cuenta y traspasa",
                 lead: "Escanea lo que llega, con lote y caducidad, y envía lo que sobra a otra sucursal.",
                 cardTitle: "Inventario",
                 rows: [Row(title: "Recepción del proveedor", detail: "5 productos · 24 piezas", badge: "Recibido", tone: .positive),
                        Row(title: "Traspaso a otra sucursal", detail: "2 productos · 8 piezas", badge: "En camino", tone: .info),
                        Row(title: "Conteo del estante", detail: "Faltan 2 piezas", badge: "Por ajustar", tone: .caution)]),
        ]
    }

    /// Lots are saved as the 1st of their month, UTC.
    private static func firstOfMonth(_ months: Int, after now: Date, _ timeZone: TimeZone) -> Date {
        var local = Calendar(identifier: .gregorian), stored = local
        local.timeZone = timeZone
        stored.timeZone = TimeZone(identifier: "UTC")!
        var day = local.dateComponents([.year, .month], from: now)
        day.month! += months
        day.day = 1
        return stored.date(from: day) ?? now
    }
}
