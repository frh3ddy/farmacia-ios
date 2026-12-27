import SwiftUI
import FarmaciaKit

// MARK: - More View
//
// Board Mas. A hand-built "Más" tab standing in for iOS's automatic tab-bar overflow screen: that one is its own
// navigation controller, and pushed screens ended up with two stacked nav bars.

struct MoreView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var viewModel = MoreViewModel()
    /// A payment reminder was tapped.
    @State private var showsExpenses = false

    private var role: StaffRole { authManager.currentEmployee?.role ?? .unknown }
    private var storeCount: Int { authManager.availableLocations.count }

    var body: some View {
        NavigationStack {
            AlertListScreen(title: "Más", intro: "", reload: load) {
                NavigationLink { SettingsView() } label: { profile }
                    .buttonStyle(.plain)
                    .dsCardBackground()

                header("Dinero")
                VStack(spacing: 0) {
                    if authManager.canManageExpenses {
                        row("Gastos", "Por pagar y pagados", "creditcard", viewModel.bills) { GastosView() }
                        CardRule()
                        row("Nómina", "Turnos de Square y lo que se paga", "person.badge.clock", viewModel.onShift) { NominaView() }
                    }
                    if authManager.canViewReports {
                        if authManager.canManageExpenses { CardRule() }
                        row("Reportes", role == .accountant ? "Resultados y valor del inventario" : "Resultados, inventario, recepciones",
                            "doc.text.magnifyingglass") { ReportsView() }
                    }
                    if authManager.canManageExpenses || authManager.canViewReports { CardRule() }
                    row("Yastás", "Saldo, retiros y movimientos", "banknote") { YastasView() }
                }
                .dsCardBackground()

                if authManager.canManageEmployees {
                    header("Equipo")
                    row("Empleados", "Quién entra a la app y qué puede hacer", "person.2", viewModel.missingPIN) { EmployeesView() }
                        .dsCardBackground()
                }

                header("App")
                row("Ajustes", authManager.isOwner ? "Reglas de alertas, recepción, sesión y este teléfono" : "Sesión y este teléfono", "gearshape") { SettingsView() }
                    .dsCardBackground()

                if let note = MoreMenu.note(role, storeCount: storeCount) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .padding(.top, DS.Space.s5)
                        .padding(.horizontal, DS.Space.s1)
                }
            }
            .storeSwitcherToolbar()
            .navigationDestination(isPresented: $showsExpenses) { GastosView() }
            .onAppear {
                guard PaymentReminderCenter.shared.opensExpenses else { return }
                PaymentReminderCenter.shared.opensExpenses = false
                showsExpenses = authManager.canManageExpenses
            }
            // Each time it shows: a bill was paid or a PIN set on one of its screens.
            .task(id: authManager.currentLocation?.id) { await load() }
        }
    }

    private func load() async {
        await viewModel.load(role: role, store: authManager.currentLocation, locations: authManager.availableLocations)
    }

    private var profile: some View {
        HStack(spacing: DS.Space.s4) {
            Text(initials)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.ds.card)
                .padding(DS.Space.s4)
                .background(Color.ds.ink, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(authManager.currentEmployee?.name ?? "Usuario")
                    .font(.headline)
                    .foregroundStyle(Color.ds.ink)
                Text(MoreMenu.roleLine(role, storeCount: storeCount))
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
            AlertChevron()
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        let words = (authManager.currentEmployee?.name ?? "").split(separator: " ")
        return words.isEmpty ? "?" : words.prefix(2).map { $0.prefix(1) }.joined().uppercased()
    }

    private func header(_ title: String) -> some View {
        SectionHeader(title)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
    }

    private func row<Screen: View>(_ title: String, _ detail: String, _ systemImage: String, _ badge: MoreMenu.Badge? = nil,
                                   @ViewBuilder screen: @escaping () -> Screen) -> some View {
        NavigationLink(destination: screen) {
            MenuRow(title: title, detail: detail, systemImage: systemImage) {
                if let badge { ToneBadge(badge.text, tone: badge.tone) }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview {
    MoreView()
        .environmentObject(AuthManager.shared)
}
