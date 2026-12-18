import Foundation

// MARK: - Product Facets
//
// GET /products/facets (farmacia-ops): the options the Filtros sheet and the category grid show, with counts that
// honor search, the state filter and every *other* facet. `suppliers` is omitted for a cashier.

public struct ProductFacetsResponse: Decodable, Sendable {
    public let data: ProductFacets
}

public struct ProductFacets: Decodable, Sendable, Equatable {
    public struct Subcategory: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let count: Int
    }

    public struct Category: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let count: Int
        public let subcategories: [Subcategory]
    }

    public struct Supplier: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let count: Int
    }

    public struct AttributeValue: Decodable, Sendable, Equatable {
        public let value: String
        public let count: Int
    }

    public struct Attribute: Decodable, Sendable, Equatable {
        public let key: String
        public let values: [AttributeValue]
    }

    /// What "Ver N productos" promises: the picked subcategory's count, else the picked category's, else all.
    /// Category counts skip their own facet (so they can be listed side by side), so a pick can't be read off the sum.
    public func resultCount(_ selection: FacetSelection) -> Int {
        guard let id = selection.categoryId, let category = categories.first(where: { $0.id == id }) else {
            return categories.reduce(0) { $0 + $1.count }
        }
        if let sub = selection.subcategoryId, let match = category.subcategories.first(where: { $0.id == sub }) {
            return match.count
        }
        return category.count
    }

    public let categories: [Category]
    public let suppliers: [Supplier]?
    public let attributes: [Attribute]
}

/// What the user picked in Filtros, as the query params `GET /products` and `/products/facets` take.
public struct FacetSelection: Sendable, Hashable {
    public struct Attribute: Sendable, Hashable {
        public let key: String
        public let value: String

        public init(key: String, value: String) {
            self.key = key
            self.value = value
        }
    }

    public var categoryId: String?
    public var subcategoryId: String?
    public var supplierId: String?
    public var attributes: [Attribute]

    public init(categoryId: String? = nil, subcategoryId: String? = nil, supplierId: String? = nil, attributes: [Attribute] = []) {
        self.categoryId = categoryId
        self.subcategoryId = subcategoryId
        self.supplierId = supplierId
        self.attributes = attributes
    }

    public var isEmpty: Bool { queryItems.isEmpty }

    /// A different category makes the old subcategory and attributes meaningless.
    public mutating func selectCategory(_ id: String?) {
        guard id != categoryId else { return }
        categoryId = id
        subcategoryId = nil
        attributes = []
    }

    public func hasAttribute(key: String, value: String) -> Bool { attributeIndex(key: key, value: value) != nil }

    /// Picks the attribute value, or drops it if picked (the server ORs one key's values and ANDs the keys).
    public mutating func toggleAttribute(key: String, value: String) {
        if let index = attributeIndex(key: key, value: value) {
            attributes.remove(at: index)
        } else {
            attributes.append(.init(key: key, value: value))
        }
    }

    private func attributeIndex(key: String, value: String) -> Int? {
        attributes.firstIndex { $0.key.caseInsensitiveCompare(key) == .orderedSame && $0.value.caseInsensitiveCompare(value) == .orderedSame }
    }

    public var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let categoryId { items.append(.init(name: "categoryId", value: categoryId)) }
        if let subcategoryId { items.append(.init(name: "subcategoryId", value: subcategoryId)) }
        if let supplierId { items.append(.init(name: "supplierId", value: supplierId)) }
        items += attributes.map { .init(name: "attr", value: "\($0.key):\($0.value)") }
        return items
    }
}
