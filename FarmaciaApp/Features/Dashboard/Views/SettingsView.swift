import SwiftUI
import FarmaciaKit

/// Board Ajustes: who and where, the store's rules (owner changes them, manager reads them), this phone and the session.
struct SettingsView: View {
    @EnvironmentObject var authManager: AuthManager
    @AppStorage("compactProductRows") private var compactProductRows = false
    @AppStorage("inicio.periodo") private var inicioGrain = DashboardPeriod.default.grain
    @State private var rules = StockRulesViewModel()
    @State private var showsReceiving = false
    @State private var showsPassword = false
    @State private var showsStores = false
    @State private var passwordChanged = false
    /// Nil until it loads, and with a server without codes.
    @State private var codesLeft: Int?
    @State private var openingStoreId: String?
    @State private var showLogoutAlert = false
    @State private var showDeactivateAlert = false

    private var storeName: String { authManager.currentLocation?.name ?? "la sucursal" }
    /// The server refuses the accountant and the cashier.
    private var seesRules: Bool { authManager.isOwner || authManager.isManager }

    var body: some View {
        AlertListScreen(title: "Ajustes", intro: authManager.currentEmployee.map { "\($0.name) · \($0.role.displayName)" } ?? "", reload: load) {
            store
            if let failure = rules.failure {
                StatusLabel(failure, tone: .critical)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            if seesRules { ruleSections }
            phone
            session
            Text("Versión \(AppConfiguration.appVersion) (\(AppConfiguration.buildNumber)) · \(environmentName)")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .padding(.top, DS.Space.s5)
        }
        .overlay(alignment: .bottom) { ToastBanner(text: rules.toast) { rules.toast = nil } }
        .animation(.default, value: rules.toast)
        .task(id: authManager.currentLocation?.id) { await load() }
        .task {
            guard let role = authManager.currentEmployee?.role, PasswordForm.isUseful(roles: [role]) else { return }
            let response: RecoveryCodesResponse? = try? await APIClient.shared.request(endpoint: .recoveryCodes)
            codesLeft = response?.remaining
        }
        .task(id: rules.toast) {
            guard rules.toast != nil, (try? await Task.sleep(for: .seconds(4))) != nil else { return }
            rules.toast = nil
        }
        .sheet(isPresented: $showsReceiving) {
            ReceivingPlanView(stores: rules.receiving) { Task { await load() } }
        }
        .sheet(isPresented: $showsStores) { StoreSwitcherSheet() }
        .sheet(isPresented: $showsPassword) {
            PasswordSheet(title: "Mi contraseña", asksEmail: false, asksCurrent: true,
                          note: "Los teléfonos ya activados siguen funcionando. Si no recuerdas la actual, un dueño puede ponerte otra en Empleados.",
                          save: changePassword)
        }
        .alert("Cerrar sesión", isPresented: $showLogoutAlert) {
            Button("Cancelar", role: .cancel) {}
            Button("Cerrar sesión") { Task { await authManager.logout() } }
        } message: {
            Text("Necesitarás ingresar tu PIN para volver a iniciar sesión.")
        }
        .alert("Desactivar este teléfono", isPresented: $showDeactivateAlert) {
            Button("Cancelar", role: .cancel) {}
            Button("Desactivar", role: .destructive) { authManager.deactivateDevice() }
        } message: {
            Text("Sale de Farmacia para todos los que lo usan. Para volver a usarlo se necesita la clave del dueño o del encargado.")
        }
    }

    private func changePassword(_ form: PasswordForm) async -> String? {
        do {
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .changeOwnPassword, body: ChangePasswordRequest(currentPassword: form.current ?? "", newPassword: form.new))
            passwordChanged = true
            return nil
        } catch {
            return PasswordForm.changeFailure(error as? NetworkError ?? .unknown(error))
        }
    }

    private func load() async {
        guard seesRules, let store = authManager.currentLocation?.id else { return }
        await rules.load(storeId: store, isOwner: authManager.isOwner)
    }

