import Foundation

// MARK: - Category Tree
//
// GET /products/categories answers a flat list (`{ success, categories }`, by name);
// `parentId` makes the Categoría → Subcategoría pickers of Editar producto. Two
// levels; a category whose parent isn't in the list shows at the top level.

public struct ProductCategory: Decodable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let parentId: String?

    public init(id: String, name: String, parentId: String?) {
        self.id = id
        self.name = name
        self.parentId = parentId
    }
}

public struct ProductCategoriesResponse: Decodable, Sendable {
    public let categories: [ProductCategory]
}

public struct CategoryTree: Equatable, Sendable {
    public struct Selection: Equatable, Sendable {
        public let category: String?
        public let subcategory: String?

        public init(category: String?, subcategory: String?) {
            self.category = category
            self.subcategory = subcategory
        }
    }

    /// The top level, in the API's order.
    public let categories: [ProductCategory]
    private let byId: [String: ProductCategory]
    private let children: [String: [ProductCategory]]

    public init(_ flat: [ProductCategory]) {
        let byId = Dictionary(flat.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let isChild = { (c: ProductCategory) in c.parentId.map { byId[$0] != nil } ?? false }
        self.byId = byId
        categories = flat.filter { !isChild($0) }
        children = Dictionary(grouping: flat.filter(isChild), by: { $0.parentId ?? "" })
    }

    public func subcategories(of id: String) -> [ProductCategory] { children[id] ?? [] }

    /// What the two pickers show for a product's `categoryId`.
    public func selection(for categoryId: String?) -> Selection {
        guard let categoryId, let category = byId[categoryId] else { return Selection(category: nil, subcategory: nil) }
        if let parent = category.parentId, byId[parent] != nil {
            return Selection(category: parent, subcategory: categoryId)
        }
        return Selection(category: categoryId, subcategory: nil)
    }
}
