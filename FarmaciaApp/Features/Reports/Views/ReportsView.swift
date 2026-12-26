import SwiftUI
import FarmaciaKit

/// Board Reportes: each report with its main figure, the session store's this month (what it opens on).
struct ReportsView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var menu: ReportMenu?
    @State private var refresh = RefreshState()
    /// The store `menu` belongs to.
    @State private var storeId: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Recepciones and Horas pico: the server refuses the accountant.
    private var seesStockReports: Bool { authManager.isOwner || authManager.isManager }
    private var seesExpenses: Bool { [.owner, .accountant].contains(authManager.currentEmployee?.role) }

    var body: some View {
        AlertListScreen(title: "Reportes", intro: authManager.currentLocation.map { "Cifras de \($0.name)." } ?? "", reload: load) {
            if let note = refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }) {
                StatusLabel(note, tone: .caution)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }

            header("Dinero")
            row("Resultados", seesExpenses ? "Lo que vende, cuesta y deja la sucursal" : "Ventas, costo, ganancia en mercancía y merma",
                "chart.bar.xaxis", menu?.results) { ResultsView() }
                .dsCardBackground()

            header("Inventario")
            VStack(spacing: 0) {
                row("Valor del inventario", "Cuánto costó lo que hay, qué vence y desde cuándo está", "shippingbox", menu?.stock) { ValuationReportView() }
                if seesStockReports {
                    CardRule()
                    row("Recepciones", "Lo que llegó de cada proveedor", "arrow.down.circle", menu?.purchases) { ReceivingSummaryReportView() }
                }
            }
            .dsCardBackground()

            if seesStockReports {
                header("Ventas")
                row("Horas pico", "Pedidos por día y hora", "clock", nil) { BusyHoursReportView() }
                    .dsCardBackground()
            }

            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text(ReportMenu.movedTitle(authManager.currentEmployee?.role ?? .unknown))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                Text(ReportMenu.movedText(authManager.currentEmployee?.role ?? .unknown))
                    .font(.caption)
                    .foregroundStyle(Color.ds.ink2)
            }
            .padding(DS.Space.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.info.color.opacity(0.08), in: .rect(cornerRadius: DS.Radius.card))
            .accessibilityElement(children: .combine)
            .padding(.top, DS.Space.s6)
        }
        .task(id: authManager.currentLocation?.id) { await load() }
    }

    private func load() async {
        guard let store = authManager.currentLocation?.id else { return }
        if storeId != store {
            storeId = store
            menu = nil
            refresh = RefreshState()
        }
        let (start, end) = DashboardPeriod.thisMonth.days()
        do {
            let report: DashboardReport = try await APIClient.shared.request(
                endpoint: .dashboardReport, queryParams: ["startDate": start, "endDate": end, "locationId": store])
            guard store == authManager.currentLocation?.id else { return }
            menu = ReportMenu(report)
            refresh.finish([true])
        } catch {
            guard store == authManager.currentLocation?.id else { return }
            refresh.finish([NetworkError.isCancellation(error) ? nil : false])
        }
    }

    private func header(_ title: String) -> some View {
        SectionHeader(title)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
    }

    private func row<Screen: View>(_ title: String, _ detail: String, _ systemImage: String, _ figure: ReportMenu.Figure?,
                                   @ViewBuilder screen: @escaping () -> Screen) -> some View {
        NavigationLink(destination: screen) {
            MenuRow(title: title, detail: detail, systemImage: systemImage) {
                if let figure {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text(figure.text)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .monospacedDigit()
                            .foregroundStyle(figure.tone == .neutral ? Color.ds.ink : figure.tone.color)
                        Text(figure.detail)
                            .font(.caption2)
                            .foregroundStyle(Color.ds.muted)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack { ReportsView() }
        .environmentObject(AuthManager.shared)
}
