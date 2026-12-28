import SwiftUI
import FarmaciaKit

// MARK: - Device Management View (OWNER only)
// Lists the active devices of every store the owner has, by store, and lets them revoke one
// remotely — e.g. a lost or stolen iPad. Not only the session's store: a device belongs to the
// store where it was activated, so the phone in use may be another store's.

struct DeviceManagementView: View {
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel = DeviceManagementViewModel()

    var body: some View {
        AlertListScreen(title: "Dispositivos", intro: "Teléfonos y navegadores con acceso a Farmacia, según la sucursal donde se activaron. Desactiva uno perdido o que ya no usas.",
                        reload: load) {
            Group {
                if let error = viewModel.loadError, viewModel.groups.isEmpty {
                    RetryCard(message: error) { Task { await load() } }
                } else if !viewModel.hasLoaded {
                    SkeletonCard(rows: 5)
                } else if viewModel.groups.isEmpty {
                    Text("No hay dispositivos activos.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.muted)
                } else {
                    ForEach(viewModel.groups, id: \.store) { group in
                        SectionHeader(group.store)
                        VStack(spacing: 0) {
                            ForEach(group.devices) { device in
                                if device.id != group.devices.first?.id { CardRule() }
                                row(device)
                            }
                        }
                        .dsCardBackground()
                    }
                }
            }
            .padding(.top, DS.Space.s5)
        }
        .task { await load() }
        .alert("Desactivar dispositivo", isPresented: $viewModel.showConfirm) {
            Button("Cancelar", role: .cancel) {}
            Button("Desactivar", role: .destructive) {
                Task { await viewModel.deactivate(authManager: authManager) }
            }
        } message: {
            Text(DeviceLine.deactivateWarning(name: viewModel.pendingDevice?.name ?? "", isCurrent: viewModel.pendingDevice?.isCurrent))
        }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage)
        }
    }

    private func load() async { await viewModel.loadDevices(authManager: authManager) }

    private func row(_ device: ManagedDevice) -> some View {
        HStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(device.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                if device.isCurrent == true { ToneBadge("Este teléfono", tone: .neutral) }
                Text(DeviceLine.text(type: device.type, lastActiveAt: device.lastActiveAt, now: Date()))
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                if device.pinLocked == true {
                    StatusLabel("PIN bloqueado por intentos", tone: .critical, systemImage: "lock.fill")
                        .font(.caption.weight(.semibold))
                    Button("Desbloquear") { Task { await viewModel.unlock(device, authManager: authManager) } }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: DS.minTapSize)
                }
            }
            Spacer(minLength: 0)
            Button("Desactivar") { viewModel.confirmDeactivate(device) }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: DS.minTapSize)
                .accessibilityLabel("Desactivar \(device.name)")
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4)
    }
}

// MARK: - Device Management View Model

@MainActor
class DeviceManagementViewModel: ObservableObject {
    @Published var groups: [DeviceGroup<ManagedDevice>] = []
    @Published var hasLoaded = false
    @Published var loadError: String?
    @Published var showConfirm = false
    @Published var showError = false
    @Published var errorMessage = ""
    private(set) var pendingDevice: ManagedDevice?

    private let apiClient = APIClient.shared

    func loadDevices(authManager: AuthManager) async {
        do {
            var loaded: [DeviceGroup<ManagedDevice>] = []
            // The server answers only for the stores where this person is the owner.
            for store in authManager.availableLocations where store.role == .owner {
                let response: DeviceListResponse = try await apiClient.request(
                    endpoint: .listDevices,
                    queryParams: ["locationId": store.id]
                )
                loaded.append(DeviceGroup(store: store.name, devices: response.data))
            }
            groups = DeviceGroup.shown(loaded) { $0.isCurrent == true }
            loadError = nil
            hasLoaded = true
        } catch {
            guard !Task.isCancelled else { return }
            loadError = (error as? NetworkError)?.errorDescription ?? "No se pudieron cargar los dispositivos"
            // With the list on screen, the failure is an alert over it.
            if !groups.isEmpty { errorMessage = loadError ?? ""; showError = true }
        }
    }

    /// Clears the lock too many wrong PINs put on a phone.
    func unlock(_ device: ManagedDevice, authManager: AuthManager) async {
        do {
            try await apiClient.requestVoid(endpoint: .unlockDevice(deviceId: device.id))
            await loadDevices(authManager: authManager)
        } catch {
            errorMessage = (error as? NetworkError)?.errorDescription ?? error.localizedDescription
            showError = true
        }
    }

    func confirmDeactivate(_ device: ManagedDevice) {
        pendingDevice = device
        showConfirm = true
    }

    func deactivate(authManager: AuthManager) async {
        guard let device = pendingDevice else { return }
        do {
            try await apiClient.requestVoid(endpoint: .deactivateDevice(deviceId: device.id))
            groups = groups.compactMap { group in
                let left = group.devices.filter { $0.id != device.id }
                return left.isEmpty ? nil : DeviceGroup(store: group.store, devices: left)
            }
            // This phone: straight to the activation screen, instead of on its next refused request.
            if device.isCurrent == true { authManager.deactivateDevice() }
        } catch let error as NetworkError {
            errorMessage = error.errorDescription ?? "No se pudo desactivar el dispositivo"
            showError = true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
        pendingDevice = nil
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        DeviceManagementView()
    }
    .environmentObject(AuthManager.shared)
}