    private func header(_ title: String) -> some View {
        SectionHeader(title)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.top, DS.Space.s3)
            .padding(.horizontal, DS.Space.s1)
    }

    // MARK: Store

    @ViewBuilder private var store: some View {
        let canSwitch = authManager.availableLocations.count > 1
        VStack(spacing: 0) {
            if canSwitch {
                Button { showsStores = true } label: { LinkRow(title: "Trabajando en \(storeName)", detail: "Tócalo para cambiar de sucursal") }
                    .buttonStyle(.plain)
                CardRule()
                openingStoreRow
            } else {
                line("Trabajando en \(storeName)", "El dueño da acceso a otras sucursales")
            }
        }
        .dsCardBackground()
        .padding(.top, DS.Space.s4)
        if canSwitch { note("Tu rol puede ser otro en la otra sucursal.") }
    }

    /// Per person on this phone. A store they can no longer open reads as no choice, as at sign-in.
    private var openingStoreRow: some View {
        let stores = authManager.availableLocations
        let chosen = stores.first { $0.id == openingStoreId }
        return Menu {
            Picker("Al entrar, abrir", selection: $openingStoreId) {
                Text("La de este teléfono").tag(String?.none)
                ForEach(stores, id: \.id) { Text($0.name).tag(Optional($0.id)) }
            }
        } label: {
            LinkRow(title: "Al entrar, abrir", detail: chosen?.name ?? "La sucursal de este teléfono")
        }
        .buttonStyle(.plain)
        .onAppear { openingStoreId = authManager.currentEmployee.flatMap { DefaultStoreChoices.storeId(for: $0.id) } }
        .onChange(of: openingStoreId) {
            if let id = authManager.currentEmployee?.id { DefaultStoreChoices.choose(openingStoreId, for: id) }
        }
    }

    // MARK: Rules

    @ViewBuilder private var ruleSections: some View {
        if let saved = rules.draft?.saved {
            header("Compras a proveedores")
            receivingRow(saved).dsCardBackground()
            header("Reglas de la sucursal")
            StockRulesCard(draft: Binding { rules.draft ?? StockRulesDraft(saved) } set: { rules.draft = $0 },
                           isEditable: authManager.isOwner, isSaving: rules.isSaving, error: rules.saveError, discard: rules.discard) {
                Task { await rules.save(storeName: storeName) }
            }
            note(authManager.isOwner ? "Cada sucursal tiene sus propias reglas. Para cambiar las de otra, trabaja en ella." : "Solo el dueño cambia estas reglas.")
        } else {
            header("Reglas de la sucursal")
            if rules.hasFailed {
                AlertFailure()
            } else {
                SkeletonCard(rows: 4, hasFigure: true)
            }
        }
    }

    @ViewBuilder private func receivingRow(_ saved: StockRules) -> some View {
        let title = authManager.isOwner
            ? ReceivingPlan(rules.receiving)?.title(rules.receiving) ?? "Cada sucursal tiene lo suyo"
            : saved.receivingTitle(storeName: storeName)
        if authManager.isOwner {
            Button { showsReceiving = true } label: {
                VStack(alignment: .leading, spacing: 0) {
                    LinkRow(title: "Quién recibe a los proveedores", detail: title)
                    StatusLabel(reviewText(saved), tone: saved.receivingReviewed == nil ? .caution : .positive)
                        .font(.caption)
                        .padding([.horizontal, .bottom], DS.Space.s5)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(rules.receiving.isEmpty)
        } else {
            line("Quién recibe a los proveedores", "\(title). Solo el dueño lo cambia.")
        }
    }

    private func reviewText(_ saved: StockRules) -> String {
        guard let review = saved.receivingReviewed else { return "Falta confirmar: ábrelo y confirma, aunque lo dejes igual" }
        return review.by.map { "Revisado por \($0.name)" } ?? "Revisado"
    }

    // MARK: Phone

    @ViewBuilder private var phone: some View {
        header("Este teléfono")
        VStack(spacing: 0) {
            Menu {
                Picker("Inicio empieza en", selection: $inicioGrain) {
                    ForEach(DashboardPeriod.Grain.allCases, id: \.self) { Text($0.current.displayName).tag($0) }
                }
            } label: {
                LinkRow(title: "Inicio empieza en", detail: inicioGrain.current.displayName)
            }
            .buttonStyle(.plain)
            CardRule()
            Toggle(isOn: $compactProductRows) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Filas compactas en Productos").font(.subheadline).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
                    Text("Texto más pequeño, como en el diseño").font(.caption).foregroundStyle(Color.ds.muted)
                }
            }
            .padding(DS.Space.s5)
            if authManager.canManageExpenses {
                CardRule()
                NavigationLink { RemindersView() } label: { LinkRow(title: "Avisos y widget", detail: "Antes de que venza un pago: \(PaymentReminderCenter.shared.statusText.lowercased())") }
                    .buttonStyle(.plain)
            }
            if authManager.isOwner {
                CardRule()
                NavigationLink { DeviceManagementView() } label: {
                    LinkRow(title: "Dispositivos", detail: "Teléfonos con acceso; desactiva uno perdido")
                }
                .buttonStyle(.plain)
            }
            #if DEBUG
            CardRule()
            NavigationLink { ScannerDebugView() } label: { LinkRow(title: "Escáner (DEBUG)") }
                .buttonStyle(.plain)
            #endif
        }
        .dsCardBackground()
    }

    // MARK: Session

    @ViewBuilder private var session: some View {
        header("Sesión")
        VStack(spacing: 0) {
            if let expires = authManager.sessionExpiresAt {
                line("Tu sesión vence a las \(DisplayDate.time(expires))", "Después pide tu PIN otra vez")
                CardRule()
            }
            if let role = authManager.currentEmployee?.role, PasswordForm.isUseful(roles: [role]) {
                action("Cambiar mi contraseña", passwordChanged ? "Listo: la nueva ya sirve" : "La que usas para activar teléfonos. No es tu PIN.", Color.ds.ink) {
                    showsPassword = true
                }
                CardRule()
                if let codesLeft {
                    line("Códigos para recuperar tu contraseña", PasswordForm.codesLeft(codesLeft))
                    CardRule()
                }
            }
            action("Cerrar sesión", nil, Color.ds.ink) { showLogoutAlert = true }
            CardRule()
            action("Desactivar este teléfono", "Sale de Farmacia. Para volver a usarlo se necesita la clave del dueño o del encargado.",
                   Tone.critical.color) { showDeactivateAlert = true }
        }
        .dsCardBackground()
    }

    private func line(_ title: String, _ detail: String?, _ color: Color = Color.ds.ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).fontWeight(.semibold).foregroundStyle(color)
            if let detail { Text(detail).font(.caption).foregroundStyle(Color.ds.muted).multilineTextAlignment(.leading) }
        }
        .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s3)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func action(_ title: String, _ detail: String?, _ color: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { line(title, detail, color) }.buttonStyle(.plain)
    }

    private var environmentName: String {
        switch AppConfiguration.current {
        case .development: "Desarrollo"
        case .staging: "Pruebas"
        case .production: "Producción"
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environmentObject(AuthManager.shared)
}
