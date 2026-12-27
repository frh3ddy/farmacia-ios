import SwiftUI
import FarmaciaKit

/// The forms of Yastás, each with its own draft.
enum YastasSheet: Identifiable {
    case withdrawal(String)
    case load(String)
    case transfer(YastasTransferDraft)
    case opening(String)
    case commission(String)

    var id: String {
        switch self {
        case .withdrawal: "withdrawal"
        case .load: "load"
        case .transfer: "transfer"
        case .opening: "opening"
        case .commission: "commission"
        }
    }

    @MainActor @ViewBuilder
    func form(_ model: YastasViewModel) -> some View {
        switch self {
        case .withdrawal(let store): YastasWithdrawalSheet(model: model, draft: .init(locationId: store))
        case .load(let store): YastasLoadSheet(model: model, draft: .init(locationId: store))
        case .transfer(let draft): YastasTransferSheet(model: model, draft: draft)
        case .opening(let store): YastasOpeningSheet(model: model, storeId: store)
        case .commission(let store): YastasCommissionSheet(model: model, draft: .init(locationId: store, today: .today()))
        }
    }
}

private struct YastasWithdrawalSheet: View {
    let model: YastasViewModel
    @State var draft: YastasWithdrawalDraft

    var body: some View {
        YastasFormSheet(title: "Registrar retiro", amountTitle: "Efectivo entregado", amount: $draft.amountText, isReady: draft.request != nil,
                        save: { await model.save(draft.request, to: .yastasWithdrawal, toast: draft.toast) }) { focus in
            SectionHeader("Referencia")
            DSCard {
                TextField("Referencia", text: $draft.reference, prompt: Text("Folio del ticket (opcional)"))
                    .formField(YastasField.text, focus: focus)
            }
            Text("Es el efectivo que le diste al cliente. No se registra en Square.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }
}

private struct YastasLoadSheet: View {
    let model: YastasViewModel
    @State var draft: YastasLoadDraft

    var body: some View {
        YastasFormSheet(title: "Registrar recarga", amountTitle: "Saldo recargado", amount: $draft.amountText, isReady: draft.request != nil,
                        save: { await model.save(draft.request, to: .yastasLoad, toast: draft.toast) }) { _ in
            Text("Es el saldo que le compraste a Yastás para esta sucursal, tal como aparece en su portal. Aquí solo se registra.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }
}

private struct YastasTransferSheet: View {
    let model: YastasViewModel
    @State var draft: YastasTransferDraft

    var body: some View {
        YastasFormSheet(title: "Transferir saldo", amountTitle: "Monto", amount: $draft.amountText, isReady: draft.request != nil,
                        save: { await model.save(draft.request, to: .yastasTransfer, toast: draft.toast, notFound: draft.missingWalletText) }) { _ in
            SectionHeader("A qué sucursal")
            DSCard {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    ForEach(draft.stores) { store in
                        if store.id != draft.stores.first?.id { Divider() }
                        Button { draft.toLocationId = store.id } label: {
                            HStack {
                                Text(store.name).foregroundStyle(Color.ds.ink)
                                Spacer()
                                if draft.toLocationId == store.id { Image(systemName: "checkmark").foregroundStyle(Color.ds.ink) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(draft.toLocationId == store.id ? .isSelected : [])
                    }
                }
            }
            Text(draft.hint)
                .font(.footnote).foregroundStyle(draft.isOverBalance ? Tone.critical.color : Color.ds.muted)
        }
    }
}

private struct YastasOpeningSheet: View {
    let model: YastasViewModel
    let storeId: String
    @State private var draft = YastasOpeningDraft()

    var body: some View {
        YastasFormSheet(title: "Saldo inicial", amountTitle: "Saldo en Yastás", amount: $draft.amountText, isReady: draft.request != nil,
                        save: { await model.save(draft.request, to: .yastasOpeningBalance(locationId: storeId), toast: "Saldo inicial registrado.",
                                              conflict: YastasOpeningDraft.conflictText) }) { _ in
            Text("Escribe el saldo que muestra hoy el portal de Yastás para esta sucursal. Se hace una sola vez y no se puede cambiar.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }
}

private struct YastasCommissionSheet: View {
    let model: YastasViewModel
    @State var draft: YastasCommissionDraft

    var body: some View {
        YastasFormSheet(title: "Registrar comisión", amountTitle: "Comisión reportada", amount: $draft.amountText, isReady: draft.request != nil,
                        save: { await model.save(draft.request, to: .createYastasCommission, toast: draft.toast) }) { focus in
            SectionHeader("Periodo del reporte")
            DSCard {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    DatePicker("Del", selection: day(\.from), in: ...Date.now, displayedComponents: .date)
                    Divider()
                    DatePicker("Al", selection: day(\.to), in: ...Date.now, displayedComponents: .date)
                    if let problem = draft.problem {
                        Text(problem).font(.footnote).foregroundStyle(Tone.critical.color)
                    }
                }
            }
            SectionHeader("Notas")
            DSCard {
                TextField("Notas", text: $draft.notes, prompt: Text("Opcional"))
                    .formField(YastasField.text, focus: focus)
            }
        }
    }

    private func day(_ field: WritableKeyPath<YastasCommissionDraft, StoreDay>) -> Binding<Date> {
        Binding(get: { PaySheet.date(from: draft[keyPath: field]) }, set: { draft[keyPath: field] = StoreDay.today(now: $0) })
    }
}

// MARK: - Frame

enum YastasField: Hashable { case amount, text }

/// The frame they share, as Editar gasto: the amount first, the rest in cards, the ink button below.
private struct YastasFormSheet<Content: View>: View {
    let title: String
    let amountTitle: String
    @Binding var amount: String
    let isReady: Bool
    /// Nil when saved, else what went wrong.
    let save: () async -> String?
    @ViewBuilder let content: (FocusState<YastasField?>.Binding) -> Content

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: YastasField?
    @State private var isSaving = false
    @State private var error: String?
    private let network = NetworkMonitor.shared

    private var canSave: Bool { isReady && network.isConnected && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    if !network.isConnected {
                        Label("Sin conexión. Se registra cuando vuelva la señal.", systemImage: "wifi.slash")
                            .font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Tone.critical.color)
                    }
                    DSCard {
                        VStack(spacing: DS.Space.s2) {
                            Text(amountTitle).font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(Color.ds.muted)
                                .accessibilityHidden(true)
                            TextField("$0.00", text: $amount)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.largeTitle.monospaced().weight(.semibold))
                                .formField(YastasField.amount, focus: $focus)
                                .accessibilityLabel(amountTitle)
                        }
                    }
                    content($focus)
                }
                .padding(DS.Space.s5)
            }
            .background(Color.ds.paper)
            .disabled(isSaving)
            .formKeyboard(focus: $focus, order: FocusOrder([.amount, .text]))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focus == nil {
                    PrimaryActionBar(title: title, doneTitle: "Guardado", isSubmitting: isSaving, isDone: false, isReady: canSave, ink: true, action: submit)
                        .disabled(!canSave)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.disabled(isSaving) }
                // Reachable while typing, when the button below hides.
                ToolbarItem(placement: .confirmationAction) { Button("Guardar", action: submit).disabled(!canSave) }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
        .onAppear { focus = .amount }
    }

    private func submit() {
        guard canSave else { return }
        focus = nil
        isSaving = true
        Task {
            error = await save()
            isSaving = false
            if error == nil { dismiss() }
        }
    }
}
