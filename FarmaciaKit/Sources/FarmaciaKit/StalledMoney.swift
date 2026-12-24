import Foundation

// MARK: - Dinero detenido (Alertas)
//
// GET /inventory/aging/signals. The server's message and actions are in English, so
// the rows are built from its codes and numbers instead.

public struct StalledMoney: Decodable, Equatable, Sendable {
    public struct Signal: Decodable, Equatable, Sendable {
        let type: String
        let entityId: String
        let entityName: String
        let actionCodes: [String]?
        let days: Double?
        let units: Int?
        let cashAtRisk: Double?
    }

    public struct Item: Identifiable, Equatable, Sendable {
        public let id: String
        /// Nil for a category: there's no product to open.
        public let productId: String?
        public let name: String
        public let tag: String
        public let tone: Tone
        public let detail: String?
        public let action: String?
        public let cash: Double?
    }

    public let items: [Item]
    /// The products' money at cost; nil without products, or when the server cut the list (the sum would be short).
    public let total: Double?

    private enum CodingKeys: String, CodingKey { case signals, total }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(signals: try c.decode([Signal].self, forKey: .signals), total: try c.decode(Int.self, forKey: .total))
    }

    init(signals: [Signal], total: Int) {
        // The board's order: EN RIESGO, LENTO, then categories; the server's (severity, cash) inside each.
        // A product with both signals shows once, with the larger amount: AT_RISK's covers only its old lots.
        let cash = Dictionary(signals.compactMap { s in s.cashAtRisk.map { (s.entityId, $0) } }, uniquingKeysWith: max)
        var seen = Set<String>()
        items = ["AT_RISK", "SLOW_MOVING_EXPENSIVE", "OVERSTOCKED_CATEGORY"].flatMap { type in
            signals.filter { $0.type == type && seen.insert($0.entityId).inserted }
                .map { Self.item($0, cash: cash[$0.entityId]) }
        }
        let products = items.filter { $0.productId != nil }
        self.total = total > signals.count || products.isEmpty ? nil : products.compactMap(\.cash).reduce(0, +)
    }

    private static func item(_ s: Signal, cash: Double?) -> Item {
        let isCategory = s.type == "OVERSTOCKED_CATEGORY"
        let days = s.days.map { Int($0.rounded()) }.map { "\($0) \($0 == 1 ? "día" : "días") \(isCategory ? "en promedio" : "en anaquel")" }
        let detail = [days, s.units.map { $0 == 1 ? "1 ud" : "\($0) uds" }].compactMap { $0 }
        return Item(id: s.entityId, productId: isCategory ? nil : s.entityId, name: s.entityName,
                    tag: isCategory ? "SOBRESTOCK" : s.type == "AT_RISK" ? "EN RIESGO" : "LENTO",
                    tone: s.type == "AT_RISK" ? .critical : .caution,
                    detail: detail.isEmpty ? nil : detail.joined(separator: " · "),
                    action: actionText(s.actionCodes ?? []), cash: cash)
    }

    /// The first two things to do, e.g. "Baja el precio y deja de pedirlo". Moving it is an alternative ("o").
    private static func actionText(_ codes: [String]) -> String? {
        let known = codes.compactMap { code in actions[code].map { (code: code, text: $0) } }.prefix(2)
        guard let first = known.first else { return nil }
        let lead = first.text.prefix(1).uppercased() + first.text.dropFirst()
        guard known.count == 2, let second = known.last else { return lead }
        return "\(lead) \(second.code == "TRANSFER" ? "o" : "y") \(second.text)"
    }

    private static let actions = [
        "DISCOUNT": "baja el precio", "STOP_REORDER": "deja de pedirlo", "PRICE_REVIEW": "revisa el precio",
        "TRANSFER": "traspásalo a otra sucursal", "RENEGOTIATE_SUPPLIER": "negocia con el proveedor",
        "REVIEW_PURCHASING": "revisa cuánto pides", "REDUCE_PURCHASING": "pide menos",
        "ADJUST_ASSORTMENT": "ajusta el surtido", "REVIEW_CATEGORY": "revisa la categoría"
    ]
}
