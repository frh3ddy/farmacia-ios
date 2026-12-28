import SwiftUI
import FarmaciaKit

// MARK: - Main Tab View
//
// The canvas tab bar (S0): Inicio, Productos, Inventario, Alertas, Más for owner
// and manager; cashier and accountant get the four without Inventario
// (`AppTabs.visible(for:)`). Five tabs is still under the six that make iOS fold
// the rest into its own "More" screen (a UINavigationController of its own, which
// double-nests navigation bars for any pushed view that owns a NavigationStack),
// so Expenses/Payroll/Reports/Employees/Settings keep living in the hand-built
// "Más" tab.

struct MainTabView<SyncStatus: View>: View {
    /// The offline/sync status, shown as the tab bar accessory on iOS 26.1+
    /// (RootView keeps a top banner on older versions).
    let syncStatus: SyncStatus
    let showsSyncStatus: Bool

    init(syncStatus: SyncStatus, showsSyncStatus: Bool, firstTab: AppTab = .inicio) {
        self.syncStatus = syncStatus
        self.showsSyncStatus = showsSyncStatus
        _selectedTab = State(initialValue: firstTab)
    }

    @EnvironmentObject var authManager: AuthManager
    @State private var selectedTab: AppTab

    /// Bumped every time a tab is selected; observed by child views to trigger a re-fetch.
    @State private var refreshTrigger: UUID = UUID()

    /// Each tab's identity. A new token rebuilds that tab at its root with fresh
    /// view models, so nothing loaded for the previous store or role survives a switch.
    @State private var tabTokens: [AppTab: UUID] = [:]

    /// Where the next store switch comes from. The store switcher sheet sets
    /// `.sheet` before it switches; `LocationSwitchView` leaves the default.
    @State private var switchSource: TabReset.Source = .switchScreen

    private var tabs: [AppTab] { AppTabs.visible(for: authManager.currentEmployee?.role) }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(tabs, id: \.self) { tab in
                content(for: tab)
                    // The tab bar's blue stops here: actions are ink, and a switch that is on is green (boards).
                    .tint(Color.ds.ink)
                    .toggleStyle(SwitchToggleStyle(tint: Color.ds.ok))
                    .id(tabTokens[tab])
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        .tint(Color.ds.sel)
        .environment(\.markStoreSwitchSource) { switchSource = $0 }
        .syncStatusAccessory(isEnabled: showsSyncStatus) { syncStatus }
        .onChange(of: selectedTab) { _, _ in
            // Bump trigger so the newly-selected tab re-fetches fresh data
            refreshTrigger = UUID()
        }
        .onChange(of: authManager.currentLocation?.id) {
            for tab in TabReset.tabsToReset(all: AppTab.allCases, selected: selectedTab, source: switchSource) {
                tabTokens[tab] = UUID()
            }
            switchSource = .switchScreen
        }
        .onChange(of: PaymentReminderCenter.shared.opensExpenses, initial: true) { _, opens in
            guard opens else { return }
            // Más at its root; MoreView opens Gastos from there.
            tabTokens[.mas] = UUID()
            selectedTab = .mas
        }
        .onChange(of: tabs) { _, visible in
            // The new store's role may not have the selected tab (Inventario)
            if !visible.contains(selectedTab) { selectedTab = .inicio }
        }
    }

    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        switch tab {
        case .inicio: InicioView()
        case .productos: ProductsView(refreshTrigger: refreshTrigger)
        case .inventario: InventoryHubView()
        case .alertas: AlertsView()
        case .mas: MoreView()
        }
    }
}

private extension AppTab {
    var title: String {
        switch self {
        case .inicio: "Inicio"
        case .productos: "Productos"
        case .inventario: "Inventario"
        case .alertas: "Alertas"
        case .mas: "Más"
        }
    }

    /// Close to the boards' icons (bars, box, list with a plus, triangle, dots).
    var systemImage: String {
        switch self {
        case .inicio: "chart.bar.xaxis"
        case .productos: "shippingbox"
        case .inventario: "text.badge.plus"
        case .alertas: "exclamationmark.triangle"
        case .mas: "ellipsis"
        }
    }
}

// MARK: - Preview

#Preview {
    MainTabView(syncStatus: EmptyView(), showsSyncStatus: false)
        .environmentObject(AuthManager.shared)
}

private extension View {
    /// The tab bar accessory (iOS 26.1+: the version that can be turned off
    /// when there's nothing to say). Earlier versions show nothing here.
    @ViewBuilder
    func syncStatusAccessory<Content: View>(isEnabled: Bool, @ViewBuilder content: () -> Content) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isEnabled, content: content)
        } else {
            self
        }
    }
}
