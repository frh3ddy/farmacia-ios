import SwiftUI
import FarmaciaKit

// MARK: - Gastos (S21)
//
// The Gastos board: Por pagar on top (what's due now, one tap to pay), then one
// month of expenses with its totals, chips and rows. Every word and number comes
// from FarmaciaKit through `GastosViewModel`; this file only lays them out with
// the S0 tokens (docs/design/boards/Gastos.dc.html).

struct GastosView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = GastosViewModel()
    @State private var chip: ExpenseMonth.Chip = .all
    @State private var showAddExpense = false
    @State private var editing: ExpenseEditDraft?
    @State private var payroll: ExpenseMonth.Row?
    /// Another store to look at; nil is the app's.
    @State private var peekedStoreId: String?

    private var peek: StorePeek { authManager.storePeek(peekedStoreId, allowed: [.owner, .manager, .accountant]) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Group {
                    StorePeekPicker(peek: peek, selection: $peekedStoreId, action: "registrar o pagar")
                    if !peek.isReadOnly {
                        Text("Lo que registres aquí es gasto de \(model.storeName).")
                            .font(.footnote)
                            .foregroundStyle(Color.ds.muted)
                    }
                }
                .padding(.horizontal, DS.Space.gutterList)
                .padding(.top, DS.Space.s3)

                DueCard(model: model)
                MonthSection(model: model, chip: $chip) { row in
                    if row.canEdit { editing = model.editDraft(row) } else { payroll = row }
                }
            }
            .padding(.bottom, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .navigationTitle("Gastos")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            // Both work on the app's store.
            if !peek.isReadOnly {
                ToolbarItem(placement: .topBarTrailing) {
                    // S23: the board's "Recurrentes" pill, for everyone who sees Gastos (the manager reads it).
                    NavigationLink { RecurrentesView() } label: {
                        Label("Recurrentes", systemImage: "repeat").labelStyle(.titleAndIcon)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ToolbarAddButton("Agregar gasto") { showAddExpense = true }
                }
            }
        }
        .overlay(alignment: .bottom) { ToastBanner(text: model.toast, dismiss: model.dismissToast) }
        .animation(.default, value: model.toast)
        .sheet(isPresented: $showAddExpense, onDismiss: { Task { await model.reload() } }) {
            GastoNuevoView(role: authManager.currentEmployee?.role ?? .cashier,
                           storeId: authManager.currentLocation?.id ?? "",
                           storeName: model.storeName) { model.show($0) }
        }
        .sheet(isPresented: Binding(get: { model.draft != nil }, set: { if !$0 { model.closePay() } })) {
            PaySheet(model: model)
        }
        .sheet(item: $editing) { ExpenseEditSheet(model: model, draft: $0) }
        .sheet(item: $payroll) { PayrollPaymentsSheet(model: model, rowId: $0.id) }
        .pullToRefresh { await model.reload() }
        .onChange(of: authManager.currentLocation?.id) { peekedStoreId = nil }
        .task(id: peek) {
            model.configure(peek, locations: authManager.availableLocations)
            await model.reload()
        }
    }
}

// MARK: - Toast

struct ToastBanner: View {
    let text: String?
    let dismiss: () -> Void

    var body: some View {
        if let text {
            Button(action: dismiss) {
                Label(text, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.ds.paper)
                    .padding(DS.Space.s5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.bottom, DS.Space.s6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityHint("Toca para cerrar")
            .onAppear { UIAccessibility.post(notification: .announcement, argument: text) }
        }
    }
}
