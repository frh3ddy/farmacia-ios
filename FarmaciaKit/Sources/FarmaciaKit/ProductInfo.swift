import Foundation

// MARK: - Información del producto and the name built from parts (S38 #21 slice 5, owner only)
//
// farmacia-ops `PATCH /products/:id` takes `labId`/`labName`, `size`, `isSterile`, `pieces`, and `nameMode`
// WHOLE | PARTS with `baseName` + `nameParts` (a subset of brand, size, sterile, pieces). In PARTS the name is always
// built by the server (base → marca → medida → "Estéril" → "c/<piezas>"), so the app never sends `name` there.
// Medications keep the whole name and "Usar nombre generado": no parts, no product info.

public enum NameMode: String, Sendable, Equatable {
    case whole = "WHOLE"
    case parts = "PARTS"
}

/// The chosen parts of a built name. Raw values are the API's `nameParts`; `allCases` is the name's order.
public enum NamePart: String, CaseIterable, Sendable, Hashable {
    case brand, size, sterile, pieces

    public var label: String {
        switch self {
        case .brand: "Marca"
        case .size: "Medida"
        case .sterile: "Estéril"
        case .pieces: "Piezas"
        }
    }
}

/// What a product has of its info: the starting point of an edit.
public struct ProductInfo: Equatable, Sendable {
    public var brandName: String
    public var size: String
    public var isSterile: Bool
    public var pieces: Int?
    public var nameMode: NameMode
    public var baseName: String
    public var nameParts: Set<NamePart>

    public init(brandName: String = "", size: String = "", isSterile: Bool = false, pieces: Int? = nil,
                nameMode: NameMode = .whole, baseName: String = "", nameParts: Set<NamePart> = []) {
        self.brandName = brandName
        self.size = size
        self.isSterile = isSterile
        self.pieces = pieces
        self.nameMode = nameMode
        self.baseName = baseName
        self.nameParts = nameParts
    }
}

public enum ProductNameParts {
    /// The name the server builds: base, then each chosen part that has a value, in a fixed order.
    /// It's a preview; the server's name wins after saving.
    public static func build(base: String, parts: Set<NamePart>, brandName: String, size: String,
                             isSterile: Bool, pieces: Int?) -> String {
        var words = [base.trimmingCharacters(in: .whitespacesAndNewlines)]
        for part in NamePart.allCases where parts.contains(part) {
            switch part {
            case .brand: words.append(brandName)
            case .size: words.append(size)
            case .sterile: if isSterile { words.append("Estéril") }
            case .pieces: if let pieces, pieces > 0 { words.append("c/\(pieces)") }
            }
        }
        return words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
