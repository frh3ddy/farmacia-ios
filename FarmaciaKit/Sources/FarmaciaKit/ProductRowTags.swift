import Foundation

// MARK: - Product Row Tags
//
// Productos' board shows a product as its base name plus small tag chips ("Gasa" · 10x10 cm · Estéril · 10 pz,
// "Aspirina" · 500 mg · Efervescente · 10 tab). The tags come from the product's own fields, or a medicine's
// from its definition ("Paracetamol + Cafeína" · 500 mg + 65 mg · Caja c/20 tabletas); a migrated product with only a
// whole name has none, and that name shows as is.

public struct ProductRowTags: Equatable, Sendable {
    public struct Input: Codable, Equatable, Sendable {
        public var baseName: String?
        public var size: String?
        public var isSterile: Bool?
        public var pieces: Int?
        public var presentation: String?
        public var name: String?
        /// The name the server builds from the medication's fields.
        public var generatedName: String?
        public var medication: MedicationDefinitionSummary?

        public init(baseName: String?, size: String? = nil, isSterile: Bool? = nil, pieces: Int? = nil,
                    presentation: String? = nil, name: String? = nil, generatedName: String? = nil,
                    medication: MedicationDefinitionSummary? = nil) {
            self.baseName = baseName
            self.size = size
            self.isSterile = isSterile
            self.pieces = pieces
            self.presentation = presentation
            self.name = name
            self.generatedName = generatedName
            self.medication = medication
        }

        /// CachedProduct's copy; nil when the name stays whole, as most do.
        public var cacheData: Data? { ProductRowTags.make(self) == nil ? nil : try? JSONEncoder().encode(self) }

        public init?(cacheData: Data?) {
            guard let cacheData, let input = try? JSONDecoder().decode(Self.self, from: cacheData) else { return nil }
            self = input
        }
    }

    public let title: String
    public let tags: [String]

    public init(title: String, tags: [String]) {
        self.title = title
        self.tags = tags
    }

    /// nil when there's nothing captured to split: the caller shows the full name.
    public static func make(_ input: Input) -> ProductRowTags? {
        if let medication = input.medication { return medicine(medication, input) }
        guard let title = clean(input.baseName) else { return nil }
        let tags = [clean(input.size), input.isSterile == true ? "Estéril" : nil, input.pieces.map { "\($0) pz" }].compactMap { $0 }
        return tags.isEmpty ? nil : ProductRowTags(title: title, tags: tags)
    }

    /// Only a name the server built from the medication is split. A migrated or typed one carries the brand and the
    /// count ("Atorvastatina 40 mg 20 Tab"), which the definition doesn't have: two boxes would read the same.
    private static func medicine(_ medication: MedicationDefinitionSummary, _ input: Input) -> ProductRowTags? {
        guard let name = clean(input.name), name == clean(input.generatedName), !medication.ingredients.isEmpty else { return nil }
        let doses = medication.ingredients.compactMap(\.dose)
        // A dose per ingredient or none: with one missing, "5 mg" wouldn't say whose it is.
        guard doses.isEmpty || doses.count == medication.ingredients.count else { return nil }
        // "Tableta 500mg — Caja c/20 tabletas": the part after the dash is the package.
        let package = input.presentation.flatMap { text in text.range(of: " — ").flatMap { clean(String(text[$0.upperBound...])) } }
        let form = MedicationLabels.form(medication.form)
        let saysForm = package?.localizedStandardContains(form) == true
        let tags = [doses.isEmpty ? nil : doses.joined(separator: " + "), saysForm ? nil : form, package].compactMap { $0 }
        return ProductRowTags(title: medication.ingredients.map(\.name).joined(separator: " + "), tags: tags)
    }

    private static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The barcode with its last five digits set apart (shown bold), the way staff match a box to a screen.
public struct BarcodeTail: Equatable, Sendable {
    public let head: String
    public let tail: String

    public static func split(_ code: String, tailLength: Int = 5) -> BarcodeTail {
        BarcodeTail(head: String(code.dropLast(tailLength)), tail: String(code.suffix(tailLength)))
    }
}

/// The store's name as a row's code line shows it: "Farmacia Lolita" → "Lolita", "Oriente" stays.
public enum StoreShortName {
    public static func of(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "farmacia "
        guard trimmed.lowercased().hasPrefix(prefix) else { return trimmed }
        let rest = trimmed.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? trimmed : rest
    }
}
