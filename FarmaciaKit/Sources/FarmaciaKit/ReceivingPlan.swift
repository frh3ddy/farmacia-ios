import Foundation

// MARK: - Receiving Plan
//
// "Quién recibe a los proveedores": one choice for the whole business, but the server keeps it on
// each store (`receivingLocationId`, null: it buys for itself) and saves one store per request.

/// A store's part, as read from and sent to /inventory/stock-alert-settings.
public struct StoreReceiving: Codable, Equatable, Sendable {
    public let locationId: String
    public let receivingLocationId: String?

    public init(locationId: String, receivingLocationId: String?) {
        self.locationId = locationId
        self.receivingLocationId = receivingLocationId
    }

    /// Null is a value here ("buys for itself"); left out, the server would keep the old one.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(locationId, forKey: .locationId)
        try container.encode(receivingLocationId, forKey: .receivingLocationId)
    }
}

public enum ReceivingPlan: Hashable, Sendable {
    /// Each store buys for itself.
    case each
    /// This store orders and receives for all.
    case through(String)

    /// Nil when the stores don't follow one plan (three or more, set up apart).
    public init?(_ stores: [StoreReceiving]) {
        let receivers = Set(stores.compactMap(\.receivingLocationId))
        guard let receiver = receivers.first else { self = .each; return }
        guard receivers.count == 1, stores.allSatisfy({ $0.locationId == receiver || $0.receivingLocationId == receiver }) else { return nil }
        self = .through(receiver)
    }

    public static func options(storeIds: [String]) -> [ReceivingPlan] {
        [.each] + (storeIds.count > 1 ? storeIds.map { .through($0) } : [])
    }

    /// In the order the server takes them: it refuses chains, so the new receiver first stops buying
    /// through another, and the old one changes last, once nobody buys through it. Empty: only confirm.
    public func changes(from stores: [StoreReceiving]) -> [StoreReceiving] {
        let buying = stores.filter { $0.receivingLocationId != nil }
        guard case .through(let receiver) = self else {
            return buying.map { StoreReceiving(locationId: $0.locationId, receivingLocationId: nil) }
        }
        let clear = buying.filter { $0.locationId == receiver }.map { StoreReceiving(locationId: $0.locationId, receivingLocationId: nil) }
        let own = stores.filter { $0.receivingLocationId == nil }
        return clear + (buying + own)
            .filter { $0.locationId != receiver && $0.receivingLocationId != receiver }
            .map { StoreReceiving(locationId: $0.locationId, receivingLocationId: receiver) }
    }

    /// `names`: every store's, by id.
    public func title(names: [String: String]) -> String {
        guard case .through(let id) = self else { return "Cada sucursal compra lo suyo" }
        return "\(names[id] ?? "Otra sucursal") recibe para \(names.count > 2 ? "todas" : "las dos")"
    }

    public func how(names: [String: String]) -> String {
        guard case .through(let id) = self else {
            return names.count > 1 ? "Cada una pide al proveedor lo que le falta. Lo que a una le sobra se sugiere en Para traspasar."
                : "La sucursal pide al proveedor lo que le falta."
        }
        let receiver = names[id] ?? "Esta sucursal"
        let others = names.filter { $0.key != id }.values.sorted()
        let other = others.count == 1 ? others[0] : "las demás"
        return "\(receiver) pide también lo que le falta a \(other), y se lo envía. En \(other), Por pedir dice «\(receiver) envía · pide», no se pide al proveedor."
    }
}
