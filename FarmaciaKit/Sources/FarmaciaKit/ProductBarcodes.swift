import Foundation

// MARK: - Product barcodes (S38 #21 slice 3, Editar producto)
//
// GET /products/:id/barcodes (owner, manager) → `{ main: { code, since } | null,
// extra: [{ code, since, retiredAt: null }], retired: [{ code, since, retiredAt }] }`,
// dates as ISO strings. PUT (owner) takes `{ main: string | null, extra, retired }` and
// replaces the whole set; the main code is Square's upc, extra and retired are app only.
// Every product row carries `barcodes: [{ code, kind: 'EXTRA' | 'RETIRED' }]` so the
// scanner matches them offline. Board: farmacia-design boards/Editar.dc.html.

/// An extra or retired code on a product row (`kind` kept as the API's text, so an
/// unknown kind never fails the whole list).
public struct ProductBarcode: Codable, Equatable, Hashable, Sendable {
    public let code: String
    public let kind: String

    public init(code: String, kind: String) {
        self.code = code
        self.kind = kind
    }

    /// CachedProduct's encoded codes; nil when there are none.
    public static func cacheData(_ codes: [ProductBarcode]) -> Data? {
        codes.isEmpty ? nil : try? JSONEncoder().encode(codes)
    }

    public static func decode(cacheData: Data?) -> [ProductBarcode] {
        cacheData.flatMap { try? JSONDecoder().decode([ProductBarcode].self, from: $0) } ?? []
    }
}

public struct ProductBarcodes: Decodable, Equatable, Sendable {
    public struct Code: Decodable, Equatable, Sendable {
        public let code: String
        public let since: String
        public let retiredAt: String?

        public init(code: String, since: String, retiredAt: String?) {
            self.code = code
            self.since = since
            self.retiredAt = retiredAt
        }
    }

    public let main: Code?
    public let extra: [Code]
    public let retired: [Code]

    public init(main: Code?, extra: [Code], retired: [Code]) {
        self.main = main
        self.extra = extra
        self.retired = retired
    }
}

extension ProductBarcodes {
    /// What a product row carries (`barcodes`), for the cache after a PUT.
    public var rowCodes: [ProductBarcode] {
        extra.map { ProductBarcode(code: $0.code, kind: "EXTRA") } + retired.map { ProductBarcode(code: $0.code, kind: "RETIRED") }
    }
}

public struct ProductBarcodesResponse: Decodable, Sendable {
    public let data: ProductBarcodes
}

/// PUT /products/:id/barcodes. `main` is always sent, null when there is none.
public struct ProductBarcodesRequest: Encodable, Equatable, Sendable {
    public var main: String?
    public var extra: [String]
    public var retired: [String]

    public init(main: String?, extra: [String], retired: [String]) {
        self.main = main
        self.extra = extra
        self.retired = retired
    }

    private enum CodingKeys: String, CodingKey { case main, extra, retired }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(main, forKey: .main) // null, not left out: the API wants all three
        try c.encode(extra, forKey: .extra)
        try c.encode(retired, forKey: .retired)
    }
}

// MARK: - Draft

public struct BarcodeEditDraft: Equatable, Sendable {
    public enum Role: Equatable, Sendable { case main, extra, retired }

    public struct Row: Equatable, Identifiable, Sendable {
        public let code: String
        public var role: Role
        public let since: Date?
        public var retiredAt: Date?
        public var id: String { code }
    }

    public struct Actions: Equatable, Sendable {
        public let canMakeMain: Bool
        public let canRetire: Bool
        public let canRemove: Bool
        /// "Es el único código…" on the only code.
        public let note: String?
    }

    public enum NewCode: Equatable, Sendable {
        /// Still typing (fewer than 8 digits, or 9–11).
        case incomplete
        case refused(String)
        /// The code to look up and add, normalized.
        case ready(String)
    }

    /// Main first, then extra, then retired, each in the API's order (new ones last).
    public private(set) var rows: [Row]
    private let original: ProductBarcodesRequest

    public init(_ codes: ProductBarcodes) {
        func row(_ c: ProductBarcodes.Code, _ role: Role) -> Row {
            Row(code: c.code, role: role, since: StoreClock.date(c.since), retiredAt: c.retiredAt.flatMap(StoreClock.date))
        }
        rows = (codes.main.map { [row($0, .main)] } ?? []) + codes.extra.map { row($0, .extra) } + codes.retired.map { row($0, .retired) }
        original = Self.request(rows)
    }

    public var body: ProductBarcodesRequest { Self.request(rows) }

    private static func request(_ rows: [Row]) -> ProductBarcodesRequest {
        func codes(_ role: Role) -> [String] { rows.filter { $0.role == role }.map(\.code) }
        return ProductBarcodesRequest(main: codes(.main).first, extra: codes(.extra), retired: codes(.retired))
    }

    public var isDirty: Bool { body != original }
    public var mainCode: String? { body.main }

    /// Hacer principal: the old main becomes extra; a retired code stops being retired.
    public mutating func makeMain(_ code: String) {
        guard let row = rows.first(where: { $0.code == code }), row.role != .main else { return }
        demoteMain(to: .extra, now: nil)
        move(row.code, to: .main, retiredAt: nil)
    }

