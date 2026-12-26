import SwiftUI
import SwiftData
import FarmaciaKit

@main
struct FarmaciaApp: App {
    @StateObject private var authManager = AuthManager.shared
    @Environment(\.scenePhase) private var scenePhase
    
    let modelContainer: ModelContainer
    
    init() {
        // Shared URL cache for product image bytes (raw network data).
        // Default URLCache is small; product photos benefit from a larger
        // disk budget so scrolling back never re-downloads.
        PaymentReminderCenter.shared.start()
        URLCache.shared = URLCache(
            memoryCapacity: 32 * 1024 * 1024,   // 32 MB in-memory
            diskCapacity: 256 * 1024 * 1024     // 256 MB on disk
        )

        do {
            let schema = Schema([CachedProduct.self, SyncMetadata.self, QueuedRequest.self])
            let config = ModelConfiguration(isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: config)
            ProductCacheManager.eraseLegacyRows(in: modelContainer)
            OfflineQueueManager.shared.configure(container: modelContainer)
        } catch {
            fatalError("Failed to initialize SwiftData: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authManager)
                .modelContainer(modelContainer)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                // Validate session when app becomes active
                Task {
                    await authManager.validateSession()
                    // Covers the case where writes were queued last session
                    // while offline, and the app is relaunched already online
                    // — NetworkMonitor's own flush only fires on a live
                    // offline→online transition, which won't happen here.
                    await OfflineQueueManager.shared.flush()
                    PaymentReminderCenter.shared.refresh(ifOlderThan: 30 * 60)
                }
            }
        }
    }
}

// MARK: - Root View (Navigation Controller)

struct RootView: View {
    @EnvironmentObject var authManager: AuthManager
    @Bindable private var networkMonitor = NetworkMonitor.shared
    @Bindable private var offlineQueue = OfflineQueueManager.shared
    @State private var showSyncIssues = false

    /// Nil without a session: the last person's reminders stay.
    private var reminderPerson: PaymentReminderCenter.Person? {
        guard authManager.authState == .authenticated, let employee = authManager.currentEmployee, let store = authManager.currentLocation else { return nil }
        return .init(id: employee.id, role: employee.role, storeId: store.id,
                     storeNames: Dictionary(authManager.availableLocations.map { ($0.id, $0.name) } + [(store.id, store.name)]) { first, _ in first })
    }

    private var showsSyncStatus: Bool {
        OfflineReplay.showsSyncStatus(
            isOffline: !networkMonitor.isConnected,
            pendingCount: offlineQueue.pendingCount,
            failedCount: offlineQueue.failedRequests.count,
            othersWaiting: offlineQueue.pendingForOthers
        )
    }

    private func syncBanner(style: OfflineSyncBanner.Style) -> OfflineSyncBanner {
        OfflineSyncBanner(
            isOffline: !networkMonitor.isConnected,
            pendingCount: offlineQueue.pendingCount,
            failedCount: offlineQueue.failedRequests.count,
            othersWaiting: offlineQueue.pendingForOthers,
            style: style,
            onTapFailed: { showSyncIssues = true }
        )
    }

    var body: some View {
        Group {
            switch authManager.authState {
            case .loading:
                LoadingView()

            case .deviceNotActivated:
                DeviceActivationView()

            case .needsPIN:
                PINEntryView()

            case .authenticated:
                MainTabView(
                    syncStatus: syncBanner(style: .accessory),
                    showsSyncStatus: showsSyncStatus
                )
            }
        }
        .animation(.easeInOut, value: authManager.authState)
        .onOpenURL { if $0.host() == "gastos" { PaymentReminderCenter.shared.opensExpenses = true } } // the widget
        .task(id: reminderPerson) { PaymentReminderCenter.shared.follow(reminderPerson) }
        .onChange(of: authManager.authState) { _, state in
            // Which queued writes are "pending" depends on who's logged in.
            OfflineQueueManager.shared.refresh()
            // Writes queued before the session expired replay once the user
            // logs back in with their PIN.
            if state == .authenticated {
                Task { await OfflineQueueManager.shared.flush() }
            }
        }
        .safeAreaInset(edge: .top) {
            // iOS 26.1+: the tab bar accessory instead (MainTabView) — a
            // top inset here sat over the tab screens' navigation bar buttons.
            if #available(iOS 26.1, *) {
                EmptyView()
            } else if authManager.authState == .authenticated {
                syncBanner(style: .bar)
            }
        }
        .alert("Sin conexión", isPresented: $networkMonitor.justWentOffline) {
            Button("OK") {}
        } message: {
            Text(OfflineReplay.offlineNotice)
        }
        .sheet(isPresented: $showSyncIssues) {
            OfflineSyncIssuesView(
                items: offlineQueue.failedRequests,
                onRetry: offlineQueue.retryFailed,
                onDismiss: offlineQueue.dismissFailed
            )
        }
    }
}

// MARK: - Loading View

struct LoadingView: View {
    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("Cargando...")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Preview

#Preview {
    RootView()
        .environmentObject(AuthManager.shared)
}
