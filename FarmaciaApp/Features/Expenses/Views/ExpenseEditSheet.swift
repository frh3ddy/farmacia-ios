import SwiftUI
import FarmaciaKit

// MARK: - Editar gasto
//
// A row of Gastos opens this: name, amount, date and the months it counts in, or delete it.

struct ExpenseEditSheet: View {
    let model: GastosViewModel
    @State var draft: ExpenseEditDraft
    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false
    @State private var confirmDelete = false
    @State private var error: String?
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Nombre") {
                        TextField("Nombre", text: $draft.name).multilineTextAlignment(.trailing).focused($isTyping)
                    }
                    LabeledContent("Monto") {
                        TextField("$0.00", text: $draft.amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospaced())
                            .focused($isTyping)
                    }
                    if !draft.wasPaid { Toggle("Pagado", isOn: $draft.isPaid) }
                    DatePicker(draft.isPaid ? "Pagado el" : "Fecha", selection: day(\.date), in: .distantPast...(draft.isPaid ? .now : .distantFuture),
                               displayedComponents: .date)
                }
                Section("Meses en que cuenta") {
                    DatePicker("Del", selection: day(\.from), displayedComponents: .date)
                    DatePicker("Al", selection: day(\.to), displayedComponents: .date)
                    Text(draft.monthsHint).font(.footnote).foregroundStyle(Color.ds.muted)
                }
                if let error {
                    Section { StatusLabel(error, tone: .critical).font(.footnote) }
                }
                if draft.canDelete {
                    Section { Button("Eliminar gasto", role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(isSaving)
            .navigationTitle("Editar gasto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { run { await model.save(draft) } }.disabled(!draft.canSave || isSaving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { isTyping = false }
                }
            }
            .confirmationDialog("¿Eliminar \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) { run { await model.delete(draft) } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text(draft.deleteMessage)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
    }

    /// Runs one action; it answers what went wrong, or nil to close.
    private func run(_ action: @escaping () async -> String?) {
        isTyping = false
        isSaving = true
        Task {
            error = await action()
            isSaving = false
            if error == nil { dismiss() }
        }
    }

    private func day(_ field: WritableKeyPath<ExpenseEditDraft, StoreDay>) -> Binding<Date> {
        Binding(get: { PaySheet.date(from: draft[keyPath: field]) }, set: { draft[keyPath: field] = StoreDay.today(now: $0) })
    }
}