    /// Ya no llega (not the main): it still scans what's left on the shelf.
    public mutating func retire(_ code: String, now: Date = Date()) {
        guard rows.contains(where: { $0.code == code && $0.role == .extra }) else { return }
        move(code, to: .retired, retiredAt: now)
    }

    /// Quitar (not the main, never the only code).
    public mutating func remove(_ code: String) {
        guard rows.count > 1 else { return }
        rows.removeAll { $0.code == code && $0.role != .main }
    }

    /// Agregar código. As the new presentation (the board's default) it becomes main and
    /// the old main is retired; else it's extra. With no main yet it's the main either way.
    /// Call with a `.ready` code from `newCode`.
    public mutating func add(_ code: String, asNewPresentation: Bool, now: Date = Date()) {
        guard case .ready(let code) = newCode(code) else { return }
        let hasMain = rows.contains { $0.role == .main }
        if asNewPresentation || !hasMain { demoteMain(to: .retired, now: now) }
        rows.append(Row(code: code, role: asNewPresentation || !hasMain ? .main : .extra, since: now, retiredAt: nil))
        order()
    }

    /// What's typed or scanned: still typing, refused, or ready (8, 12, 13 or 14 digits,
    /// 0 + 13 → 13, not already in this product).
    public func newCode(_ typed: String) -> NewCode {
        let code = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard code.allSatisfy({ $0.isASCII && $0.isNumber }), code.count <= 14 else {
            return .refused("El código de barras debe tener 8, 12, 13 o 14 dígitos")
        }
        guard code.count == 8 || code.count >= 12 else { return .incomplete }
        let normalized = BarcodeLookup.newProductBarcode(code)
        if rows.contains(where: { $0.code == normalized }) { return .refused("Ese código ya está en este producto") }
        return .ready(normalized)
    }

    public func actions(for row: Row) -> Actions {
        if rows.count == 1 {
            return Actions(canMakeMain: false, canRetire: false, canRemove: false, note: "Es el único código. Agrega otro para cambiarlo.")
        }
        return Actions(canMakeMain: row.role != .main, canRetire: row.role == .extra, canRemove: row.role != .main, note: nil)
    }

    public static func tag(_ role: Role) -> String {
        switch role {
        case .main: "PRINCIPAL"
        case .extra: "ADICIONAL"
        case .retired: "YA NO LLEGA"
        }
    }

    /// "Desde 4 sep 2026"; retired: since it stopped arriving. The store's day (StoreClock).
    public static func meta(_ row: Row) -> String {
        func day(_ date: Date?) -> String { date.map { DisplayDate.day($0, timeZone: StoreClock.timeZone) } ?? "" }
        return row.role == .retired
            ? "Sigue escaneando lo que queda en anaquel · desde \(day(row.retiredAt ?? row.since))"
            : "Desde \(day(row.since))"
    }

    private mutating func demoteMain(to role: Role, now: Date?) {
        if let main = rows.first(where: { $0.role == .main }) { move(main.code, to: role, retiredAt: now) }
    }

    /// A code that changes kind goes last in its new group.
    private mutating func move(_ code: String, to role: Role, retiredAt: Date?) {
        guard let i = rows.firstIndex(where: { $0.code == code }) else { return }
        var row = rows.remove(at: i)
        row.role = role
        row.retiredAt = retiredAt
        rows.append(row)
        order()
    }

    /// Main, extra, retired; stable within each.
    private mutating func order() {
        let rank: [Role: Int] = [.main: 0, .extra: 1, .retired: 2]
        rows = rows.enumerated().sorted { (rank[$0.element.role]!, $0.offset) < (rank[$1.element.role]!, $1.offset) }.map(\.element)
    }
}

// MARK: - Taken code

public enum TakenCode: Equatable, Sendable {
    case free
    case taken(title: String, detail: String)

    public struct Candidate: Equatable, Sendable {
        public let id: String
        public let name: String
        public let createdAt: Date?

        public init(id: String, name: String, createdAt: Date?) {
            self.id = id
            self.name = name
            self.createdAt = createdAt
        }
    }

    public static let freeText = "No está en el catálogo · se agregará a este producto"

    /// Who has the code: another product among the scan's exact rows
    /// (`GET /products?search=<code>&exact=true`). A fuzzy fallback owns nothing. The scan
    /// leaves out archived products and another store's one-store products.
    public static func owner(of candidates: [Candidate], exactMatch: Bool?, thisProductId: String) -> Candidate? {
        guard exactMatch == true else { return nil }
        return candidates.first { $0.id != thisProductId }
    }

    /// The owner's line, with its stock (`GET /products/:id/stock`): "«name» · 12 uds en Oriente · creado el 19 nov".
    public static func make(owner: Candidate?, stock: [StoreStock], now: Date = Date()) -> TakenCode {
        guard let owner else { return .free }
        func units(_ n: Int) -> String { n == 1 ? "1 ud" : "\(n) uds" }
        let stocked = stock.filter { $0.quantity > 0 }.map { "\(units($0.quantity)) en \($0.locationName)" }
        var parts = ["«\(owner.name)»", stocked.isEmpty ? units(0) : stocked.joined(separator: ", ")]
        if let created = owner.createdAt {
            parts.append("creado el \(DisplayDate.shortDay(created, now: now, timeZone: StoreClock.timeZone))")
        }
        return .taken(title: "Este código ya es de otro producto", detail: parts.joined(separator: " · "))
    }
}
