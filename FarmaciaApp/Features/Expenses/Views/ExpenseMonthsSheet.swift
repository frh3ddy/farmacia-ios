import SwiftUI
import FarmaciaKit

// MARK: - Corregir meses
//
// A row of Gastos opens this: the months the payment counts in, with the pay sheet's date rows.

struct ExpenseMonthsSheet: View {
    let model: GastosViewModel
    @State var draft: ExpensePeriodDraft
    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(draft.name, value: draft.amountText).monospacedDigit()
                }
                Section("Meses en que cuenta") {
                    DatePicker("Del", selection: day(\.from), displayedComponents: .date)
                    DatePicker("Al", selection: day(\.to), displayedComponents: .date)
                    Text(draft.hint).font(.footnote).foregroundStyle(Color.ds.muted)
                    if let error { StatusLabel(error, tone: .critical).font(.footnote) }
                }
            }
            .navigationTitle("Corregir meses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { Task { await save() } }.disabled(!draft.canSave || isSaving)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        error = await model.correctMonths(draft)
        if error == nil { dismiss() }
    }

    private func day(_ field: WritableKeyPath<ExpensePeriodDraft, StoreDay>) -> Binding<Date> {
        Binding(get: { PaySheet.date(from: draft[keyPath: field]) }, set: { draft[keyPath: field] = StoreDay.today(now: $0) })
    }
}
