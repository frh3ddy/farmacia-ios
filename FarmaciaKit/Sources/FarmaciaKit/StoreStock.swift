import Foundation

// MARK: - Store Stock
//
// One product's stock at every open store (GET /products/:id/stock): the app's
// own batches, quantities only. Fetched when a product or receiving opens,
// never delta-synced. An empty list (a product that doesn't track stock, or a
// failed/offline fetch) shows nothing.

public struct StoreStock: Decodable, Equatable, Identifiable, Sendable {
    public let locationId: String
    public let locationName: String
    public let quantity: Int
    /// The unexpired boxes behind a suelto at that store; nil for any other product and from an old server.
    public let boxesAvailable: Int?

    public var id: String { locationId }
    /// "Sin piezas · 5 cajas" (`StockLevel.boxesText`).
    public var boxesText: String? { StockLevel(quantity: quantity, alert: nil, boxes: boxesAvailable).boxesText }

    public init(locationId: String, locationName: String, quantity: Int, boxesAvailable: Int? = nil) {
        self.locationId = locationId
        self.locationName = locationName
        self.quantity = quantity
        self.boxesAvailable = boxesAvailable
    }

    /// Whether other stores' stock is worth fetching (and a skeleton worth showing):
    /// not for products that don't track stock, nor ones sold at a single store.
    public static func isExpected(tracksInventory: Bool?, soldOnlyAtLocationId: String?) -> Bool {
        tracksInventory != false && soldOnlyAtLocationId == nil
    }

    /// Rows in the loading card: one per other store the employee knows of
    /// (the real list may differ slightly), at least one.
    public static func placeholderRows(knownLocations: Int) -> Int {
        max(1, knownLocations - 1)
    }

    /// Product detail lists the other stores; this one already has its own stock line.
    public static func others(_ stores: [StoreStock], currentLocationId: String?) -> [StoreStock] {
        stores.filter { $0.locationId != currentLocationId }
    }

    /// Out of stock here: the stores that have it are where to ask for a transfer.
    public func standsOut(hereQuantity: Int) -> Bool {
        hereQuantity <= 0 && quantity > 0
    }

    /// This store's fresh quantity — where receiving's "antes → después" starts.
    public static func here(_ stores: [StoreStock], currentLocationId: String?) -> Int? {
        stores.first { $0.locationId == currentLocationId }?.quantity
    }

    /// The receiving store's stock in Traspasar. `stores` nil: loading; without that store (failed, offline): not known,
    /// which isn't the same as 0.
    public static func receivingText(_ stores: [StoreStock]?, locationId: String) -> String {
        guard let stores else { return "Cargando…" }
        return here(stores, currentLocationId: locationId).map(Units.text) ?? "Sin dato"
    }

    /// One line of receiving's stock card.
    public struct Row: Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let quantity: Int
        public let isCurrent: Bool
        public let boxesText: String?

        /// "26 uds", or "26 → 31 uds" on this store's row while units are being received (Recibir board).
        public func unitsText(adding units: Int?) -> String {
            guard isCurrent, let units, units > 0 else { return Units.text(quantity) }
            return Units.change(from: quantity, to: quantity + units)
        }
    }
    /// Receiving's stock card (Recibir board): this store first, then the others in order.
    public static func rows(_ stores: [StoreStock], currentLocationId: String?) -> [Row] {
        let here = stores.filter { $0.locationId == currentLocationId }
        return (here + others(stores, currentLocationId: currentLocationId))
            .map { Row(id: $0.locationId, name: $0.locationName, quantity: $0.quantity, isCurrent: $0.locationId == currentLocationId,
                       boxesText: $0.boxesText) }
    }
}
public struct StoreStockResponse: Decodable, Sendable {
    public let data: [StoreStock]
}
