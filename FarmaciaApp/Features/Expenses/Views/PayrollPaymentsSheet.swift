import SwiftUI
import FarmaciaKit

/// A payroll row of Gastos opens this: who was paid that week. Each one opens Editar gasto.
struct PayrollPaymentsSheet: View {
    let model: GastosViewModel
    let rowId: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editing: ExpenseEditDraft?
    @State private var isMarking = false
    private let network = NetworkMonitor.shared

    private var row: ExpenseMonth.Row? { model.payrollRow(id: rowId) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let row {
                    VStack(alignment: .leading, spacing: DS.Space.s4) {
                        Text(row.name).font(.subheadline).foregroundStyle(Color.ds.muted)
                        if case .failed(let message) = model.teamNames {
                            RetryCard(message: message) { Task { await model.loadTeamNames() } }
                        }
                        if case .loading = model.teamNames {
                            SkeletonCard(rows: row.payrollIds.count, hasFigure: true)
                        } else {
                            card(model.payments(row))
                        }
                        Text(model.canEditPayroll ? "Toca un pago para corregir el monto o la fecha."
                                                  : "Para corregir un pago, pídeselo al dueño o al contador.")
                            .font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                    .padding(DS.Space.gutterList)
                }
            }
            .background(Color.ds.paper)
            .navigationTitle("Pagos de nómina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let row, !row.owedPayrollIds.isEmpty { markPaidBar(row) }
            }
        }
        // With very large text, half the screen is only the button.
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isMarking)
        .sheet(item: $editing) { ExpenseEditSheet(model: model, draft: $0) }
        .task { await model.loadTeamNames() }
        // Its last payment was deleted.
        .onChange(of: row == nil) { _, isGone in if isGone { dismiss() } }
    }

    private func card(_ payments: [PayrollPayment]) -> some View {
        VStack(spacing: 0) {
            ForEach(payments) { payment in
                if payment.id != payments.first?.id { CardRule() }
                if model.canEditPayroll {
                    Button { editing = model.editDraft(paymentId: payment.id) } label: {
                        LinkRow(title: payment.name, detail: payment.detail, figure: payment.amountText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Editar el pago")
                } else {
                    LinkRow(title: payment.name, detail: payment.detail, figure: payment.amountText, opens: false)
                        .accessibilityElement(children: .combine)
                }
            }
        }
        .dsCardBackground()
    }

    private func markPaidBar(_ row: ExpenseMonth.Row) -> some View {
        let count = row.owedPayrollIds.count
        return PrimaryActionBar(title: count == 1 ? "Marcar el pendiente como pagado" : "Marcar los \(count) pendientes como pagados", doneTitle: "Pagado",
                                isSubmitting: isMarking, isDone: false, isReady: network.isConnected && !isMarking) {
            isMarking = true
            Task {
                await model.markPayrollPaid(row)
                dismiss() // How it went shows over Gastos.
            }
        }
        .disabled(!network.isConnected || isMarking)
    }
}
