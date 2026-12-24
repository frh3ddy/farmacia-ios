import Foundation

// MARK: - Receiving Plan
//
// "Quién recibe a los proveedores": one choice for every store. GET and PUT
// /inventory/receiving-plan; the server changes them all together, or none.

/// A store's part. `receivingLocationId` nil: it buys for itself.
public struct StoreReceiving: Decodable, Equatable, Sendable {
    public let locationId: String
    public let name: String
    public let receivingLocationId: String?
}

/// Every active store, by name, whether or not the owner is assigned to it.
public struct StoresReceiving: Decodable, Sendable {
    public let stores: [StoreReceiving]
}

public enum ReceivingPlan: Hashable, Sendable, Encodable {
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

    private enum CodingKeys: String, CodingKey { case receivingLocationId }

    /// The PUT's body. Null is a choice here, so it's sent, never left out.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .each: try container.encodeNil(forKey: .receivingLocationId)
        case .through(let id): try container.encode(id, forKey: .receivingLocationId)
        }
    }

    public static func options(_ stores: [StoreReceiving]) -> [ReceivingPlan] {
        [.each] + (stores.count > 1 ? stores.map { .through($0.locationId) } : [])
    }

    public func title(_ stores: [StoreReceiving]) -> String {
        guard case .through(let id) = self else { return "Cada sucursal compra lo suyo" }
        let name = stores.first { $0.locationId == id }?.name ?? "Otra sucursal"
        return "\(name) recibe para \(stores.count > 2 ? "todas" : "las dos")"
    }

    public func how(_ stores: [StoreReceiving]) -> String {
        guard case .through(let id) = self else {
            return stores.count > 1 ? "Cada una pide al proveedor lo que le falta. Lo que a una le sobra se sugiere en Para traspasar."
                : "La sucursal pide al proveedor lo que le falta."
        }
        let receiver = stores.first { $0.locationId == id }?.name ?? "Esta sucursal"
        let others = stores.filter { $0.locationId != id }
        let other = others.count == 1 ? others[0].name : "las demás"
        return "\(receiver) pide también lo que le falta a \(other), y se lo envía. En \(other), Por pedir dice «\(receiver) envía · pide», no se pide al proveedor."
    }
}
