import Foundation

// MARK: - Vincular a un medicamento (S38 #21 slice 7a, owner only)
//
// POST /products/:id/medication takes ONE of `{ definitionId }` (an existing MedicationDefinition) or
// `{ definition: { name?, form, route, strength, ingredients: [{ name | activeIngredientId, concentrationValue?,
// concentrationUnit? }] } }` (found or created by ingredients + strength + form + route). The product keeps its
// name and category. DELETE /products/:id/medication clears the link (and receta / controlado).
// Refusals by `code`: ALREADY_A_MEDICATION { definitionId }, DEFINITION_NOT_FOUND (404), DEFINITION_INVALID
// { field }, PRODUCT_ARCHIVED, and NOT_A_MEDICATION on unlink.
// Picker: GET /products/medication-definitions?q= → { data: [definition] } (max 20); GET
// /products/medication-options → { data: { forms, routes } }; GET /products/active-ingredients →
// { activeIngredients: [{ id, name, aliases }] } (filtered here).

public struct ActiveIngredient: Decodable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let aliases: [String]

    public init(id: String, name: String, aliases: [String]) {
        self.id = id
        self.name = name
        self.aliases = aliases
    }
}

public struct ActiveIngredientsResponse: Decodable, Sendable {
    public let activeIngredients: [ActiveIngredient]
}

public struct MedicationDefinitionSummary: Codable, Identifiable, Equatable, Hashable, Sendable {
    public struct Ingredient: Codable, Equatable, Hashable, Sendable {
        public let name: String
        public let concentrationValue: Double?
        public let concentrationUnit: String?
    }

    public let id: String
    public let name: String
    public let form: String
    public let route: String
    public let strength: String
    public let ingredients: [Ingredient]
    /// Products linked to it (GET /products/:id and the match endpoint); nil from an older server.
    public let productCount: Int?

    public init(id: String, name: String, form: String, route: String, strength: String, ingredients: [Ingredient],
                productCount: Int? = nil) {
        self.id = id
        self.name = name
        self.form = form
        self.route = route
        self.strength = strength
        self.ingredients = ingredients
        self.productCount = productCount
    }

