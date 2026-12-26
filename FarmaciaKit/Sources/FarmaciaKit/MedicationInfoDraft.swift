import Foundation

// MARK: - Información del medicamento (Nuevo producto)
//
// Board: docs/design/boards/NewProduct.dc.html. POST /products (farmacia-ops products.service.ts
// CreateProductInput) stores the card as:
//   - `medication` { name, form, route, strength, activeIngredients: [{ name, concentrationValue?, concentrationUnit? }] }:
//     the MedicationDefinition, found or created. Sent only with a named principio, forma and vía (as the web's
//     AddProductScreen); strength is composed from the doses ("500mg/65mg") like the web, since nothing on the
//     card asks for it.
//   - `labName` (found or created), `searchAliases` (marcas conocidas), `manualPresentation` (the "Se guarda como"
//     line: the box/count/unit has no structured field that matches the board's chips).
// Forma and vía use the API's FORM / ROUTE values (MedicationLabels), not the board's longer Spanish lists.

public struct MedicationInfoDraft: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public var name = ""
        /// One decimal number: a comma reads as a point, anything else is dropped.
        public var dose = "" {
            didSet {
                let kept = dose.replacingOccurrences(of: ",", with: ".").filter { $0.isASCII && ($0.isNumber || $0 == ".") }
                let parts = kept.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
                dose = parts.count > 2 ? "\(parts[0]).\(parts[1])" : kept
            }
        }
        public var unit = "mg"
    }

    public struct Body: Equatable, Sendable {
        public var medication: CreateProductRequest.Medication?
        public var labName: String?
        public var manualPresentation: String?
        public var searchAliases: [String]?
    }

    public static let doseUnits = ["mg", "g", "mcg", "ml", "mg/ml", "mg/5 ml", "UI", "%"]
    public static let boxes = ["Caja", "Frasco", "Tubo", "Sobre", "Blíster", "Pieza"]
    public static let presentationUnits = ["tabletas", "cápsulas", "ml", "g", "sobres", "piezas", "ampolletas"]

    private static let formUnit = [
        "TABLET": "tabletas", "CAPSULE": "cápsulas", "SUSPENSION": "ml", "SYRUP": "ml", "SOLUTION": "ml", "DROPS": "ml",
        "SPRAY": "ml", "CREAM": "g", "GEL": "g", "OINTMENT": "g", "INJECTION": "ampolletas", "SUPPOSITORY": "piezas",
        "PATCH": "piezas", "EFFERVESCENT_TABLET": "tabletas", "OVULE": "piezas", "POWDER": "g",
    ]
    private static let quick: [String: [Int]] = [
        "tabletas": [10, 14, 20, 30], "cápsulas": [10, 14, 20, 30], "ml": [15, 60, 100, 120], "g": [15, 30, 40, 60],
        "sobres": [1, 6, 10, 12], "piezas": [1, 2, 6, 10], "ampolletas": [1, 3, 5, 10],
    ]

    /// What "Detectar del nombre" filled (MedicationSuggestion); a field's mark goes when the user edits it.
    public enum Detected: Hashable, Sendable { case principios, form, route }
    public internal(set) var detected: Set<Detected> = []
    /// The suggestion was MEDIUM: "verifícalo".
    public internal(set) var detectedNeedsCheck = false

    public var rows = [Row()] {
        didSet { if rows != oldValue { detected.remove(.principios) } }
    }
    /// FORM / ROUTE raw values; "" = sin especificar.
    /// A new forma drops a unit picked by hand: the presentación follows the new one.
    public var form = "" {
        didSet { if form != oldValue { unitPick = ""; detected.remove(.form) } }
    }
    public var route = "" {
        didSet { if route != oldValue { detected.remove(.route) } }
    }
    /// One of `boxes`; "" = none.
    public var box = ""
    /// Units per presentación, up to 4 digits.
    public var count = "" {
        didSet { count = String(count.filter { $0.isASCII && $0.isNumber }.prefix(4)) }
    }
    /// "" = the forma's unit.
    public var unitPick = ""
    public var lab = ""
    /// Comma separated.
    public var brands = ""

    /// A presentación the chips can't build (Editar loading an older product): saved as is while no box or count
    /// is picked; the chips win once one is.
    public var presentationText = ""

    public init() {}

    /// Editar: the card as the product has it. The presentación (pass the product's `manualPresentation`) goes back
    /// into the chips only when they rebuild exactly that text; otherwise it stays as `presentationText`.
    public init(loading definition: MedicationDefinitionSummary?, presentation: String?, labName: String?,
                aliases: [String]?) {
        if let definition {
            let loaded = definition.ingredients.map { ingredient in
                var row = Row()
                row.name = ingredient.name
                row.dose = ingredient.concentrationValue.map {
                    $0.formatted(.number.grouping(.never).precision(.fractionLength(0...4)).locale(Locale(identifier: "en_US")))
                } ?? ""
                if let unit = ingredient.concentrationUnit, !unit.isEmpty { row.unit = unit }
                return row
            }
            rows = loaded.isEmpty ? [Row()] : loaded
            form = definition.form
            route = definition.route
        }
        lab = labName ?? ""
        brands = (aliases ?? []).joined(separator: ", ")
        let text = Self.trimmed(presentation ?? "")
        guard !text.isEmpty else { return }
        for box in [""] + Self.boxes {
            var chips = self
            chips.box = box
            let prefix = box.isEmpty ? "" : "\(box) c/"
            if text != box {
                guard text.hasPrefix(prefix) else { continue }
                let amount = text.dropFirst(prefix.count).split(separator: " ", maxSplits: 1)
                chips.count = amount.first.map(String.init) ?? ""
                if amount.count == 2 {
                    guard Self.presentationUnits.contains(String(amount[1])) else { continue }
                    chips.unitPick = String(amount[1])
                }
            }
            if chips.presentation == text {
                // A picked unit that is the forma's own reads as "follow the forma".
                if chips.unitPick == Self.formUnit[form] { chips.unitPick = "" }
                self = chips
                return
            }
        }
        presentationText = text
    }

    /// The card's text fields, for the form's keyboard ‹ › walk.
    public enum Field: Hashable, Sendable {
        case name(UUID), dose(UUID), count, lab, brands
    }

    /// Top to bottom: each principio's name and dose, then cantidad, laboratorio, marcas.
    public var fieldOrder: [Field] { rows.flatMap { [Field.name($0.id), .dose($0.id)] } + [.count, .lab, .brands] }

    public mutating func addRow() { rows.append(Row()) }

    /// The card always keeps one row to type in.
    public mutating func remove(id: UUID) {
        rows.removeAll { $0.id == id }
        if rows.isEmpty { rows = [Row()] }
    }

    /// Tapping the picked box again clears it.
    public mutating func toggleBox(_ box: String) { self.box = self.box == box ? "" : box }

    /// The picked unit, else the forma's; setting "" goes back to the forma's.
    public var presentationUnit: String {
        get { unitPick.isEmpty ? Self.formUnit[form] ?? "" : unitPick }
        set { unitPick = newValue }
    }

    public var quickCounts: [Int] { Self.quick[presentationUnit] ?? [10, 20, 30, 60] }

    /// "Caja c/20 tabletas", "20 tabletas" or "Caja"; nil when neither a count nor a box is set.
    public var presentation: String? {
        guard !count.isEmpty else {
            let text = Self.trimmed(presentationText)
            return box.isEmpty ? (text.isEmpty ? nil : text) : box
        }
        let amount = [count, presentationUnit].filter { !$0.isEmpty }.joined(separator: " ")
        return box.isEmpty ? amount : "\(box) c/\(amount)"
    }

    public var preview: String { presentation ?? "Sin especificar" }

    private var namedRows: [Row] { rows.filter { !Self.trimmed($0.name).isEmpty } }

    private static func doseValue(_ row: Row) -> Decimal? {
        Decimal(string: row.dose, locale: Locale(identifier: "en_US_POSIX")).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Every named principio has a dose above zero (the definition's strength is built from them).
    private var principiosComplete: Bool { !namedRows.isEmpty && namedRows.allSatisfy { Self.doseValue($0) != nil } }

    /// Empty among principio activo, forma, vía, presentación, laboratorio and marcas.
    public var gapCount: Int {
        [!principiosComplete, form.isEmpty, route.isEmpty, presentation == nil, Self.trimmed(lab).isEmpty,
         Self.trimmed(brands).isEmpty].filter { $0 }.count
    }

    public var gapLabel: String? {
        switch gapCount {
        case 0: nil
        case 1: "FALTA 1"
        case let n: "FALTAN \(n)"
        }
    }

    public var isEmpty: Bool { gapCount == 6 }

    /// The header line: "Paracetamol 500 mg · Tableta · Oral · Caja c/20 tabletas · Genomma".
    public var summary: String {
        guard !isEmpty else { return "Sin datos · principio activo, forma, vía y más" }
        let ingredients = namedRows.map { row in
            Self.trimmed(row.name) + (row.dose.isEmpty ? "" : " \(row.dose) \(row.unit)")
        }.joined(separator: " + ")
        return [ingredients, form.isEmpty ? "" : MedicationLabels.form(form), route.isEmpty ? "" : MedicationLabels.route(route),
                presentation ?? "", Self.trimmed(lab)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The create's fields. `known` turns a name typed by an alias or in another case into the list's name, so the
    /// API finds that ingredient instead of creating a twin; a principio typed twice is sent once.
    public func body(known: [ActiveIngredient] = []) -> Body {
        let brandList = brands.split(separator: ",").map { Self.trimmed(String($0)) }.filter { !$0.isEmpty }
        let lab = Self.trimmed(lab)
        return Body(medication: medication(known: known), labName: lab.isEmpty ? nil : lab,
                    manualPresentation: presentation, searchAliases: brandList.isEmpty ? nil : brandList)
    }

    /// The card is sent only under a medication category (nil with no category or no category list).
    public func body(categoryId: String?, in tree: CategoryTree?, known: [ActiveIngredient] = []) -> Body? {
        tree?.isMedication(categoryId) == true ? body(known: known) : nil
    }

    private func medication(known: [ActiveIngredient]) -> CreateProductRequest.Medication? {
        // No dose = an empty strength, which would make "500" and "650" one definition (Editar's link refuses it too).
        guard !form.isEmpty, !route.isEmpty, principiosComplete else { return nil }
        var seen = Set<String>()
        let ingredients = namedRows.compactMap { row -> CreateProductRequest.Medication.Ingredient? in
            let typed = Self.trimmed(row.name)
            let name = MedicationLink.known(typed, in: known)?.name ?? typed
            guard seen.insert(MedicationLink.fold(name)).inserted else { return nil }
            return .init(name: name, concentrationValue: Self.doseValue(row), concentrationUnit: row.unit)
        }
        guard !ingredients.isEmpty else { return nil }
        let strength = ingredients.compactMap { i in i.concentrationValue.map { "\($0)\(i.concentrationUnit ?? "")" } }
            .joined(separator: "/")
        let name = [ingredients.map(\.name).joined(separator: " + "), strength, MedicationLabels.form(form)]
            .filter { !$0.isEmpty }.joined(separator: " ")
        return .init(name: name, form: form, route: route, strength: strength, activeIngredients: ingredients)
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
}
