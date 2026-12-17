import Foundation

// MARK: - Product Row Tags
//
// Productos' board shows a product as its base name plus small tag chips ("Gasa" · 10x10 cm · Estéril · 10 pz,
// "Aspirina" · 500 mg · Efervescente · 10 tab). The tags come from the product's own fields; a migrated product
// with only a whole name has none, and the row shows that name as is.

public struct ProductRowTags: Equatable, Sendable {
    public struct Input: Sendable {
        public var baseName: String?
        public var strength: String?
        public var form: String?
        public var size: String?
        public var isSterile: Bool?
        public var pieces: Int?
        public var presentation: String?
        public var laboratory: String?

        public init(baseName: String?, strength: String? = nil, form: String? = nil, size: String? = nil,
                    isSterile: Bool? = nil, pieces: Int? = nil, presentation: String? = nil, laboratory: String? = nil) {
            self.baseName = baseName
            self.strength = strength
            self.form = form
            self.size = size
            self.isSterile = isSterile
            self.pieces = pieces
            self.presentation = presentation
            self.laboratory = laboratory
        }
    }

    public let title: String
    public let tags: [String]

    public init(title: String, tags: [String]) {
        self.title = title
        self.tags = tags
    }

    /// nil when there's no base name or nothing to tag: the caller shows the full name.
    public static func make(_ input: Input) -> ProductRowTags? {
        guard let title = clean(input.baseName) else { return nil }
        var tags: [String] = []
        if clean(input.strength) != nil {
            tags = [clean(input.strength), clean(input.form), clean(input.presentation) ?? clean(input.laboratory)].compactMap { $0 }
        } else {
            tags = [clean(input.size), input.isSterile == true ? "Estéril" : nil, input.pieces.map { "\($0) pz" }].compactMap { $0 }
        }
        let capped = Array(tags.prefix(3))
        return capped.isEmpty ? nil : ProductRowTags(title: title, tags: capped)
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
