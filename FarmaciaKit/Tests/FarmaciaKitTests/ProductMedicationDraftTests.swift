import Foundation
import Testing
@testable import FarmaciaKit

/// S38 slice 6b: a medication's own fields (presentación, receta, controlado) in the PATCH body the way
/// farmacia-ops takes them: only what changed, '' clears the manual presentación, never null.
struct ProductMedicationDraftTests {
    static let amoxi = ProductEditDraft.MedicationFields(presentation: "Caja especial", requiresPrescription: true,
                                                         isControlled: false)

    static func draft(_ medication: ProductEditDraft.MedicationFields? = amoxi) -> ProductEditDraft {
        ProductEditDraft(name: "Amoxicilina 500 mg", description: nil, categoryId: nil, sku: "A1", gtin: nil,
                         medication: medication)
    }

    private func json(_ body: ProductEditDraft.Body) throws -> NSDictionary {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as! NSDictionary
    }

    @Test("given a medication, should be one, without the non-medication info")
    func isMedication() {
        let d = Self.draft()
        #expect(d.isMedication)
        #expect(!d.supportsInfo)
        #expect(!Self.draft(nil).isMedication)
    }

    @Test("given nothing changed, should send nothing")
    func untouched() {
        let d = Self.draft()
        #expect(d.body == .init())
        #expect(!d.isDirty)
    }

    @Test("given a new presentación, should send it trimmed and nothing else")
    func presentation() throws {
        var d = Self.draft()
        d.medication?.presentation = "  Caja c/20 tabletas "
        #expect(try json(d.body) == ["presentation": "Caja c/20 tabletas"])
        #expect(d.canSave)
    }

    @Test("given the presentación cleared, should send '' (the derived one comes back), never null")
    func clearsPresentation() throws {
        var d = Self.draft()
        d.medication?.presentation = "   "
        #expect(try json(d.body) == ["presentation": ""])
    }

    @Test("given only spaces added to the presentación, should send nothing")
    func whitespaceOnly() {
        var d = Self.draft()
        d.medication?.presentation = "Caja especial  "
        #expect(!d.isDirty)
    }

    @Test("given receta and controlado flipped, should send both and no presentación")
    func flags() throws {
        var d = Self.draft()
        d.medication?.requiresPrescription = false
        d.medication?.isControlled = true
        #expect(try json(d.body) == ["requiresPrescription": false, "isControlled": true])
    }

    @Test("given a flag flipped back, should send nothing")
    func flippedBack() {
        var d = Self.draft()
        d.medication?.isControlled = true
        d.medication?.isControlled = false
        #expect(!d.isDirty)
    }

    @Test("given a medication rename and a new presentación, should send both")
    func withName() throws {
        var d = Self.draft()
        d.name = "Amoxicilina 500 mg cápsulas"
        d.medication?.presentation = ""
        #expect(try json(d.body) == ["name": "Amoxicilina 500 mg cápsulas", "presentation": ""])
    }

    @Test("given a product that isn't a medication, should never send the medication fields")
    func notMedication() throws {
        var d = ProductEditDraft(name: "Gasa", description: nil, categoryId: nil, sku: "G1", gtin: nil,
                                 info: ProductInfo(), supportsInfo: true)
        d.info.size = "10x10 cm"
        #expect(try json(d.body) == ["size": "10x10 cm"])
    }
}
