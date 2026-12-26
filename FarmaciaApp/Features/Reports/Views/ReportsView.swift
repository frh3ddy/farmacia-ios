import SwiftUI

// MARK: - Reports View

struct ReportsView: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        List {
            // Sales & Profit Reports
            Section("Ventas y ganancias") {
                NavigationLink {
                    ResultsView()
                } label: {
                    reportRow(
                        title: "Resultados",
                        subtitle: "Ventas, costo, ganancia en mercancía y merma",
                        icon: "chart.bar.xaxis",
                        color: .green
                    )
                }

                if authManager.isOwner || authManager.isManager {
                    NavigationLink {
                        BusyHoursReportView()
                    } label: {
                        reportRow(
                            title: "Horas pico",
                            subtitle: "Pedidos por día y hora",
                            icon: "clock",
                            color: .blue
                        )
                    }
                }
            }

            // Inventory Reports
            Section("Inventario") {
                NavigationLink {
                    ValuationReportView()
                } label: {
                    reportRow(
                        title: "Valor del inventario",
                        subtitle: "Cuánto costó lo que hay en los estantes",
                        icon: "shippingbox",
                        color: .orange
                    )
                }

                if authManager.isOwner || authManager.isManager {
                    NavigationLink {
                        ReceivingSummaryReportView()
                    } label: {
                        reportRow(
                            title: "Recepciones",
                            subtitle: "Lo que llegó de proveedores y cuánto costó",
                            icon: "arrow.down.circle",
                            color: .teal
                        )
                    }
                }
            }
        }
        .navigationTitle("Reportes")
    }

    private func reportRow(title: String, subtitle: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ReportsView()
    }
    .environmentObject(AuthManager.shared)
}
