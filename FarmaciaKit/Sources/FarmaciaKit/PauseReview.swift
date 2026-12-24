import Foundation

// MARK: - Sugerencias para pausar
//
// One page of GET /inventory/pause-suggestions and what the review sends back.

public struct PauseSuggestionPage: Decodable, Equatable, Sendable {
    public let items: [PauseSuggestion]
    public let page: Int
    public let totalCount: Int
    public let totalPages: Int
    public let windowDays: Int

    private enum CodingKeys: String, CodingKey { case data, page, totalCount, totalPages, windowDays }
    /// A kind from a newer server is skipped, not the whole page.
    private struct Lossy: Decodable {
        let item: PauseSuggestion?
        init(from decoder: Decoder) throws { item = try? PauseSuggestion(from: decoder) }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decode([Lossy].self, forKey: .data).compactMap(\.item)
        page = try c.decode(Int.self, forKey: .page)
        totalCount = try c.decode(Int.self, forKey: .totalCount)
        totalPages = try c.decode(Int.self, forKey: .totalPages)
        windowDays = try c.decodeIfPresent(Int.self, forKey: .windowDays) ?? 90
    }

    public struct Section: Identifiable, Equatable, Sendable {
        public let kind: PauseSuggestion.Kind
        public let items: [PauseSuggestion]
        public var id: String { kind.rawValue }
        public var title: String {
            switch kind {
            case .equivalentSelling: "Otro producto se vende en su lugar"
            case .noSalesAtZero: "En cero y nadie lo compra"
            case .slowWithStockouts: "Se vende poco y se agota"
            }
        }
    }

    public var sections: [Section] {
        [PauseSuggestion.Kind.equivalentSelling, .noSalesAtZero, .slowWithStockouts].compactMap { kind in
            let rows = items.filter { $0.kind == kind }
            return rows.isEmpty ? nil : Section(kind: kind, items: rows)
        }
    }

    /// An equivalent is paused on its own: the bulk pause can't name what replaces it.
    public var selectable: [PauseSuggestion] { items.filter { $0.kind != .equivalentSelling } }

    public var totalLine: String {
        let total = "\(totalCount) por revisar"
        return totalPages > 1 ? "\(total) · página \(page) de \(totalPages)" : total
    }

    /// The page before, when pausing emptied this one: past the end the server sends no rows and a total of 0.
    public var pageToReload: Int? { totalCount == 0 && page > 1 ? page - 1 : nil }
}

/// POST /products/pause: all or none, no note and no replacement.
public struct BulkPauseRequest: Encodable, Equatable, Sendable {
    public let locationId: String
    public let productIds: [String]
    public let reason: PauseReason

    public init(locationId: String, items: [PauseSuggestion], reason: PauseReason) {
        self.locationId = locationId
        productIds = items.map(\.product.id)
        self.reason = reason
    }

    public static let reasons: [PauseReason] = [.slowMover, .supplierUnavailable, .other]
}

/// POST /inventory/pause-suggestions/dismiss.
public struct DismissSuggestionsRequest: Encodable, Equatable, Sendable {
    public struct Item: Encodable, Equatable, Sendable {
        public let productId: String
        public let kind: String
    }
    public let locationId: String
    public let items: [Item]

    public init(locationId: String, items: [PauseSuggestion]) {
        self.locationId = locationId
        self.items = items.map { Item(productId: $0.product.id, kind: $0.kind.rawValue) }
    }
}
