import SwiftUI
import FarmaciaKit

// MARK: - Device Management View (OWNER only)
// Lists active devices at the current location and lets an owner revoke one
// remotely — e.g. a lost or stolen iPad. Scoped to `authManager.currentLocation`,
// same as the rest of the app; use "Cambiar Ubicación" in Settings to manage
// devices at a different location instead of duplicating a picker here.

struct DeviceManagementView: View {
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel = DeviceManagementViewModel()

    var body: some View {
        AlertListScreen(title: "Dispositivos", intro: "Teléfonos y navegadores con acceso a \(authManager.currentLocation?.name ?? "esta sucursal"). Desactiva uno perdido o que ya no usas.",
                        reload: load) {
            Group {
                if let error = viewModel.loadError, viewModel.devices.isEmpty {
                    RetryCard(message: error) { Task { await load() } }
                } else if !viewModel.hasLoaded {
                    SkeletonCard(rows: 5)
                } else if viewModel.devices.isEmpty {
                    Text("No hay dispositivos activos en esta sucursal.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.muted)
                } else {
                    VStack(spacing: 0) {
                        ForEach(viewModel.devices) { device in
                            if device.id != viewModel.devices.first?.id { CardRule() }
                            row(device)
                        }
                    }
                    .dsCardBackground()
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
    @Published var devices: [ManagedDevice] = []
    @Published var hasLoaded = false
    @Published var loadError: String?
    @Published var showConfirm = false
    @Published var showError = false
    @Published var errorMessage = ""
    private(set) var pendingDevice: ManagedDevice?

    private let apiClient = APIClient.shared

    func loadDevices(authManager: AuthManager) async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: DeviceListResponse = try await apiClient.request(
                endpoint: .listDevices,
                queryParams: ["locationId": locationId]
            )
            devices = response.data
            loadError = nil
            hasLoaded = true
        } catch {
            guard !Task.isCancelled else { return }
            loadError = (error as? NetworkError)?.errorDescription ?? "No se pudieron cargar los dispositivos"
            // With the list on screen, the failure is an alert over it.
            if !devices.isEmpty { errorMessage = loadError ?? ""; showError = true }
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
            devices.removeAll { $0.id == device.id }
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
