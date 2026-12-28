import Foundation

// MARK: - Dinero detenido (Alertas)
//
// GET /inventory/aging/stalled: stock on hand, not paused, with no sale in 90 days or more, or none on record.
// The totals are the server's, over every product; each group brings its first rows and the rest by page.

public struct StalledMoney: Decodable, Equatable, Sendable {
    /// Hardest first.
    public enum GroupCode: String, CaseIterable, Sendable {
        case over180 = "OVER_180", days90to179 = "DAYS_90_179", noSale = "NO_SALE"
    }

    public struct Item: Decodable, Identifiable, Equatable, Sendable {
        private let productId: String
        public let name: String
        let units: Int
        public let cash: Decimal
        let daysWithoutSale: Int?
        let actionCodes: [String]

        public var id: String { productId }

        private enum CodingKeys: String, CodingKey { case productId, name, units, cash, daysWithoutSale, actionCodes }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            productId = try c.decode(String.self, forKey: .productId)
            name = try c.decode(String.self, forKey: .name)
            units = try c.decode(Int.self, forKey: .units)
            cash = try c.decodeMoney(forKey: .cash)
            daysWithoutSale = try c.decodeIfPresent(Int.self, forKey: .daysWithoutSale)
            actionCodes = try c.decodeIfPresent([String].self, forKey: .actionCodes) ?? []
        }

        /// No receiving date without a sale: the opening stock's isn't when it arrived.
        public var detail: String {
            [daysWithoutSale.map { "\($0) días sin venta" }, units == 1 ? "1 ud" : "\(units) uds"].compactMap { $0 }.joined(separator: " · ")
        }

        /// The first two things to do, e.g. "Baja el precio y deja de pedirlo". Moving it is an alternative ("o").
        public var action: String? {
            let known = actionCodes.compactMap { code in Self.actions[code].map { (code: code, text: $0) } }.prefix(2)
            guard let first = known.first else { return nil }
            let lead = first.text.prefix(1).uppercased() + first.text.dropFirst()
            guard known.count == 2, let second = known.last else { return lead }
            return "\(lead) \(second.code == "TRANSFER" ? "o" : "y") \(second.text)"
        }

        private static let actions = [
            "DISCOUNT": "baja el precio", "STOP_REORDER": "deja de pedirlo", "PRICE_REVIEW": "revisa el precio",
            "TRANSFER": "traspásalo a otra sucursal", "REVIEW_ASSORTMENT": "revisa si todavía se vende aquí"
        ]
    }

    public struct Group: Identifiable, Equatable, Sendable {
        public let id: GroupCode
        public let products: Int
        public let cash: Decimal
        public fileprivate(set) var items: [Item]
        /// Rows the server has sent, repeated ones too: where the next page starts.
        public fileprivate(set) var nextOffset: Int
        fileprivate var isOpen = false
        fileprivate var ended = false

        public var remaining: Int { ended ? 0 : max(0, products - nextOffset) }

        public var title: String {
            switch id {
            case .over180: "180 días o más"
            case .days90to179: "90 a 179 días"
            case .noSale: "Sin venta registrada"
            }
        }

        /// Only where no header names the group: Alertas' card.
        public var tag: String {
            switch id {
            case .over180: "180+ DÍAS"
            case .days90to179: "90-179 DÍAS"
            case .noSale: "SIN VENTA"
            }
        }

        public var tone: Tone { id == .over180 ? .critical : .caution }
    }

    public struct Page: Equatable, Sendable {
        public let group: GroupCode
        public let limit: Int
    }

    public static let pageSize = 50
    /// The server's largest page.
    static let maxPage = 200

    public let products: Int
    public let cash: Decimal
    public private(set) var groups: [Group]

    /// Alertas' card: the first two, from the hardest group on.
    public var worst: [(item: Item, group: Group)] {
        Array(groups.flatMap { group in group.items.map { (item: $0, group: group) } }.prefix(2))
    }

    /// The groups opened past their first rows, to ask for as many again on a reload.
    public var openPages: [Page] {
        groups.filter(\.isOpen).map { Page(group: $0.id, limit: min(max($0.items.count, 1), Self.maxPage)) }
    }

    /// Adds `page`'s rows to `code`. A product that moved between pages isn't repeated; an empty page ends the group.
    public mutating func append(_ page: StalledMoney, to code: GroupCode) {
        guard let index = groups.firstIndex(where: { $0.id == code }) else { return }
        let rows = page.groups.first { $0.id == code }?.items ?? []
        let shown = Set(groups[index].items.map(\.id))
        groups[index].items += rows.filter { !shown.contains($0.id) }
        groups[index].nextOffset += rows.count
        groups[index].isOpen = true
        groups[index].ended = rows.isEmpty
    }

    /// Replaces `code`'s first rows with a longer first page, on a reload.
    public mutating func reopen(_ page: StalledMoney, _ code: GroupCode) {
        guard let index = groups.firstIndex(where: { $0.id == code }), let rows = page.groups.first(where: { $0.id == code })?.items, !rows.isEmpty else { return }
        groups[index].items = rows
        groups[index].nextOffset = rows.count
        groups[index].isOpen = true
    }

    private enum CodingKeys: String, CodingKey { case total, groups, group, products, cash, items }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let total = try c.nestedContainer(keyedBy: CodingKeys.self, forKey: .total)
        products = try total.decode(Int.self, forKey: .products)
        cash = try total.decodeMoney(forKey: .cash)
        var list = try c.nestedUnkeyedContainer(forKey: .groups)
        var found: [Group] = []
        while !list.isAtEnd {
            let g = try list.nestedContainer(keyedBy: CodingKeys.self)
            guard let code = GroupCode(rawValue: try g.decode(String.self, forKey: .group)) else { continue }
            let count = try g.decode(Int.self, forKey: .products)
            guard count > 0 else { continue }
            let items = try g.decode([Item].self, forKey: .items)
            found.append(Group(id: code, products: count, cash: try g.decodeMoney(forKey: .cash), items: items, nextOffset: items.count))
        }
        groups = GroupCode.allCases.compactMap { code in found.first { $0.id == code } }
    }
}
