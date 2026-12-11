import Foundation

// MARK: - Detectado del nombre
//
// farmacia-ops' cutover name parser: POST /products/parse-name { name } (Nuevo producto, owner or manager) and
// GET /products/:id/medication-suggestion (Editar, owner; 400 ALREADY_A_MEDICATION when linked) → `{ data: {
// suggestion | null } }`. null = the parser can't tell. CURATED (the per-item dataset) is always HIGH; NAME is the
// regex parser, MEDIUM = shaky (a second ingredient may be dropped). `presentation` and the *Options lists are
// not used: the presentación chips stay the owner's (see MedicationInfoDraft.apply).

public struct MedicationSuggestion: Decodable, Equatable, Sendable {
    public struct Ingredient: Decodable, Equatable, Sendable {
        public let name: String
        public let concentrationValue: Double?
        public let concentrationUnit: String?
        public let order: Int?
    }

    public let source: String
    public let ingredients: [Ingredient]
    public let form: String?
    public let route: String?
    public let brand: String?
    public let confidence: String

    /// Nuevo producto asks only under a medication category, for a name of 4+ characters, before the card is touched.
    public static func shouldParse(name: String, isMedication: Bool, cardEmpty: Bool) -> Bool {
        isMedication && cardEmpty && name.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4
    }
}

public struct MedicationSuggestionResponse: Decodable, Sendable {
    public struct Payload: Decodable, Sendable {
        public let suggestion: MedicationSuggestion?
    }
    public let data: Payload
}

extension MedicationInfoDraft {
    /// Fills only what is still empty, never what the user typed: the principios when no row has a name or a dose,
    /// forma / vía when unset and the value is on the card's list. Marks what it filled; false = nothing to fill.
    @discardableResult
    public mutating func apply(_ suggestion: MedicationSuggestion, known: [ActiveIngredient], forms: [String],
                               routes: [String]) -> Bool {
        var filled: Set<Detected> = []
        let suggested = suggestion.ingredients.enumerated()
            .sorted { ($0.element.order ?? $0.offset, $0.offset) < ($1.element.order ?? $1.offset, $1.offset) }
            .compactMap { item -> Row? in
                let ingredient = item.element
                let raw = ingredient.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { return nil }
                var row = Row()
                // The API sends "ibuprofeno": the list's spelling when known, else a capital first letter.
                row.name = MedicationLink.known(raw, in: known)?.name ?? raw.prefix(1).uppercased() + raw.dropFirst()
                row.dose = ingredient.concentrationValue.map {
                    $0.formatted(.number.grouping(.never).precision(.fractionLength(0...4)).locale(Locale(identifier: "en_US")))
                } ?? ""
                if let unit = ingredient.concentrationUnit, !unit.isEmpty { row.unit = unit }
                return row
            }
        if rowsUntouched, !suggested.isEmpty {
            rows = suggested
            filled.insert(.principios)
        }
        if form.isEmpty, let value = suggestion.form, forms.contains(value) {
            form = value
            filled.insert(.form)
        }
        if route.isEmpty, let value = suggestion.route, routes.contains(value) {
            route = value
            filled.insert(.route)
        }
        guard !filled.isEmpty else { return false }
        detected.formUnion(filled)
        detectedNeedsCheck = suggestion.confidence != "HIGH"
        return true
    }

    /// Editar's "Detectar del nombre": no principio, dose, forma or vía yet (lab, marcas, presentación don't count).
    public var canDetect: Bool { rowsUntouched && form.isEmpty && route.isEmpty }

    private var rowsUntouched: Bool {
        rows.allSatisfy { $0.name.trimmingCharacters(in: .whitespaces).isEmpty && $0.dose.isEmpty }
    }

    /// The card's badge while a detected field is untouched; MEDIUM reads "verifícalo".
    public var detectionLabel: String? {
        detected.isEmpty ? nil : detectedNeedsCheck ? "Detectado del nombre · verifícalo" : "Detectado del nombre"
    }
}
