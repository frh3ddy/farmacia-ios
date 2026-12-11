import Foundation

// MARK: - Editar producto: what Guardar sends, in order
//
// Board: docs/design/boards/Editar.dc.html. One tap runs these steps (each only when something changed):
//   1. fields       PATCH /products/:id (ProductEditDraft, the info card's marca/medida/estéril/piezas, and the
//                   medication card's laboratorio as labName / labId '').
//   2. price        PATCH /products/:id/price (Editar precio's rules: PriceEditing).
//   3. codes        PUT /products/:id/barcodes.
//   4. medication   POST /products/medication-definitions/match first (before any write, it may ask "Usar el
//                   existente"), then POST (no definition yet) or PUT /products/:id/medication: only this product.
//   5. attributes   PUT /products/:id/attributes (the whole list), when the info card's differ from the product's.
//   6. presentation PATCH /products/:id { presentation } ('' drops the manual one); only for a medication, so after 4.
//   7. aliases      PATCH /products/:id/search-aliases { searchAliases } (replaces the list).
// The medication card for a product without a definition is sent only once principio (with dosis), forma and vía
// are there (as Nuevo producto); a linked one can't lose them, so Guardar waits.

public struct EditProductSave: Equatable, Sendable {
    public enum Step: Equatable, Sendable, CaseIterable {
        case fields, price, codes, medication, attributes, presentation, aliases

        var label: String {
            switch self {
            case .fields: "datos del producto"
            case .price: "precio"
            case .codes: "códigos de barras"
            case .medication: "medicamento"
            case .attributes: "atributos"
            case .presentation: "presentación"
            case .aliases: "marcas conocidas"
            }
        }
    }

    public var patch: ProductEditDraft.Body?
    public var price: Double?
    public var medication = MedicationEditPlan.unchanged
    public var attributes: ProductAttributesRequest?
    /// The manual presentación ("" = back to the derived one).
    public var presentation: String?
    /// A presentación typed on a product that isn't a medication yet: saved once the card has its definition.
    public var presentationWaits = false
    /// Step 6's PATCH body.
    public var presentationPatch: ProductEditDraft.Body? {
        presentation.map { var body = ProductEditDraft.Body(); body.presentation = $0; return body }
    }
    public var aliases: [String]?
    /// What keeps Guardar from saving, for the bar.
    public var problem: String?
    public private(set) var steps: [Step] = []

    public var hasChanges: Bool { !steps.isEmpty }
    public var canSave: Bool { hasChanges && problem == nil }

    /// `info`: Información del producto when its card shows. `attributes`: the product's (nil = not loaded: never
    /// PUT). `card`: Información del medicamento when it shows, `originalCard` as loaded; `linked` = has a definition.
    public init(draft: ProductEditDraft, info: NewProductInfoDraft?, attributes: [ProductAttribute]?,
                card: MedicationInfoDraft?, originalCard: MedicationInfoDraft, linked: Bool,
                price: Double?, currentPrice: Double?, canEditPrice: Bool, codesDirty: Bool, known: [ActiveIngredient] = []) {
        let draft = info.map(draft.applying) ?? draft
        var problems: [String] = []
        var body = draft.body
        if let card {
            let lab = Self.trimmed(card.lab)
            if lab != Self.trimmed(originalCard.lab) {
                if lab.isEmpty { body.labId = "" } else { body.labName = lab }
            }
            switch MedicationEditPlan(original: originalCard, edited: card, linked: linked, known: known) {
            case .incomplete where linked: problems.append("Completa el principio activo con su dosis, la forma y la vía")
            case .incomplete: holdsEdits = true
            case .unchanged: break
            case let plan: medication = plan
            }
            let shown = card.presentation ?? ""
            if shown != (originalCard.presentation ?? "") {
                if linked || medication != .unchanged { presentation = shown } else { presentationWaits = true; holdsEdits = true }
            }
            let brands = Self.list(card.brands)
            if brands != Self.list(originalCard.brands) { aliases = brands }
        }
        if body != ProductEditDraft.Body() {
            patch = body
            if draft.isDirty, !draft.canSave {
                problems.append(draft.piecesError ?? draft.gtinError ?? "Escribe el nombre del producto")
            }
        }
        if let info {
            if let error = info.error { problems.append(error) }
            if let attributes {
                if info.attributesChanged(from: attributes) { self.attributes = ProductAttributesRequest(attributes: info.attributes) }
            } else if !info.attributes.isEmpty {
                problems.append("No se cargaron los atributos: cierra y vuelve a abrir Editar")
            }
        }
        // By the cent: the money field's Decimal → Double round trip may be off by a hair.
        let cents = { (value: Double?) in value.map { ($0 * 100).rounded() } }
        if canEditPrice, cents(price) != cents(currentPrice) {
            if PriceEditing.canSave(newPrice: price, currentPrice: currentPrice) { self.price = price }
            else { problems.append("El precio debe ser mayor que cero") }
        }
        problem = problems.first
        steps = [patch != nil ? .fields : nil, self.price != nil ? .price : nil, codesDirty ? .codes : nil,
                 medication != .unchanged ? .medication : nil, self.attributes != nil ? .attributes : nil,
                 presentation != nil ? .presentation : nil, aliases != nil ? .aliases : nil].compactMap { $0 }
    }

    /// Cancelar asks first: something to save, or typed but not sent yet (a half-filled card, a presentación waiting).
    public var asksBeforeDiscarding: Bool { hasChanges || holdsEdits }
    private var holdsEdits = false

    /// The medication card's baseline once `step` saved: that step's part of `edited` becomes the original, so a
    /// retry after a later step failed sends only what's left (and the failure line doesn't list it again).
    public static func baseline(_ original: MedicationInfoDraft, edited: MedicationInfoDraft,
                                saved step: Step) -> MedicationInfoDraft {
        var card = original
        // A presentación as plain text: it reads the same whatever the forma (the chips follow it).
        func keepPresentation(_ text: String?) {
            card.box = ""
            card.count = ""
            card.unitPick = ""
            card.presentationText = text ?? ""
        }
        switch step {
        case .fields: card.lab = edited.lab
        case .medication:
            let shown = original.presentation
            card.rows = edited.rows
            card.form = edited.form
            card.route = edited.route
            keepPresentation(shown)
        case .presentation: keepPresentation(edited.presentation)
        case .aliases: card.brands = edited.brands
        case .price, .codes, .attributes: break
        }
        return card
    }

    /// A step failed: what was saved, what wasn't, then why.
    public static func failureMessage(saved: [Step], pending: [Step], reason: String) -> String {
        guard !saved.isEmpty else { return reason }
        return "Se guardó: \(saved.map(\.label).joined(separator: ", ")). "
            + "No se guardó: \(pending.map(\.label).joined(separator: ", ")). \(reason)"
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func list(_ s: String) -> [String] { s.split(separator: ",").map { trimmed(String($0)) }.filter { !$0.isEmpty } }
}
