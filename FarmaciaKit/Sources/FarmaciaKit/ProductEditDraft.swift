import Foundation

// MARK: - Product Edit Draft
//
// Editar producto (S38 #21, owner only): PATCH /products/:id takes only what
// changed. A field left out stays; '' clears description, category, SKU and code;
// null is a 400, so it's never sent. `useGeneratedName` (medications) rebuilds the
// name on the server and can't go with `name` (400). A medication (6b) also sends presentation ('' clears
// the manual one), requiresPrescription and isControlled. The code is 8, 12, 13 or 14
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
        public var labId: String?
        public var labName: String?
        public var size: String?
        public var isSterile: Bool?
        public var pieces: Int?
        public var nameMode: String?
        public var baseName: String?
        public var nameParts: [String]?
        public var presentation: String?
        public var requiresPrescription: Bool?
        public var isControlled: Bool?
    }

    /// A medication's own fields (6b, owner only). The shared MedicationDefinition is never edited from here.
    public struct MedicationFields: Equatable, Sendable {
        /// The manual presentación ("" = the one derived from the definition).
        public var presentation: String
        public var requiresPrescription: Bool
        public var isControlled: Bool

        public init(presentation: String, requiresPrescription: Bool, isControlled: Bool) {
            self.presentation = presentation
            self.requiresPrescription = requiresPrescription
            self.isControlled = isControlled
        }
    }

    private var original: Body

    public var name: String
    /// "Usar nombre generado": the server rebuilds the name; `name` is then ignored.
    public var useGeneratedName = false
    public var description: String
    /// "" = sin categoría.
    public var categoryId: String
    public var sku: String
    public var gtin: String
    /// Marca, medida, estéril, piezas and the name mode; only a non-medication product has them (`supportsInfo`).
    public var info: ProductInfo
    /// Typed piezas ("" = none).
    public var piecesText: String
    public let supportsInfo: Bool
    private var originalInfo: ProductInfo
    /// Set only for a medication.
    public var medication: MedicationFields?
    private var originalMedication: MedicationFields?
    public var isMedication: Bool { originalMedication != nil }

    public init(name: String, description: String?, categoryId: String?, sku: String?, gtin: String?,
                info: ProductInfo = ProductInfo(), supportsInfo: Bool = false, medication: MedicationFields? = nil) {
        self.medication = medication
        self.originalMedication = medication
        self.info = info
        self.originalInfo = info
        self.piecesText = info.pieces.map(String.init) ?? ""
        self.supportsInfo = supportsInfo
        self.name = name
        self.description = description ?? ""
        self.categoryId = categoryId ?? ""
        self.sku = sku ?? ""
        self.gtin = gtin ?? ""
        original = Body(name: Self.trimmed(name), description: Self.trimmed(self.description),
                        categoryId: self.categoryId, sku: Self.trimmed(self.sku), gtin: Self.code(self.gtin))
    }

    /// The PATCH went through: what is typed is now the baseline, so a retry of Guardar (a later step failed)
    /// doesn't send it again.
    public mutating func markSaved() {
        original = Body(name: Self.trimmed(name), description: Self.trimmed(description), categoryId: categoryId,
                        sku: Self.trimmed(sku), gtin: Self.code(gtin))
        var saved = info
        saved.pieces = pieces ?? originalInfo.pieces
        originalInfo = saved
        originalMedication = medication
        useGeneratedName = false
    }

    /// Completo / Por partes. Switching to Por partes with no base name yet starts it from the name already there.
    public mutating func selectNameMode(_ mode: NameMode) {
        info.nameMode = mode
        if mode == .parts, Self.trimmed(info.baseName).isEmpty { info.baseName = Self.trimmed(name) }
    }

    /// Por partes only for a product that has the parts (not a medication).
    public var allowsParts: Bool { supportsInfo }

    private var mode: NameMode { supportsInfo ? info.nameMode : .whole }

    /// The piezas typed, when they are a positive whole number.
    private var pieces: Int? {
        let text = Self.trimmed(piecesText)
        guard let n = Int(text), n > 0 else { return nil }
        return n
    }

    /// The server's own words. Nothing is checked when the product has no info; an emptied field is an error only
    /// when the product had piezas (the API can't clear them).
    public var piecesError: String? {
        guard supportsInfo else { return nil }
        if Self.trimmed(piecesText).isEmpty && originalInfo.pieces == nil { return nil }
        return pieces == nil ? "Las piezas deben ser un número entero mayor que cero" : nil
    }

    /// How many of marca, medida and piezas are still empty (Estéril is always Sí or No, so never missing).
    public var infoGapCount: Int {
        [Self.trimmed(info.brandName).isEmpty, Self.trimmed(info.size).isEmpty, pieces == nil].filter { $0 }.count
    }

    /// Whether the typed piezas are this number (so " 2" or "02" light up the 2 quick pick).
    public func hasPieces(_ n: Int) -> Bool { pieces == n }

    /// The "FALTA 1 / FALTAN n" badge; nil when nothing is missing.
    public var infoGapLabel: String? {
        switch infoGapCount {
        case 0: nil
        case 1: "FALTA 1"
        case let n: "FALTAN \(n)"
        }
    }

    /// What the name will read in Por partes ("Así se ve en la app").
    public var builtName: String {
        ProductNameParts.build(base: info.baseName, parts: info.nameParts, brandName: info.brandName,
                               size: info.size, isSterile: info.isSterile, pieces: pieces)
    }

    public var body: Body {
        func changed(_ value: String, _ old: String?) -> String? { value == old ? nil : value }
        var body = Body(
            description: changed(Self.trimmed(description), original.description),
            categoryId: changed(categoryId, original.categoryId),
            sku: changed(Self.trimmed(sku), original.sku),
            gtin: changed(Self.code(gtin), original.gtin)
        )
        if let med = medication, let old = originalMedication {
            body.presentation = changed(Self.trimmed(med.presentation), Self.trimmed(old.presentation))
            body.requiresPrescription = med.requiresPrescription != old.requiresPrescription ? med.requiresPrescription : nil
            body.isControlled = med.isControlled != old.isControlled ? med.isControlled : nil
        }
        guard supportsInfo else {
            body.name = useGeneratedName ? nil : changed(Self.trimmed(name), original.name)
            body.useGeneratedName = useGeneratedName ? true : nil
            return body
        }
        let brand = Self.trimmed(info.brandName), oldBrand = Self.trimmed(originalInfo.brandName)
        if brand != oldBrand {
            if brand.isEmpty { body.labId = "" } else { body.labName = brand }
        }
        body.size = changed(Self.trimmed(info.size), Self.trimmed(originalInfo.size))
        body.isSterile = info.isSterile != originalInfo.isSterile ? info.isSterile : nil
        if piecesError == nil, let n = pieces, n != originalInfo.pieces { body.pieces = n }
        let parts = NamePart.allCases.filter { info.nameParts.contains($0) }.map(\.rawValue)
        let oldParts = NamePart.allCases.filter { originalInfo.nameParts.contains($0) }.map(\.rawValue)
        switch (originalInfo.nameMode, info.nameMode) {
        case (.whole, .parts):
            body.nameMode = NameMode.parts.rawValue
            body.baseName = Self.trimmed(info.baseName)
            body.nameParts = parts
        case (.parts, .whole):
            body.nameMode = NameMode.whole.rawValue
            body.name = Self.trimmed(name)
        case (.parts, .parts):
            body.baseName = changed(Self.trimmed(info.baseName), Self.trimmed(originalInfo.baseName))
            body.nameParts = parts == oldParts ? nil : parts
        case (.whole, .whole):
            body.name = useGeneratedName ? nil : changed(Self.trimmed(name), original.name)
            body.useGeneratedName = useGeneratedName ? true : nil
        }
        return body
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
        isDirty && nameOK && piecesError == nil && (gtinError == nil || body.gtin == nil)
    }

    /// The name is there: the whole name (or the generated one), or the base name in Por partes.
    private var nameOK: Bool {
        mode == .parts ? !Self.trimmed(info.baseName).isEmpty : useGeneratedName || !Self.trimmed(name).isEmpty
    }

    /// Guardar with Editar's codes and attributes: something changed (fields, codes or attributes), the fields are
    /// valid, and changed attributes can be sent.
    public func canSave(codes: BarcodeEditDraft?, attributes: AttributeEditDraft? = nil) -> Bool {
        let attributesDirty = attributes?.isDirty == true
        guard !attributesDirty || attributes?.error == nil else { return false }
        return isDirty ? canSave : (codes?.isDirty == true || attributesDirty) && nameOK && piecesError == nil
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
    /// What Editar shows when a save (or archive) fails: SKU_TAKEN / BARCODE_TAKEN by their code, naming
    /// the product that has the SKU or the code; otherwise the API's Spanish. Never the message text.
    public static func message(for error: Error) -> String {
        if case .refused(let refusal) = error as? NetworkError, let owner = refusal.productName, !owner.isEmpty {
            switch refusal.code {
            case "SKU_TAKEN": return "Ese SKU ya es de «\(owner)»."
            case "BARCODE_TAKEN": return "Ese código ya es de «\(owner)»."
            default: break
            }
        }
        if case .refused(let refusal) = error as? NetworkError {
            let key = refusal.key.flatMap { $0.isEmpty ? nil : $0 }
            switch (refusal.code, key) {
            case ("NOT_A_MEDICATION", _):
                return "Este producto no es un medicamento: no tiene receta, controlado ni presentación."
            case ("ATTRIBUTE_KEY_DUPLICATE", let key?): return "El atributo «\(key)» está repetido."
            case ("ATTRIBUTE_INVALID", let key?): return "Revisa «\(key)»: el nombre lleva de 1 a 40 letras y el valor de 1 a 200."
            case ("ATTRIBUTE_INVALID", nil): return "Cada atributo necesita un nombre (hasta 40 letras) y un valor (hasta 200)."
            case ("ATTRIBUTE_LIMIT", _): return "Máximo 20 atributos por producto."
            case ("PRODUCT_ARCHIVED", _): return "Este producto está archivado: ya no se edita."
            default: break
            }
        }
        return (error as? NetworkError)?.errorDescription ?? "No se pudo guardar el producto"
    }
}
