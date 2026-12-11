import Foundation

// MARK: - Product attributes (S38 #21 slice 6c, Editar "Otros atributos")
//
// GET /products/:id carries `attributes: [{ key, value }]` in position order. PUT
// /products/:id/attributes `{ attributes }` (owner) replaces the whole list → `{ data: { attributes } }`.
// The API trims both, refuses more than 20, a key over 40 or a value over 200 (JS length = UTF-16),
// and a key repeated ignoring case. GET /products/attribute-keys?categoryId= → `{ data: { keys:
// [{ key, count }] } }`, the category's template first: the suggestion chips. App only, never Square.

public struct ProductAttribute: Codable, Equatable, Hashable, Sendable {
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

public struct ProductAttributesRequest: Encodable, Equatable, Sendable {
    public var attributes: [ProductAttribute]

    public init(attributes: [ProductAttribute]) { self.attributes = attributes }
}

public struct ProductAttributesResponse: Decodable, Sendable {
    public struct Payload: Decodable, Sendable { public let attributes: [ProductAttribute] }
    public let data: Payload
}

public struct AttributeKeysResponse: Decodable, Sendable {
    public struct Key: Decodable, Sendable {
        public let key: String
        public let count: Int
    }
    public struct Payload: Decodable, Sendable { public let keys: [Key] }
    public let data: Payload
}

// MARK: - Draft

public struct AttributeEditDraft: Equatable, Sendable {
    public static let maxCount = 20, maxKey = 40, maxValue = 200

    public struct Row: Equatable, Identifiable, Sendable {
        public let id: Int
        public var key: String
        public var value: String
    }

    /// In the order they're sent. A row left blank (no name, no value) is left out.
    public var rows: [Row]
    private var nextId: Int
    private let original: ProductAttributesRequest

    public init(_ attributes: [ProductAttribute]) {
        rows = attributes.enumerated().map { Row(id: $0.offset, key: $0.element.key, value: $0.element.value) }
        nextId = rows.count
        original = Self.request(rows)
    }

    public var body: ProductAttributesRequest { Self.request(rows) }

    private static func request(_ rows: [Row]) -> ProductAttributesRequest {
        ProductAttributesRequest(attributes: rows.map { ProductAttribute(key: trimmed($0.key), value: trimmed($0.value)) }
            .filter { !$0.key.isEmpty || !$0.value.isEmpty })
    }

    public var isDirty: Bool { body != original }

    /// Agregar atributo (and its chips) until there are 20 rows.
    public var canAdd: Bool { rows.count < Self.maxCount }

    public mutating func add(key: String = "") {
        guard canAdd else { return }
        append(key: key, value: "")
    }

    /// A row past the cap too (Editar's category change keeping an attribute): the 20 limit then blocks Guardar.
    mutating func append(key: String, value: String) {
        rows.append(Row(id: nextId, key: key, value: value))
        nextId += 1
    }

    public mutating func remove(id: Int) { rows.removeAll { $0.id == id } }

    /// What's wrong with this row, shown under it; nil for a good or a blank one. A repeated
    /// name is flagged on the later row only.
    public func error(for row: Row) -> String? {
        let key = Self.trimmed(row.key), value = Self.trimmed(row.value)
        if key.isEmpty { return value.isEmpty ? nil : "Escribe el nombre del atributo" }
        if key.utf16.count > Self.maxKey { return "El nombre del atributo lleva hasta \(Self.maxKey) letras" }
        if value.isEmpty { return "Escribe el valor de «\(key)»" }
        if value.utf16.count > Self.maxValue { return "El valor de «\(key)» lleva hasta \(Self.maxValue) letras" }
        let earlier = rows.prefix { $0.id != row.id }
        if earlier.contains(where: { Self.trimmed($0.key).lowercased() == key.lowercased() }) { return "«\(key)» ya está en la lista" }
        return nil
    }

    /// The first problem; nil when the list can be sent.
    public var error: String? {
        if body.attributes.count > Self.maxCount { return "Máximo \(Self.maxCount) atributos por producto" }
        return rows.lazy.compactMap(error(for:)).first
    }

    /// The suggestion chips: the API's keys (template first) not already on the product, at most 4 (the board).
    public func suggestions(_ keys: [String]) -> [String] {
        guard canAdd else { return [] }
        var used = Set(rows.map { Self.trimmed($0.key).lowercased() })
        return Array(keys.filter { used.insert(Self.trimmed($0).lowercased()).inserted && !Self.trimmed($0).isEmpty }.prefix(4))
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
}
