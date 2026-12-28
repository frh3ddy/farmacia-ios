import SwiftUI
import FarmaciaKit

// MARK: - Editar gasto
//
// A row of Gastos opens this: the same layout as Nuevo gasto (the board has no edit screen), plus Eliminar.

struct ExpenseEditSheet: View {
    let model: GastosViewModel
    @State var draft: ExpenseEditDraft
    private enum Field: Hashable { case amount, name }
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false
    @State private var confirmDelete = false
    @State private var error: String?
    private let network = NetworkMonitor.shared

    private var canSave: Bool { draft.canSave && network.isConnected && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    if !network.isConnected {
                        Label("Sin conexión. Los gastos se cambian cuando vuelva la señal.", systemImage: "wifi.slash")
                            .font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Tone.critical.color)
                    }
                    if draft.isPayroll {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text(draft.name).font(.headline).foregroundStyle(Color.ds.ink)
                            Text(draft.from.rangeText(to: draft.to)).font(.subheadline).foregroundStyle(Color.ds.muted)
                        }
                    }
                    amountCard
                    if !draft.isPayroll {
                        SectionHeader("Qué fue")
                        DSCard {
                            TextField("Qué fue", text: $draft.name)
                                .formField(Field.name, focus: $focusedField)
                        }
                    }
                    paidCard
                    if !draft.isPayroll { monthsCard }
                    if draft.canDelete { deleteButton }
                }
                .padding(DS.Space.s5)
            }
            .background(Color.ds.paper)
            .disabled(isSaving)
            .formKeyboard(focus: $focusedField, order: FocusOrder(draft.isPayroll ? [.amount] : [.amount, .name]))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focusedField == nil { bottomBar }
            }
            .navigationTitle(draft.isPayroll ? "Editar pago" : "Editar gasto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.disabled(isSaving) }
                // Reachable while typing, when the button below hides.
                ToolbarItem(placement: .confirmationAction) { Button("Guardar", action: save).disabled(!canSave) }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
    }

    // MARK: Cards

    private var amountCard: some View {
        DSCard {
            VStack(spacing: DS.Space.s2) {
                Text("Monto").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(Color.ds.muted)
                    .accessibilityHidden(true)
                TextField("$0.00", text: $draft.amountText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.largeTitle.monospaced().weight(.semibold))
                    .formField(Field.amount, focus: $focusedField)
                    .accessibilityLabel("Monto")
            }
        }
    }

    @ViewBuilder
    private var paidCard: some View {
        SectionHeader(draft.wasPaid ? "Pago" : "¿Ya se pagó?")
        DSCard {
            VStack(spacing: DS.Space.s4) {
                if !draft.wasPaid {
                    Picker("¿Ya se pagó?", selection: $draft.isPaid) {
                        Text("Ya está pagado").tag(true)
                        Text("Por pagar").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                DatePicker(draft.isPaid ? "Pagado el" : "Vence el", selection: day(\.date),
                           in: .distantPast...(draft.isPaid ? .now : .distantFuture), displayedComponents: .date)
            }
        }
    }

    @ViewBuilder
    private var monthsCard: some View {
        SectionHeader("Meses en que cuenta")
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                DatePicker("Del", selection: day(\.from), displayedComponents: .date)
                Divider()
                DatePicker("Al", selection: day(\.to), displayedComponents: .date)
                Text(draft.monthsHint).font(.footnote).foregroundStyle(Color.ds.muted)
            }
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) { confirmDelete = true } label: {
            Text(draft.isPayroll ? "Eliminar pago" : "Eliminar gasto")
                .font(.body.weight(.semibold))
                .foregroundStyle(Tone.critical.color)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .dsCardBackground()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!network.isConnected)
        .confirmationDialog("¿Eliminar \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) { run { await model.delete(draft) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(draft.deleteMessage)
        }
    }

    private var bottomBar: some View {
        PrimaryActionBar(title: "Guardar cambios", doneTitle: "Guardado", isSubmitting: isSaving, isDone: false,
                         isReady: canSave, action: save)
            .disabled(!canSave)
    }

    // MARK: Actions

    private func save() { run { await model.save(draft) } }

    /// Runs one action; it answers what went wrong, or nil to close.
    private func run(_ action: @escaping () async -> String?) {
        focusedField = nil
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
