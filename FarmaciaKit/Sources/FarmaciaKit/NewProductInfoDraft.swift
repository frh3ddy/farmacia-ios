import Foundation

// MARK: - Información del producto (Nuevo producto, any category but a medication's)
//
// Board: docs/design/boards/NewProduct.dc.html — ATTRS (fields per category, a subcategory row first), SUGGEST
// (fallback key chips) and COLORS; the ATTRS table is the one Editar.dc.html carries. Where each field goes,
// matching what Editar already saves:
//   - marca → `labName` on POST /products (Editar's Marca is the product's laboratory: found or created by name).
//   - medida, estéril, piezas → `size`, `isSterile`, `pieces` on PATCH /products/:id after the create (POST takes
//     none of them; Editar's own fields).
//   - every other field → an attribute named by its label ("Color", "Tamaño", "Contenido" = "200 ml"…), then the
//     custom rows: PUT /products/:id/attributes after the create, under AttributeEditDraft's limits.
// The board's ids are matched to the store's categories by name, accents and case aside (aliases below).

public struct ProductInfoField: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case text(placeholder: String)
        case chips([String])
        case color
        /// A number of pieces ("pzas").
        case count(quick: [Int])
        /// A number with a unit picker, quick counts per unit.
        case amount(units: [String], quick: [String: [Int]])

        /// Typed on the keyboard (not a chip or swatch).
        var isTyped: Bool {
            switch self {
            case .chips, .color: false
            case .text, .count, .amount: true
            }
        }
    }
    public let key: String
    public let label: String
    public let kind: Kind
}

public struct NewProductInfoDraft: Equatable, Sendable {
    /// The board's swatches, in order (their colors are app-side).
    public static let colors = ["Azul", "Rosa", "Verde", "Morado", "Rojo", "Amarillo", "Negro", "Blanco", "Gris", "Surtido"]
    static let maxDigits = 5

    public private(set) var fields: [ProductInfoField] = []
    /// Agregar atributo's rows (Editar's draft and rules).
    public var custom = AttributeEditDraft([])
    private var values: [String: String] = [:]
    private var units: [String: String] = [:]
    private var fallbackKeys = Self.defaultSuggestions

    public init() {}

    /// The fields for the picked category / subcategory names; none without a category. Values typed under
    /// another category stay, but only the current fields are sent.
    public mutating func useTemplate(category: String?, subcategory: String?) {
        guard let category = category.map(Self.norm), !category.isEmpty else {
            fields = []
            return
        }
        let id = Self.categoryAliases[category] ?? category
        let sub = subcategory.map(Self.norm) ?? ""
        let key = id.contains("/") ? id : "\(id)/\(sub)"
        fields = Self.attrs[key] ?? Self.attrs[id] ?? Self.attrs["otros"]!
        fallbackKeys = Self.suggest[key] ?? Self.defaultSuggestions
    }

