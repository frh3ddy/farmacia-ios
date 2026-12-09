import Foundation
import Testing
@testable import FarmaciaKit

/// Nuevo producto's "Información del medicamento" card (docs/design/boards/NewProduct.dc.html).
struct MedicationInfoDraftTests {
    private func filled() -> MedicationInfoDraft {
        var draft = MedicationInfoDraft()
        draft.rows[0].name = " Paracetamol "
        draft.rows[0].dose = "500"
        draft.form = "TABLET"
        draft.route = "ORAL"
        return draft
    }

    @Test("given a new card, should start with one blank principio activo in mg and every field missing")
    func blank() {
        let draft = MedicationInfoDraft()
        #expect(draft.rows.count == 1 && draft.rows[0].name.isEmpty && draft.rows[0].unit == "mg")
        #expect(draft.gapCount == 6 && draft.gapLabel == "FALTAN 6" && draft.isEmpty)
        #expect(draft.summary == "Sin datos · principio activo, forma, vía y más")
    }

    @Test("given a dose typed with a comma or letters, should keep one decimal number")
    func doseSanitized() {
        var draft = MedicationInfoDraft()
        draft.rows[0].dose = "0,5 mg"
        #expect(draft.rows[0].dose == "0.5")
        draft.rows[0].dose = "1.2.3"
        #expect(draft.rows[0].dose == "1.2")
    }

    @Test("given a count typed, should keep at most 4 digits")
    func countSanitized() {
        var draft = MedicationInfoDraft()
        draft.count = "20 tabs 12345"
        #expect(draft.count == "2012")
    }

    @Test("given the last row removed, should leave one blank row rather than none")
    func removeLast() {
        var draft = filled()
        draft.addRow()
        #expect(draft.rows.count == 2 && draft.rows[1].name.isEmpty)
        draft.remove(id: draft.rows[1].id)
        draft.remove(id: draft.rows[0].id)
        #expect(draft.rows.count == 1 && draft.rows[0].name.isEmpty)
    }

    @Test("given no unit picked, the presentación unit should follow the forma", arguments: [
        ("TABLET", "tabletas"), ("CAPSULE", "cápsulas"), ("SYRUP", "ml"), ("CREAM", "g"), ("INJECTION", "ampolletas"),
        ("SUPPOSITORY", "piezas"), ("OTHER", ""), ("", ""),
    ])
    func unitFollowsForm(form: String, unit: String) {
        var draft = MedicationInfoDraft()
        draft.form = form
        #expect(draft.presentationUnit == unit)
        draft.presentationUnit = "sobres"
        #expect(draft.presentationUnit == "sobres")
        draft.presentationUnit = ""
        #expect(draft.presentationUnit == unit)
    }

    @Test("given a unit, should offer its quick counts; given none, the default ones")
    func quickCounts() {
        var draft = MedicationInfoDraft()
        #expect(draft.quickCounts == [10, 20, 30, 60])
        draft.form = "TABLET"
        #expect(draft.quickCounts == [10, 14, 20, 30])
        draft.unitPick = "ml"
        #expect(draft.quickCounts == [15, 60, 100, 120])
    }

    @Test("given a box, count and unit, should preview what is saved: «Caja c/20 tabletas»")
    func preview() {
        var draft = MedicationInfoDraft()
        #expect(draft.preview == "Sin especificar" && draft.presentation == nil)
        draft.toggleBox("Caja")
        #expect(draft.preview == "Caja" && draft.presentation == "Caja")
        draft.form = "TABLET"
        draft.count = "20"
        #expect(draft.preview == "Caja c/20 tabletas")
        draft.toggleBox("Caja")
        #expect(draft.box.isEmpty && draft.preview == "20 tabletas")
    }

    @Test("given some fields, should count the missing ones and sum up the filled ones")
    func gapsAndSummary() {
        var draft = filled()
        #expect(draft.gapCount == 3 && draft.gapLabel == "FALTAN 3")
        draft.rows[0].dose = ""
        #expect(draft.gapCount == 4)
        draft.rows[0].dose = "500"
        #expect(draft.summary == "Paracetamol 500 mg · Tableta · Oral")
        draft.count = "20"
        draft.lab = "Genomma"
        #expect(draft.gapLabel == "FALTA 1")
        #expect(draft.summary == "Paracetamol 500 mg · Tableta · Oral · 20 tabletas · Genomma")
        draft.brands = "Tempra"
        #expect(draft.gapCount == 0 && draft.gapLabel == nil)
    }

