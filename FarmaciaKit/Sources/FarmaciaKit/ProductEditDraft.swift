import Foundation

// MARK: - Product Edit Draft
//
// Editar producto (S38 #21, owner only): PATCH /products/:id takes only what
// changed. A field left out stays; '' clears description, category, SKU and code;
// null is a 400, so it's never sent. `useGeneratedName` (medications) rebuilds the
// name on the server and can't go with `name` (400). The code is 8, 12, 13 or 14
// digits; 0 + 13 digits is the same GTIN and the API stores the 13.

public struct ProductEditDraft: Equatable, Sendable {
    /// Nil fields are left out of the JSON (synthesized `encodeIfPresent`): never null.
    public struct Body: Encodable, Equatable, Sendable {
        public var name: String?
        public var useGeneratedName: Bool?
        public var description: String?
        public var categoryId: String?
        public var sku: String?
        public var gtin: String?
    }

    private let original: Body

    public var name: String
    /// "Usar nombre generado": the server rebuilds the name; `name` is then ignored.
    public var useGeneratedName = false
    public var description: String
    /// "" = sin categoría.
    public var categoryId: String
    public var sku: String
    public var gtin: String

    public init(name: String, description: String?, categoryId: String?, sku: String?, gtin: String?) {
        self.name = name
        self.description = description ?? ""
        self.categoryId = categoryId ?? ""
        self.sku = sku ?? ""
        self.gtin = gtin ?? ""
        original = Body(name: Self.trimmed(name), description: Self.trimmed(self.description),
                        categoryId: self.categoryId, sku: Self.trimmed(self.sku), gtin: Self.code(self.gtin))
    }

    public var body: Body {
        func changed(_ value: String, _ old: String?) -> String? { value == old ? nil : value }
        return Body(
            name: useGeneratedName ? nil : changed(Self.trimmed(name), original.name),
            useGeneratedName: useGeneratedName ? true : nil,
            description: changed(Self.trimmed(description), original.description),
            categoryId: changed(categoryId, original.categoryId),
            sku: changed(Self.trimmed(sku), original.sku),
            gtin: changed(Self.code(gtin), original.gtin)
        )
    }

    public var isDirty: Bool { body != Body() }

    public var gtinError: String? {
        let code = Self.trimmed(gtin)
        let digits = code.count == 8 || (12...14).contains(code.count)
        return code.isEmpty || (digits && code.allSatisfy(\.isASCIIDigit))
            ? nil : "El código de barras debe tener 8, 12, 13 o 14 dígitos"
    }

    public var canSave: Bool {
        // An unchanged code isn't checked: one stored before the rule must not block other edits.
        isDirty && (useGeneratedName || !Self.trimmed(name).isEmpty) && (gtinError == nil || body.gtin == nil)
    }

    /// Guardar with Editar's codes section: something changed (fields or codes) and the fields are valid.
    public func canSave(codes: BarcodeEditDraft?) -> Bool {
        isDirty ? canSave : codes?.isDirty == true && !Self.trimmed(name).isEmpty
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 0 + 13 digits → the 13.
    private static func code(_ s: String) -> String {
        let code = trimmed(s)
        return code.count == 14 && code.hasPrefix("0") && code.allSatisfy(\.isASCIIDigit) ? String(code.dropFirst()) : code
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

extension ProductEditDraft {
    /// What Editar shows when a save (or archive) fails: SKU_TAKEN by its code, naming
    /// the product that has the SKU; otherwise the API's Spanish. Never the message text.
    public static func message(for error: Error) -> String {
        if case .refused(let refusal) = error as? NetworkError, refusal.code == "SKU_TAKEN",
           let owner = refusal.productName, !owner.isEmpty {
            return "Ese SKU ya es de «\(owner)»."
        }
        return (error as? NetworkError)?.errorDescription ?? "No se pudo guardar el producto"
    }
}