    /// "Paracetamol 500 mg" per ingredient; the amount is left off when the definition has none.
    public var ingredientLines: [String] {
        ingredients.map { ingredient in
            guard let value = ingredient.concentrationValue else { return ingredient.name }
            let amount = value.formatted(.number.grouping(.never).precision(.fractionLength(0...4)).locale(Locale(identifier: "en_US")))
            return [ingredient.name, amount, ingredient.concentrationUnit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    /// "Tableta · Oral · 500 mg".
    public var detail: String {
        [MedicationLabels.form(form), MedicationLabels.route(route), strength].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

public struct MedicationDefinitionsResponse: Decodable, Sendable {
    public let data: [MedicationDefinitionSummary]
}

/// POST /products/medication-definitions/match (body: `MedicationLinkRequest.Definition`, unwrapped) →
/// `{ data: { definition | null } }`. The server owns the exact-match rule and creates nothing.
public struct MedicationMatchResponse: Decodable, Sendable {
    public struct Payload: Decodable, Sendable {
        public let definition: MedicationDefinitionSummary?
    }
    public let data: Payload
}

public struct MedicationOptionsResponse: Decodable, Sendable {
    public struct Payload: Decodable, Sendable {
        public let forms: [String]
        public let routes: [String]
    }
    public let data: Payload
}

/// Spanish for the API's FORM / ROUTE values (the same words ops and the web use).
public enum MedicationLabels {
    private static let formLabels: KeyValuePairs<String, String> = [
        "TABLET": "Tableta", "CAPSULE": "Cápsula", "SUSPENSION": "Suspensión", "SYRUP": "Jarabe", "CREAM": "Crema",
        "OINTMENT": "Ungüento", "GEL": "Gel", "INJECTION": "Inyección", "DROPS": "Gotas", "SPRAY": "Spray",
        "PATCH": "Parche", "SUPPOSITORY": "Supositorio", "INHALER": "Inhalador", "SOLUTION": "Solución", "OTHER": "Otro",
    ]
    private static let routeLabels: KeyValuePairs<String, String> = [
        "ORAL": "Oral", "TOPICAL": "Tópica", "INJECTABLE": "Inyectable", "OPHTHALMIC": "Oftálmica", "OTIC": "Ótica",
        "NASAL": "Nasal", "RECTAL": "Rectal", "VAGINAL": "Vaginal", "INHALED": "Inhalada", "SUBLINGUAL": "Sublingual",
        "OTHER": "Otra",
    ]

    /// The documented values, in the API's order: the lists to show when medication-options can't be loaded.
    public static let forms = formLabels.map(\.key)
    public static let routes = routeLabels.map(\.key)

    public static func form(_ raw: String) -> String { label(raw, in: formLabels) }
    public static func route(_ raw: String) -> String { label(raw, in: routeLabels) }

    /// A value the app doesn't know yet reads "Nebulizer liquid" rather than blank.
    private static func label(_ raw: String, in labels: KeyValuePairs<String, String>) -> String {
        if let known = labels.first(where: { $0.key == raw }) { return known.value }
        let words = raw.replacingOccurrences(of: "_", with: " ").lowercased()
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// The POST body: exactly one of the two is set (nil fields are left out of the JSON).
public struct MedicationLinkRequest: Encodable, Equatable, Sendable {
    public struct Definition: Encodable, Equatable, Sendable {
        public var name: String?
        public var form: String
        public var route: String
        public var strength: String
        public var ingredients: [Ingredient]
    }

    public struct Ingredient: Encodable, Equatable, Sendable {
        public var name: String?
        public var activeIngredientId: String?
        public var concentrationValue: Decimal?
        public var concentrationUnit: String?
    }

    public var definitionId: String?
    public var definition: Definition?
}

public struct MedicationLinkDraft: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case existing, new }

    public struct Ingredient: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let name: String
        /// Set when it was picked from the list; nil = a new name the API finds or creates.
        public let activeIngredientId: String?
        /// Typed cantidad ("" = none) and unidad.
        public var amount = ""
        public var unit = ""
    }

    /// The API takes 1 to 10 ingredients.
    public static let maxIngredients = 10

    public var mode: Mode = .existing
    public var picked: MedicationDefinitionSummary?
    /// Optional; empty = the name the API generates.
    public var name = ""
    /// FORM / ROUTE raw values; "" = not chosen.
    public var form = ""
    public var route = ""
    public var strength = ""
    /// Add with `add(_:)` / `add(name:matching:)` (they keep the cap and duplicates out); the rows' cantidad and
    /// unidad are edited in place.
    public var ingredients: [Ingredient] = []

    public init() {}

    public var canAddIngredient: Bool { ingredients.count < Self.maxIngredients }

    public mutating func add(_ ingredient: ActiveIngredient) {
        guard canAddIngredient, !ingredients.contains(where: { $0.activeIngredientId == ingredient.id }) else { return }
        ingredients.append(Ingredient(id: UUID(), name: ingredient.name, activeIngredientId: ingredient.id))
    }

    /// A typed name: an existing ingredient when it is its name or an alias (any case or accent), else a new one.
    public mutating func add(name: String, matching all: [ActiveIngredient]) {
        let typed = Self.fold(name)
        guard !typed.isEmpty else { return }
        if let known = Self.known(name, in: all) {
            add(known)
            return
        }
        guard canAddIngredient, !ingredients.contains(where: { Self.fold($0.name) == typed }) else { return }
        ingredients.append(Ingredient(id: UUID(), name: Self.trimmed(name), activeIngredientId: nil))
    }

    public mutating func remove(id: UUID) {
        ingredients.removeAll { $0.id == id }
    }

    public mutating func setAmount(_ amount: String, unit: String, for id: UUID) {
        guard let index = ingredients.firstIndex(where: { $0.id == id }) else { return }
        ingredients[index].amount = amount
        ingredients[index].unit = unit
    }

    /// The cantidad, when one is typed and it is a number above zero ("0,5" reads as 0.5).
    private static func amount(_ ingredient: Ingredient) -> Decimal? {
        let text = trimmed(ingredient.amount).replacingOccurrences(of: ",", with: ".")
        guard text.allSatisfy({ $0.isNumber || $0 == "." }), text.filter({ $0 == "." }).count <= 1,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0 else { return nil }
        return value
    }

    public func error(for ingredient: Ingredient) -> String? {
        guard !Self.trimmed(ingredient.amount).isEmpty, Self.amount(ingredient) == nil else { return nil }
        return "La cantidad de «\(ingredient.name)» debe ser un número mayor que cero"
    }

    /// What keeps a new definition from being sent, in the API's order (form, route, strength, ingredients).
    public var problem: String? {
        if form.isEmpty { return "Elige la forma farmacéutica" }
        if route.isEmpty { return "Elige la vía de administración" }
        if Self.trimmed(strength).isEmpty { return "Escribe la concentración, por ejemplo 500 mg" }
        if ingredients.isEmpty { return "Agrega al menos un principio activo" }
        return ingredients.lazy.compactMap(error(for:)).first
    }

    /// Nil until the mode's choice is complete.
    public var request: MedicationLinkRequest? {
        switch mode {
        case .existing:
            return picked.map { MedicationLinkRequest(definitionId: $0.id) }
        case .new:
            guard problem == nil else { return nil }
            let name = Self.trimmed(name)
            let rows = ingredients.map { row -> MedicationLinkRequest.Ingredient in
                let value = Self.amount(row)
                let unit = Self.trimmed(row.unit)
                return .init(name: row.activeIngredientId == nil ? row.name : nil,
                             activeIngredientId: row.activeIngredientId,
                             concentrationValue: value,
                             concentrationUnit: value == nil || unit.isEmpty ? nil : unit)
            }
            return MedicationLinkRequest(definition: .init(name: name.isEmpty ? nil : name, form: form, route: route,
                                                           strength: Self.trimmed(strength), ingredients: rows))
        }
    }

    /// Up to 6 ingredients whose name or an alias holds the query (any case or accent), in the API's order,
    /// minus the ones already added.
    public func suggestions(_ all: [ActiveIngredient], query: String) -> [ActiveIngredient] {
        let query = Self.fold(query)
        guard !query.isEmpty else { return [] }
        let added = Set(ingredients.compactMap(\.activeIngredientId))
        return Array(all.lazy
            .filter { !added.contains($0.id) && ([$0.name] + $0.aliases).contains { Self.fold($0).contains(query) } }
            .prefix(6))
    }

    /// The listed ingredient whose name or an alias is `name` (any case or accent).
    static func known(_ name: String, in all: [ActiveIngredient]) -> ActiveIngredient? {
        let typed = fold(name)
        return typed.isEmpty ? nil : all.first { ([$0.name] + $0.aliases).contains { fold($0) == typed } }
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    static func fold(_ s: String) -> String {
        trimmed(s).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}

public enum MedicationLink {
    public static let linkedToast = "Producto vinculado al medicamento"
    public static let unlinkedToast = "Se quitó el vínculo con el medicamento"

    /// The sheet's words for a refused link or unlink, by code (never the message); otherwise the API's Spanish.
    public static func message(for error: Error) -> String {
        if case .refused(let refusal) = error as? NetworkError {
            switch (refusal.code, refusal.field) {
            case ("DEFINITION_INVALID", "form"): return "Elige la forma farmacéutica."
            case ("DEFINITION_INVALID", "route"): return "Elige la vía de administración."
            case ("DEFINITION_INVALID", "strength"): return "Escribe la concentración, por ejemplo 500 mg."
            case ("DEFINITION_INVALID", "ingredients"):
                return "Revisa los principios activos: de 1 a 10, cada uno con nombre y, si lleva cantidad, mayor que cero."
            case ("DEFINITION_INVALID", _): return "Faltan datos del medicamento. Vuelve a elegirlo o a llenarlo."
            case ("DEFINITION_NOT_FOUND", _): return "Ese medicamento ya no existe. Búscalo de nuevo o crea uno."
            case ("ALREADY_A_MEDICATION", _): return "Este producto ya está vinculado a un medicamento."
            case ("NOT_A_MEDICATION", _): return "Este producto ya no está vinculado a un medicamento."
            case ("CHANGED_MEANWHILE", _): return "Alguien cambió este producto mientras lo editabas. Intenta de nuevo."
            default: break
            }
        }
        return ProductEditDraft.message(for: error)
    }

    /// Nil when the link is in place anyway: ALREADY_A_MEDICATION (a retry after a lost answer, or someone else
    /// linked it first) means re-fetch, not an error.
    public static func failure(linking error: Error) -> String? {
        code(error) == "ALREADY_A_MEDICATION" ? nil : message(for: error)
    }

    /// Nil when it is already unlinked (NOT_A_MEDICATION).
    public static func failure(unlinking error: Error) -> String? {
        code(error) == "NOT_A_MEDICATION" ? nil : message(for: error)
    }

    private static func code(_ error: Error) -> String? {
        if case .refused(let refusal) = error as? NetworkError { return refusal.code }
        return nil
    }
}