    /// The header's second line: the first three labels, "y más".
    public var summary: String {
        guard !fields.isEmpty else { return "" }
        let text = fields.prefix(3).map { $0.label.lowercased() }.joined(separator: ", ") + " y más"
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// A field's value; a count or amount keeps its first 5 digits.
    public subscript(_ key: String) -> String {
        get { values[key] ?? "" }
        set {
            switch field(key)?.kind {
            case .count?, .amount?: values[key] = String(newValue.filter { ("0"..."9").contains($0) }.prefix(Self.maxDigits))
            default: values[key] = newValue
            }
        }
    }

    /// A chip or swatch: picks it, or clears it when it's the one picked.
    public mutating func toggle(_ key: String, _ option: String) {
        values[key] = values[key] == option ? "" : option
    }

    /// An amount's unit; the field's first one until another is picked.
    public subscript(unit key: String) -> String {
        get {
            if let unit = units[key] { return unit }
            if case .amount(let all, _)? = field(key)?.kind { return all.first ?? "" }
            return ""
        }
        set { units[key] = newValue }
    }

    // MARK: What it saves

    /// Marca, for POST /products.
    public var labName: String? { sent("marca") }

    /// Medida, estéril, piezas for PATCH /products/:id; nil when none is set (or piezas isn't valid).
    public var update: ProductEditDraft.Body? {
        var body = ProductEditDraft.Body()
        body.size = sent("medida")
        body.isSterile = sent("esteril").map { $0 == "Sí" }
        body.pieces = sent("piezas").flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        return body.size == nil && body.isSterile == nil && body.pieces == nil ? nil : body
    }

    /// The other fields (key = label), then the custom rows, for PUT /products/:id/attributes.
    public var attributes: [ProductAttribute] { fieldAttributes + custom.body.attributes }

    private var fieldAttributes: [ProductAttribute] { fields.compactMap(attribute(for:)) }

    private func attribute(for field: ProductInfoField) -> ProductAttribute? {
        guard !Self.productFields.contains(field.key), let value = sent(field.key) else { return nil }
        if case .amount = field.kind { return ProductAttribute(key: field.label, value: "\(value) \(self[unit: field.key])") }
        return ProductAttribute(key: field.label, value: value)
    }

    // MARK: Errors

    /// A custom row's problem: AttributeEditDraft's, or a name a filled field already sends.
    public func error(for row: AttributeEditDraft.Row) -> String? {
        if let error = custom.error(for: row) { return error }
        let key = Self.trimmed(row.key)
        guard !key.isEmpty, fieldAttributes.contains(where: { $0.key.lowercased() == key.lowercased() }) else { return nil }
        return "«\(key)» ya está en la lista"
    }

    /// The first problem; nil when the card can be saved.
    public var error: String? { problem?.message }

    /// The input to focus for `error` (Guardar's tap); nil when no one field is at fault (too many attributes).
    public var errorField: Field? { problem?.field }

    private var problem: (message: String, field: Field?)? {
        if let pieces = sent("piezas"), (Int(pieces) ?? 0) <= 0 {
            return ("Las piezas deben ser un número entero mayor que cero", .value("piezas"))
        }
        for field in fields {
            if let long = attribute(for: field), long.value.utf16.count > AttributeEditDraft.maxValue {
                return ("El valor de «\(long.key)» lleva hasta \(AttributeEditDraft.maxValue) letras", .value(field.key))
            }
        }
        if attributes.count > AttributeEditDraft.maxCount { return ("Máximo \(AttributeEditDraft.maxCount) atributos por producto", nil) }
        for row in custom.rows {
            guard let message = error(for: row) else { continue }
            // The value is at fault only once the key is fine (AttributeEditDraft checks the key first).
            let key = Self.trimmed(row.key), value = Self.trimmed(row.value)
            let valueAtFault = !key.isEmpty && key.utf16.count <= AttributeEditDraft.maxKey
                && (value.isEmpty || value.utf16.count > AttributeEditDraft.maxValue)
            return (message, valueAtFault ? .attributeValue(row.id) : .attributeKey(row.id))
        }
        return nil
    }

    // MARK: Keyboard

    /// The card's text inputs, for the form's ‹ › bar.
    public enum Field: Hashable, Sendable {
        case value(String)
        case attributeKey(Int)
        case attributeValue(Int)
    }

    public var fieldOrder: [Field] {
        fields.filter(\.kind.isTyped).map { .value($0.key) }
            + custom.rows.flatMap { [Field.attributeKey($0.id), .attributeValue($0.id)] }
    }

    // MARK: Agregar atributo

    /// Until the filled fields plus the rows reach 20.
    public var canAdd: Bool { fieldAttributes.count + custom.rows.count < AttributeEditDraft.maxCount }

    public mutating func add(key: String = "") {
        guard canAdd else { return }
        custom.add(key: Self.trimmed(key))
    }

    /// The API's keys (or the board's for this category when it has none), minus the card's own labels and the rows
    /// already added; at most 4.
    public func suggestions(_ keys: [String]) -> [String] {
        guard canAdd else { return [] }
        let labels = Set(fields.map { Self.norm($0.label) })
        return custom.suggestions((keys.isEmpty ? fallbackKeys : keys).filter { !labels.contains(Self.norm($0)) })
    }

    // MARK: Helpers

    private func field(_ key: String) -> ProductInfoField? { fields.first { $0.key == key } }

    /// A current field's trimmed value; nil when blank or not on this category's card.
    private func sent(_ key: String) -> String? {
        guard field(key) != nil else { return nil }
        let value = Self.trimmed(values[key] ?? "")
        return value.isEmpty ? nil : value
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func norm(_ s: String) -> String {
        trimmed(s).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX")).lowercased()
    }

    // MARK: The board's tables

    /// Saved on the product itself (labName / PATCH), never as attributes.
    private static let productFields: Set<String> = ["marca", "medida", "esteril", "piezas"]

    private static func f(_ key: String, _ label: String, _ kind: ProductInfoField.Kind) -> ProductInfoField {
        ProductInfoField(key: key, label: label, kind: kind)
    }

    private static let marca = f("marca", "Marca", .text(placeholder: "Marca del producto"))
    private static let variante = f("variante", "Variante / aroma", .text(placeholder: "Original, lavanda, menta…"))
    private static let color = f("color", "Color", .color)
    private static let contenido = f("contenido", "Contenido", .amount(units: ["ml", "g", "piezas"],
        quick: ["ml": [100, 200, 400, 750], "g": [50, 100, 200, 400], "piezas": [1, 2, 3, 6]]))
    private static func piezas(_ quick: [Int] = [1, 2, 3, 4]) -> ProductInfoField { f("piezas", "Piezas por paquete", .count(quick: quick)) }
    private static let tamano = f("tamano", "Tamaño", .chips(["Chico", "Mediano", "Grande"]))

    /// ATTRS, keyed by the board's id ("accesorios") or id/normalized subcategory ("accesorios/pilas").
    private static let attrs: [String: [ProductInfoField]] = [
        "accesorios": [marca, color, tamano, piezas()],
        "accesorios/cepillos dentales": [marca, color, f("dureza", "Dureza", .chips(["Suave", "Media", "Dura"])),
                                          f("para", "Para", .chips(["Adulto", "Infantil"])), piezas()],
        "accesorios/termometros": [marca, f("tipo", "Tipo", .chips(["Digital", "Infrarrojo", "De mercurio"])), color],
        "accesorios/baumanometros": [marca, f("tipo", "Tipo", .chips(["Brazo", "Muñeca"])), f("pilas", "Pilas", .text(placeholder: "4 AAA"))],
        "accesorios/pilas": [marca, f("tipo", "Tamaño", .chips(["AA", "AAA", "C", "D", "9V", "Botón"])), piezas([1, 2, 4, 8])],
        "personal": [marca, contenido, variante],
        "personal/cabello": [marca, contenido, f("tipo", "Tipo de cabello", .chips(["Normal", "Seco", "Graso", "Todo tipo"])), variante],
        "personal/piel": [marca, contenido, f("tipo", "Tipo de piel", .chips(["Normal", "Seca", "Grasa", "Mixta", "Sensible"])), variante],
        "personal/fragancias": [marca, f("contenido", "Contenido", .amount(units: ["ml", "g", "piezas"], quick: ["ml": [30, 50, 100, 200]])),
                                f("variante", "Aroma", .text(placeholder: "Floral, cítrico…"))],
        "personal/bano": [marca, color, tamano, piezas()],
        "personal/salud sexual": [marca, piezas([1, 3, 12, 36])],
        "bebe": [marca, contenido, variante],
        "bebe/panales": [marca, f("talla", "Etapa / talla", .chips(["RN", "1", "2", "3", "4", "5", "6"])), piezas([20, 36, 40, 50])],
        "bebe/formulas": [marca, f("etapa", "Etapa", .chips(["1", "2", "3", "4"])), contenido],
        "curacion": [marca, f("medida", "Medida", .text(placeholder: "10 cm × 10 cm")), f("esteril", "Estéril", .chips(["Sí", "No"])),
                     piezas([1, 5, 10, 100])],
        "curacion/jeringas": [marca, f("capacidad", "Capacidad", .chips(["1 ml", "3 ml", "5 ml", "10 ml", "20 ml"])),
                              f("aguja", "Aguja", .text(placeholder: "21G × 32 mm")), piezas([1, 10, 50, 100])],
        "regalos": [marca, color, tamano],
        "otros": [marca, color, tamano, contenido],
    ]

    /// SUGGEST: the chips when the API has no keys for the category.
    private static let suggest: [String: [String]] = [
        "personal/fragancias": ["Para", "Concentración"],
        "personal/bano": ["Material", "Forma"],
        "personal/salud sexual": ["Tipo", "Textura", "Sabor"],
        "accesorios/pilas": ["Tipo", "Voltaje"],
        "regalos/peluches": ["Personaje", "Material"],
    ]
    private static let defaultSuggestions = ["Color", "Tamaño", "Aroma", "Modelo"]

    /// The board's category labels and the store's own names (farmacia-ops category-classifier) → board id
    /// (or id/subcategory when the store has it at the top level).
    private static let categoryAliases: [String: String] = [
        "accesorios": "accesorios", "accesorio": "accesorios",
        "cuidado personal": "personal", "higiene y cuidado personal": "personal",
        "bebe": "bebe", "bebes y maternidad": "bebe",
        "material de curacion": "curacion",
        "regalos y juguetes": "regalos",
        "cuidado de la piel": "personal/piel",
        "salud sexual": "personal/salud sexual",
    ]
}

// MARK: - Editar: the card loaded from a product
//
// Marca, medida, estéril and piezas come from the product's own fields; an attribute whose key is a field's label
// fills that field when the field can show it ("200 ml" in Contenido, "Azul" in Color), every other one stays a
// custom row. What Guardar sends: ProductEditDraft.applying(_:) for the product fields, `attributes` for the PUT.

extension NewProductInfoDraft {
    public init(loading info: ProductInfo, attributes: [ProductAttribute], category: String?, subcategory: String?) {
        self.init()
        useTemplate(category: category, subcategory: subcategory)
        values["marca"] = info.brandName
        values["medida"] = info.size
        values["esteril"] = info.isSterile ? "Sí" : "No"
        values["piezas"] = info.pieces.map(String.init) ?? ""
        var rows: [ProductAttribute] = []
        for attribute in attributes {
            guard let field = fields.first(where: { $0.label == attribute.key && !Self.productFields.contains($0.key) }),
                  (values[field.key] ?? "").isEmpty, load(attribute.value, into: field) else {
                rows.append(attribute)
                continue
            }
        }
        custom = AttributeEditDraft(rows)
    }

    /// Puts `value` in the field when the field can show it as is.
    private mutating func load(_ value: String, into field: ProductInfoField) -> Bool {
        let digits = { (s: Substring) in !s.isEmpty && s.count <= Self.maxDigits && s.allSatisfy { ("0"..."9").contains($0) } }
        switch field.kind {
        case .text: values[field.key] = value
        case .chips(let options): guard options.contains(value) else { return false }; values[field.key] = value
        case .color: guard Self.colors.contains(value) else { return false }; values[field.key] = value
        case .count: guard digits(Substring(value)) else { return false }; values[field.key] = value
        case .amount(let all, _):
            let parts = value.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, digits(parts[0]), all.contains(String(parts[1])) else { return false }
            values[field.key] = String(parts[0])
            units[field.key] = String(parts[1])
        }
        return true
    }

    /// Whether the PUT has anything new (order aside: the card lists its fields first).
    public func attributesChanged(from original: [ProductAttribute]) -> Bool { Set(attributes) != Set(original) }

    /// Editar's category change: like `useTemplate`, but a filled field the new card doesn't have becomes a custom
    /// row, so changing the category never drops a saved attribute (past 20 rows too: `error` then blocks Guardar).
    public mutating func moveTemplate(category: String?, subcategory: String?) {
        let before = fields.compactMap { field in attribute(for: field).map { (field, $0) } }
        useTemplate(category: category, subcategory: subcategory)
        for (old, attribute) in before where !fields.contains(old) {
            values[old.key] = nil
            units[old.key] = nil
            custom.append(key: attribute.key, value: attribute.value)
        }
    }
}
