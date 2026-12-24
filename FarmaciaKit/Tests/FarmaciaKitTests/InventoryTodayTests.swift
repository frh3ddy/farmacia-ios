import Foundation
import Testing
@testable import FarmaciaKit

/// Board `Inventario`: the tab's Hoy card and Pendiente rows.
@Suite("Inventario: Hoy y Pendiente")
struct InventoryTodayTests {
    private let zone = TimeZone(identifier: "America/Mexico_City")!
    private let now = Date(timeIntervalSince1970: 1_798_138_800) // 2026-12-24 13:00 there

    private func entry(_ id: String, _ kind: Movement.Kind, _ quantity: Int, hoursAgo: Double = 1, cost: String? = nil,
                       person: String = "Dolores") -> StoreMovements.Entry {
        .init(id: id, productId: "p\(id)", productName: "Producto", kind: kind, quantity: quantity,
              date: now.addingTimeInterval(-hoursAgo * 3600), person: person, totalCost: cost)
    }

    private func today(_ entries: [StoreMovements.Entry]) -> InventoryToday? {
        InventoryToday(StoreMovements.rows(entries, timeZone: zone), now: now, timeZone: zone)
    }

    @Test("Entraron adds receivings and received transfers")
    func arrived() throws {
        let day = try #require(today([
            entry("1", .receiving, 12, cost: "456.00"),
            entry("2", .receiving, 25, hoursAgo: 3, cost: "1857.86", person: "Fredy"),
            entry("3", .adjustment(.transferIn), 5),
            entry("4", .adjustment(.transferOut), -9),
        ]))
        #expect(day.inText == "+42 uds")
        #expect(day.inNote == "2 recepciones · $2,313.86 · 1 traspaso")
    }

    @Test("A receiving without its cost leaves the total out")
    func missingCost() throws {
        let day = try #require(today([entry("1", .receiving, 12, cost: "456.00"), entry("2", .receiving, 1, hoursAgo: 3)]))
        #expect(day.inNote == "2 recepciones")
    }

    @Test("Mermas y ajustes counts losses, counts and adjustments, not boxes opened, sales or Conteo inicial")
    func lost() throws {
        let day = try #require(today([
            entry("1", .adjustment(.expired), -2, cost: "21.70"),
            entry("2", .adjustment(.countCorrection), -3),
            entry("3", .adjustment(.found), 1),
            entry("4", .adjustment(.breakBulkOut), -1, cost: "50"),
            entry("5", .adjustment(.breakBulkIn), 20),
            entry("6", .adjustment(.autoSaleCover), 4),
            entry("7", .adjustment(.openingCount), 40),
        ]))
        #expect(day.outText == "−4 uds")
        #expect(day.lossNote == "$21.70 de merma")
        #expect(day.inText == "0 uds")
        #expect(day.inNote == "Nada todavía")
    }

    @Test("A single unit, and a day without losses")
    func singular() throws {
        let day = try #require(today([entry("1", .adjustment(.found), 1)]))
        #expect(day.outText == "+1 ud")
        #expect(day.lossNote == nil)
    }

    @Test("Yesterday isn't today, and a day with nothing has no card")
    func empty() {
        #expect(today([]) == nil)
        #expect(today([entry("1", .receiving, 12, hoursAgo: 14)]) == nil)
        #expect(today([entry("1", .adjustment(.breakBulkOut), -1)]) == nil)
    }

    @Test("A shipment on its way says what it brings and when it left")
    func shipment() {
        #expect(PendingInventory.shipmentText(products: 6, shippedAt: now.addingTimeInterval(-86_400), now: now, timeZone: zone)
                == "6 productos · salió ayer · confirma lo que llegó")
        #expect(PendingInventory.shipmentText(products: 1, shippedAt: nil, now: now, timeZone: zone)
                == "1 producto · confirma lo que llegó")
    }

    @Test("Conteo inicial: the owner always, a manager only while it's open")
    func count() {
        #expect(PendingInventory.countText(counted: nil, isOwner: true) == "Corrige existencias sin afectar la utilidad")
        #expect(PendingInventory.countText(counted: nil, isOwner: false) == nil)
        #expect(PendingInventory.countText(counted: 120, isOwner: false) == "120 productos contados")
        #expect(PendingInventory.countText(counted: 1, isOwner: true) == "1 producto contado")
    }
}
