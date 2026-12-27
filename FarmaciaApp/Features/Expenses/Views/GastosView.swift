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
    @State private var owedPayroll: ExpenseMonth.Row?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Lo que registres aquí es gasto de \(model.storeName).")
                    .font(.footnote)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.horizontal, DS.Space.gutterList)
                    .padding(.top, DS.Space.s3)

                DueCard(model: model)
                MonthSection(model: model, chip: $chip) { row in
                    if row.canEdit { editing = model.editDraft(row) } else { owedPayroll = row }
                }
                .confirmationDialog(owedPayroll?.name ?? "", isPresented: Binding(get: { owedPayroll != nil }, set: { if !$0 { owedPayroll = nil } }),
                                    titleVisibility: .visible, presenting: owedPayroll) { row in
                    Button("Marcar como pagada") { Task { await model.markPayrollPaid(row) } }
                    Button("Cancelar", role: .cancel) {}
                } message: { _ in
                    Text("Quedó registrada como por pagar. Ya cuenta en los gastos del mes: esto solo cambia si está pagada.")
                }
            }
            .padding(.bottom, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .navigationTitle("Gastos")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // S23: the board's "Recurrentes" pill, for everyone who sees Gastos (the manager reads it).
                NavigationLink { RecurrentesView() } label: {
                    Label("Recurrentes", systemImage: "repeat").labelStyle(.titleAndIcon)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Agregar gasto", systemImage: "plus") { showAddExpense = true }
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
        .pullToRefresh { await model.reload() }
        .task(id: authManager.currentLocation?.id) {
            _ = model.configure(role: authManager.currentEmployee?.role, store: authManager.currentLocation,
                                locations: authManager.availableLocations)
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
