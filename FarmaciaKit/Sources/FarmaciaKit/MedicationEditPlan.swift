import Foundation

// MARK: - Editar producto: the medication card's save (only this product changes)
//
// The card is MedicationInfoDraft loaded from the product (`init(loading:…)`). Its laboratorio, marcas and
// presentación are the product's own fields (PATCH /products/:id); only principios, forma and vía are the shared
// MedicationDefinition, and changing them never edits it: this product is re-pointed at one that matches.
//   1. `MedicationEditPlan(original:edited:linked:)`: nothing, wait (incomplete), or save `definition`.
//   2. POST /products/medication-definitions/match with `definition` (unwrapped) → MedicationMatchResponse.
//   3. `request(_:match:currentId:)`: the matched id ("Usar el existente") or the definition to find-or-create;
//      sent by `method`: PUT /products/:id/medication when linked, POST when the product has no definition yet.
// POST/PUT never rename: "generar nombre" is PATCH { useGeneratedName: true } after the link.
// Refusals by code: MedicationLink.message(for:) (CHANGED_MEANWHILE = retry).

public enum MedicationEditPlan: Equatable, Sendable {
    public enum Method: Equatable, Sendable { case post, put }

    case unchanged
    /// The principios, forma or vía changed but can't make a definition (a principio without dose, no forma or
    /// vía). Removing the info isn't offered, so Guardar waits.
    case incomplete
    case save(MedicationLinkRequest.Definition, Method)

    /// `linked` = the product has a definition now. `known` maps an alias typed in any case to the list's name.
    public init(original: MedicationInfoDraft, edited: MedicationInfoDraft, linked: Bool, known: [ActiveIngredient] = []) {
        guard Self.key(original) != Self.key(edited) else {
            self = .unchanged
            return
        }
        guard let med = edited.body(known: known).medication else {
            self = .incomplete
            return
        }
        // No name: the server names a new definition the way it names products (deriveName).
        let definition = MedicationLinkRequest.Definition(
            name: nil, form: med.form, route: med.route, strength: med.strength,
            ingredients: med.activeIngredients.map {
                .init(name: $0.name, activeIngredientId: nil, concentrationValue: $0.concentrationValue,
                      concentrationUnit: $0.concentrationUnit)
            })
        self = .save(definition, linked ? .put : .post)
    }

    /// The match's id when the server found one (nil when it is the product's own: nothing to do), else the
    /// definition for the server to find or create.
    public static func request(_ definition: MedicationLinkRequest.Definition, match: MedicationDefinitionSummary?,
                               currentId: String?) -> MedicationLinkRequest? {
        guard let match else { return MedicationLinkRequest(definition: definition) }
        return match.id == currentId ? nil : MedicationLinkRequest(definitionId: match.id)
    }

    /// The definition's part of the card, order, case, accents, spaces and "400.0" aside.
    private static func key(_ draft: MedicationInfoDraft) -> [String] {
        let rows = draft.rows.compactMap { row -> String? in
            let name = MedicationLinkDraft.fold(row.name)
            guard !name.isEmpty else { return nil }
            let dose = Decimal(string: row.dose, locale: Locale(identifier: "en_US_POSIX")).map { "\($0)" } ?? row.dose
            return [name, dose, row.unit].joined(separator: "|")
        }
        return rows.sorted() + [draft.form, draft.route]
    }
}

// MARK: - Editar's name icon: the name it fills in (a preview; the server's name wins after saving)

public enum GeneratedName {
    /// The server's `generatedName` while the definition part of the card is untouched, else ops `deriveName`
    /// (derived-naming.ts) on the edited card: names joined by "/", then "<value><unit>" joined by "/", then the
    /// forma. Nil when the card can't make a definition.
    public static func medication(original: MedicationInfoDraft, edited: MedicationInfoDraft, server: String?,
                                  known: [ActiveIngredient] = []) -> String? {
        if MedicationEditPlan(original: original, edited: edited, linked: true, known: known) == .unchanged,
           let server, !server.isEmpty { return server }
        guard let med = edited.body(known: known).medication else { return nil }
        let names = med.activeIngredients.map(\.name).joined(separator: "/")
        let doses = med.activeIngredients.compactMap { i -> String? in
            guard let value = i.concentrationValue, let unit = i.concentrationUnit else { return nil }
            return "\(value)\(unit)"
        }.joined(separator: "/")
        return [names, doses, MedicationLabels.form(med.form)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// A non-medicine: Por partes' name with every part (marca, medida, "Estéril", "c/<piezas>") that has a value.
    public static func product(base: String, info: ProductInfo) -> String {
        ProductNameParts.build(base: base, parts: Set(NamePart.allCases), brandName: info.brandName, size: info.size,
                               isSterile: info.isSterile, pieces: info.pieces)
    }
}
