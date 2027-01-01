import SwiftUI
import SwiftData
import FarmaciaKit
import os

@main
struct FarmaciaApp: App {
    @StateObject private var authManager = AuthManager.shared
    @Environment(\.scenePhase) private var scenePhase
    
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
            let container = try ModelContainer(for: schema, configurations: config)
            ProductCacheManager.eraseLegacyRows(in: container)
            OfflineQueueManager.shared.configure(container: container)
        } catch {
            // Disk full or a damaged file: the app still works, and a write without a connection says it failed.
            Logger.app.failure("The offline queue could not open", error)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authManager)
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
    @AppStorage("recorrido.visto") private var tourSeen = false
    /// Who just closed the welcome: they start where it says.
    @State private var welcomedId: String?

    private var roleWelcome: Welcome? {
        guard let employee = authManager.currentEmployee else { return nil }
        return Welcome(role: employee.role, name: employee.name, store: authManager.currentLocation?.name ?? "",
                       storeCount: authManager.availableLocations.count)
    }

    private var welcome: Welcome? {
        guard let id = authManager.currentEmployee?.id, id != welcomedId, WelcomeStore.isNew(id) else { return nil }
        return roleWelcome
    }

    private var firstTab: AppTab {
        welcomedId != nil && welcomedId == authManager.currentEmployee?.id ? roleWelcome?.firstTab ?? .inicio : .inicio
    }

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
            isSending: offlineQueue.isFlushing,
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
                if tourSeen {
                    DeviceActivationView()
                } else {
                    AppTourView { withAnimation { tourSeen = true } }
                }

            case .needsPIN:
                PINEntryView()

            case .authenticated:
                if let welcome, let employee = authManager.currentEmployee {
                    WelcomeView(welcome: welcome, name: employee.name, showsSetup: employee.role == .owner) {
                        WelcomeStore.markSeen(employee.id)
                        welcomedId = employee.id
                    }
                } else {
                    MainTabView(
                        syncStatus: syncBanner(style: .accessory),
                        showsSyncStatus: showsSyncStatus,
                        firstTab: firstTab
                    )
                }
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
            if state != .authenticated { welcomedId = nil } // the next sign-in starts in Inicio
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
        // Actions are ink; only the tab bar has its own tint.
        .tint(Color.ds.ink)
        .alert("Sin conexión", isPresented: $networkMonitor.justWentOffline) {
            Button("OK") {}
        } message: {
            Text(offlineQueue.isAvailable ? OfflineReplay.offlineNotice : OfflineReplay.noQueueNotice)
        }
        .sheet(isPresented: $showSyncIssues) {
            OfflineSyncIssuesView(
                items: offlineQueue.failedRequests,
                onRetry: offlineQueue.retryFailed,
                onDismiss: offlineQueue.dismissFailed
            )
            .tint(Color.ds.ink)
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
