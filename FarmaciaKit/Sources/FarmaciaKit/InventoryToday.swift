import Foundation

/// The Inventario tab's "Hoy" card (board `Inventario`). Nil on a day with nothing to show in it.
public struct InventoryToday: Equatable, Sendable {
    public let inText: String
    /// "2 recepciones · $2,313.86 · 1 traspaso".
    public let inNote: String
    /// Losses, counts and adjustments, net.
    public let outText: String
    /// "$21.70 de merma"; nil when nothing was lost.
    public let lossNote: String?

    public init?(_ rows: [StoreMovements.Row], now: Date = Date(), timeZone: TimeZone = .current) {
        let start = StoreMovements.Period.today.start(now: now, timeZone: timeZone)
        let today = rows.filter { $0.entries[0].date >= start }
        let receivings = today.filter { $0.kind == .receivings }
        let transfers = today.filter { $0.kind == .transfers && $0.quantity > 0 }
        let other = today.filter { row in
            switch row.entries[0].kind {
            // Boxes opened move pieces between products, a sale's cover isn't anyone's work, and Conteo inicial fixes the migration.
            case .adjustment(.breakBulkOut), .adjustment(.breakBulkIn), .adjustment(.autoSaleCover), .adjustment(.openingCount): return false
            default: return row.kind != .receivings && row.kind != .transfers
            }
        }
        let arrived = receivings + transfers
        guard !arrived.isEmpty || !other.isEmpty else { return nil }

        inText = Self.units(arrived.reduce(0) { $0 + $1.quantity })
        let notes = [
            receivings.isEmpty ? nil : Self.count(receivings.count, "recepción", "recepciones"),
            Self.cost(receivings),
            transfers.isEmpty ? nil : Self.count(transfers.count, "traspaso", "traspasos"),
        ].compactMap { $0 }
        inNote = notes.isEmpty ? "Nada todavía" : notes.joined(separator: " · ")
        outText = Self.units(other.reduce(0) { $0 + $1.quantity })
        lossNote = Self.cost(other.filter { $0.kind == .losses }).map { "\($0) de merma" }
    }

    /// Nil when one has no cost: a part would read as the whole.
    private static func cost(_ rows: [StoreMovements.Row]) -> String? {
        let entries = rows.flatMap(\.entries)
        let costs = entries.compactMap { $0.totalCost.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } }
        let total = abs(costs.reduce(0, +))
        return costs.count == entries.count && total != 0 ? ReportFormat.currency("\(total)") : nil
    }

    private static func units(_ quantity: Int) -> String {
        "\(quantity > 0 ? "+" : quantity < 0 ? "−" : "")\(count(abs(quantity), "ud", "uds"))"
    }

    private static func count(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }
}

/// The tab's "Pendiente" rows: only what someone has to do.
public enum PendingInventory {
    public static func shipmentText(products: Int, shippedAt: Date?, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        [products == 1 ? "1 producto" : "\(products) productos",
         shippedAt.map { "salió \(DisplayDate.relative($0, now: now, timeZone: timeZone))" },
         "confirma lo que llegó"].compactMap { $0 }.joined(separator: " · ")
    }

    /// Conteo inicial's row; `counted` is nil when none is open. Only the owner opens one.
    public static func countText(counted: Int?, isOwner: Bool) -> String? {
        guard let counted else { return isOwner ? "Corrige existencias sin afectar la utilidad" : nil }
        return counted == 1 ? "1 producto contado" : "\(counted) productos contados"
    }
}
