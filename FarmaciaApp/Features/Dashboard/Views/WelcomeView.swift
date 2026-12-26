import SwiftUI
import FarmaciaKit

/// Board Bienvenida, shown once per person on this phone, after their PIN and before the tabs.
struct WelcomeView: View {
    let welcome: Welcome
    let name: String
    /// The owner's: what the store still needs.
    let showsSetup: Bool
    let onDone: () -> Void

    @EnvironmentObject private var authManager: AuthManager
    @State private var setup: StoreSetup?
    @State private var showsConfigurar = false

    private var storeName: String { authManager.currentLocation?.name ?? "" }
    private var pending: String? { Welcome.pending(setup, store: storeName) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    Text(initials)
                        .font(.headline)
                        .foregroundStyle(Color.ds.card)
                        .frame(width: 56, height: 56)
                        .background(Color.ds.ink, in: .circle)
                        .accessibilityHidden(true)
                    Text(welcome.hello)
                        .font(.title.bold())
                        .foregroundStyle(Color.ds.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, DS.Space.s3)
                    Text(welcome.lead).font(.subheadline).foregroundStyle(Color.ds.ink2)

                    header("Lo que puedes hacer")
                    VStack(spacing: 0) {
                        ForEach(welcome.items, id: \.title) { item in
                            if item != welcome.items.first { CardRule() }
                            row(item)
                        }
                    }
                    .dsCardBackground()

                    if let pending { section("Falta configurar", pending) }
                    if !welcome.limits.isEmpty { section(welcome.limitsTitle, welcome.limits) }
                    if !welcome.tips.isEmpty {
                        header("Bueno saber")
                        ForEach(welcome.tips, id: \.self) { Text($0).font(.caption).foregroundStyle(Color.ds.muted) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DS.Space.s6)
                .padding(.vertical, DS.Space.s7)
            }
            .background(Color.ds.paper)
            .safeAreaInset(edge: .bottom) { actions }
            .toolbar(.hidden, for: .navigationBar)
            // Not a link beside the list: clearing it on a store switch would close Configurar.
            .navigationDestination(isPresented: $showsConfigurar) { StoreSetupView() }
            // Also after coming back from Configurar.
            .onAppear { if showsSetup { Task { await loadSetup() } } }
            // Configurar can switch the store: the old list isn't the new one's.
            .onChange(of: authManager.currentLocation?.id) {
                setup = nil
                if showsSetup { Task { await loadSetup() } }
            }
        }
    }

    private var initials: String {
        let words = name.split(separator: " ")
        return words.isEmpty ? "?" : words.prefix(2).map { $0.prefix(1) }.joined().uppercased()
    }

    private func header(_ title: String) -> some View {
        SectionHeader(title).padding(.top, DS.Space.s6)
    }

    @ViewBuilder private func section(_ title: String, _ text: String) -> some View {
        header(title)
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.ds.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.s5)
            .dsCardBackground()
    }

    private func row(_ item: Welcome.Item) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            Image(systemName: item.icon)
                .font(.footnote.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxLarge) // the box doesn't grow
                .foregroundStyle(Color.ds.ink2)
                .frame(width: 32, height: 32)
                .background(Color.ds.line2, in: .rect(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(item.detail).font(.caption).foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Space.s5)
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        VStack(spacing: DS.Space.s3) {
            if pending != nil {
                Button { showsConfigurar = true } label: { pill("Terminar de configurar \(PayrollEntry.shortStore(storeName))", isPrimary: true) }
                Button(action: onDone) { pill("Ir a Inicio", isPrimary: false) }
            } else {
                Button(action: onDone) { pill("Empezar", isPrimary: true) }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.paper)
    }

    private func pill(_ title: String, isPrimary: Bool) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isPrimary ? Color.ds.card : Color.ds.ink)
            .padding(.horizontal, DS.Space.s5)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isPrimary ? Color.ds.ink : Color.ds.card, in: .capsule)
            .overlay { if !isPrimary { Capsule().strokeBorder(Color.ds.line) } }
            .contentShape(.capsule)
    }

    /// Without it (offline) the welcome just offers "Empezar"; Inicio shows the list anyway.
    private func loadSetup() async {
        guard let locationId = authManager.currentLocation?.id,
              let answer: ReportResponse<StoreSetup> = try? await APIClient.shared.request(endpoint: .storeSetup, queryParams: ["locationId": locationId]),
              locationId == authManager.currentLocation?.id
        else { return }
        setup = answer.data
    }
}

/// Who already saw it on this phone.
enum WelcomeStore {
    private static let key = "bienvenida.vista"

    static func isNew(_ employeeId: String) -> Bool {
        !(UserDefaults.standard.stringArray(forKey: key) ?? []).contains(employeeId)
    }

    static func markSeen(_ employeeId: String) {
        guard isNew(employeeId) else { return }
        UserDefaults.standard.set((UserDefaults.standard.stringArray(forKey: key) ?? []) + [employeeId], forKey: key)
    }

    static func eraseAll() { UserDefaults.standard.removeObject(forKey: key) }
}
