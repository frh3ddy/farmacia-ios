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

    public let categories: [Category]
    public let suppliers: [Supplier]?
    public let attributes: [Attribute]
}

/// What the user picked in Filtros, as the query params `GET /products` and `/products/facets` take.
public struct FacetSelection: Sendable, Equatable {
    public struct Attribute: Sendable, Equatable {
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

    public var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let categoryId { items.append(.init(name: "categoryId", value: categoryId)) }
        if let subcategoryId { items.append(.init(name: "subcategoryId", value: subcategoryId)) }
        if let supplierId { items.append(.init(name: "supplierId", value: supplierId)) }
        items += attributes.map { .init(name: "attr", value: "\($0.key):\($0.value)") }
        return items
    }
}
