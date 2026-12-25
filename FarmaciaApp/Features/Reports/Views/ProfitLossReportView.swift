import SwiftUI
import FarmaciaKit

// MARK: - Profit & Loss Report View

struct ProfitLossReportView: View {
    /// Every store after general expenses, instead of the session's store.
    let isWholeBusiness: Bool
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel: ReportsViewModel

    init(isWholeBusiness: Bool = false, period: DashboardPeriod = .thisMonth) {
        self.isWholeBusiness = isWholeBusiness
        _viewModel = StateObject(wrappedValue: ReportsViewModel(period: period))
    }

    private func rows(_ lines: [StatementLine]) -> some View {
        ForEach(lines, id: \.label) { line in
            PLRow(label: line.type.map { ExpenseType(rawValue: $0)?.displayName ?? $0 } ?? line.label,
                  value: line.amount, isTotal: false, isNegative: !line.adds, isGain: line.adds && line.label != lines.first?.label)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Date Range
                DateRangePicker(
                    startDate: $viewModel.startDate,
                    endDate: $viewModel.endDate
                ) {
                    loadReport()
                }
                .padding(.horizontal)

                if viewModel.isLoading {
                    ProgressView("Cargando...")
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if let report = viewModel.profitLossReport {
                    VStack(spacing: 0) {
                        // Revenue Section
                        PLSection(title: "Ingresos", color: .green) {
                            rows(report.revenue.lines)
                            PLRow(label: "Ingresos Totales", value: report.revenue.total, isTotal: true)
                        }

                        // COGS Section
                        PLSection(title: "Costo de Mercancía Vendida", color: .red) {
                            rows(report.costOfGoodsSold.lines)
                            PLRow(label: "Costo Total de Ventas", value: report.costOfGoodsSold.total, isTotal: true, isNegative: true)
                        }

                        // Gross Profit
                        PLSummaryRow(
                            label: "Ganancia Bruta",
                            value: report.grossProfit.amount,
                            subtitle: "\(formatPercent(report.grossProfit.marginPercent)) margen",
                            color: .blue
                        )

                        // Operating Expenses
                        PLSection(title: "Gastos Operativos", color: .orange) {
                            rows(report.operatingExpenses.lines)
                            if !report.operatingExpenses.generalLines.isEmpty {
                                Text("Gastos generales del negocio")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)
                                rows(report.operatingExpenses.generalLines)
                            }
                            PLRow(label: "Total de Gastos", value: report.operatingExpenses.total, isTotal: true, isNegative: true)
                        }

                        // Net Profit
                        PLSummaryRow(
                            label: "Ganancia Neta",
                            value: report.netProfit.amount,
                            subtitle: "\(formatPercent(report.netProfit.marginPercent)) margen",
                            color: ReportFormat.tone(report.netProfit.amount).color
                        )
                    }
                    .padding(.horizontal)
                } else {
                    emptyState
                }
            }
            .padding(.vertical)
        }
        .navigationTitle(isWholeBusiness ? "Ganancia del negocio" : "Pérdidas y Ganancias")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadReport() }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "Ocurrió un error")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.system(size: 50))
                .foregroundStyle(.secondary)
            Text("No hay datos de P&G")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private func loadReport() {
        Task {
            await viewModel.loadProfitLossReport(locationId: isWholeBusiness ? nil : authManager.currentLocation?.id)
        }
    }
}

struct PLSection<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(color)
                .padding(.top, 12)

            VStack(spacing: 4) {
                content()
            }
        }
    }
}

struct PLRow: View {
    let label: String
    let value: String
    let isTotal: Bool
    var isNegative: Bool = false
    /// A deduction inside a cost section (stock recovered), shown green as on the dashboard.
    var isGain: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .font(isTotal ? .subheadline.bold() : .subheadline)

            Spacer()

            Text(isNegative ? "(\(formatCurrency(value)))" : formatCurrency(value))
                .font(isTotal ? .subheadline.bold() : .subheadline)
                .foregroundStyle(isNegative ? Color.red : isGain ? Color.green : Color.primary)
        }
        .padding(.vertical, 4)
    }
}

struct PLSummaryRow: View {
    let label: String
    let value: String
    let subtitle: String
    let color: Color

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(formatCurrency(value))
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(color)
        }
        .padding()
        .background(color.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
        .padding(.vertical, 8)
    }
}