    @Test("given principio, forma and vía, should send a definition with the strength composed as the web does")
    func medication() throws {
        var draft = filled()
        draft.addRow()
        draft.rows[1].name = "Cafeína"
        draft.rows[1].dose = "65"
        let medication = try #require(draft.body().medication)
        #expect(medication == .init(
            name: "Paracetamol + Cafeína 500mg/65mg Tableta", form: "TABLET", route: "ORAL", strength: "500mg/65mg",
            activeIngredients: [.init(name: "Paracetamol", concentrationValue: 500, concentrationUnit: "mg"),
                                .init(name: "Cafeína", concentrationValue: 65, concentrationUnit: "mg")]))
    }

    @Test("given a principio without a dose, should send no definition (an empty strength would merge 500 and 650) and count the gap", arguments: ["", ".", "0"])
    func noDose(dose: String) {
        var draft = filled()
        draft.addRow()
        draft.rows[1].name = "Cafeína"
        draft.rows[1].dose = dose
        draft.lab = "Genomma"
        #expect(draft.body().medication == nil)
        #expect(draft.body().labName == "Genomma")
        #expect(draft.gapCount == 3)
    }

    @Test("given the forma changed, should drop the unit picked by hand and follow the new forma")
    func formResetsUnit() {
        var draft = MedicationInfoDraft()
        draft.form = "TABLET"
        draft.presentationUnit = "sobres"
        draft.form = "SYRUP"
        #expect(draft.presentationUnit == "ml")
        draft.presentationUnit = "g"
        draft.form = "SYRUP"
        #expect(draft.presentationUnit == "g")
    }

    @Test("given a medication category, should send the card; given another, none or no categories, nothing")
    func categoryGate() {
        let tree = CategoryTree([ProductCategory(id: "med", name: "Medicamentos", parentId: nil),
                                 ProductCategory(id: "cur", name: "Curación", parentId: nil)])
        var draft = MedicationInfoDraft()
        draft.lab = "Genomma"
        #expect(draft.body(categoryId: "med", in: tree)?.labName == "Genomma")
        #expect(draft.body(categoryId: "cur", in: tree) == nil)
        #expect(draft.body(categoryId: nil, in: tree) == nil)
        #expect(draft.body(categoryId: "med", in: nil) == nil)
    }

    @Test("given no principio, forma or vía, should send no definition", arguments: [\MedicationInfoDraft.form, \.route])
    func incomplete(missing: WritableKeyPath<MedicationInfoDraft, String>) {
        var draft = filled()
        draft[keyPath: missing] = ""
        #expect(draft.body().medication == nil)
        var unnamed = filled()
        unnamed.rows[0].name = "  "
        #expect(unnamed.body().medication == nil)
    }

    @Test("given a principio typed by an alias or in another case, should send the known name once")
    func knownIngredient() throws {
        var draft = filled()
        draft.rows[0].name = "acetaminofen"
        draft.addRow()
        draft.rows[1].name = "PARACETAMOL"
        draft.rows[1].dose = "500"
        let known = [ActiveIngredient(id: "p", name: "Paracetamol", aliases: ["Acetaminofén"])]
        let medication = try #require(draft.body(known: known).medication)
        #expect(medication.activeIngredients.map(\.name) == ["Paracetamol"])
    }

    @Test("given laboratorio, marcas and presentación, should send labName, searchAliases and manualPresentation")
    func productFields() {
        var draft = MedicationInfoDraft()
        draft.lab = "  Genomma Lab "
        draft.brands = "Tempra, , Tylenol ,"
        draft.toggleBox("Frasco")
        draft.count = "120"
        draft.unitPick = "ml"
        let body = draft.body()
        #expect(body.labName == "Genomma Lab")
        #expect(body.searchAliases == ["Tempra", "Tylenol"])
        #expect(body.manualPresentation == "Frasco c/120 ml")
        #expect(MedicationInfoDraft().body() == .init(medication: nil, labName: nil, manualPresentation: nil, searchAliases: nil))
    }

    @Test("given two principios, should walk name and dose of each, then cantidad, laboratorio and marcas")
    func fieldOrder() {
        var draft = MedicationInfoDraft()
        draft.addRow()
        let (a, b) = (draft.rows[0].id, draft.rows[1].id)
        #expect(draft.fieldOrder == [.name(a), .dose(a), .name(b), .dose(b), .count, .lab, .brands])
    }
}
