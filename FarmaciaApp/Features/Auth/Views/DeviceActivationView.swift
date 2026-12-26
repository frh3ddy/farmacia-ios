import SwiftUI
import FarmaciaKit

// MARK: - Device Activation View

struct DeviceActivationView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var deviceName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isSending = false
    @State private var showsPassword = false
    @State private var problem: ActivationForm.Problem?
    @State private var failure: SignInFailure?
    @FocusState private var focus: ActivationForm.Field?
    @State private var showSetup = false
    @State private var needsSetup = false
    @State private var checkingSetup = true
    
    var body: some View {
        Group {
            if checkingSetup {
                loadingView
            } else if showSetup && needsSetup {
                InitialSetupView(
                    onSetupComplete: {
                        showSetup = false
                        needsSetup = false
                    },
                    onSwitchToLogin: {
                        showSetup = false
                    }
                )
            } else {
                activationView
            }
        }
        .task {
            await checkSetupStatus()
        }
    }
    
    // MARK: - Loading View

    private var loadingView: some View {
        ProgressView("Revisando este teléfono…")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.ds.paper)
    }

    // MARK: - Activation View

    private var activationView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Activa este teléfono")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.ds.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Se hace una sola vez. Después, cada persona entra con su PIN.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s3)

                SectionHeader("Este teléfono")
                VStack(spacing: 0) {
                    field("Nombre", .deviceName) {
                        TextField("Mostrador", text: $deviceName)
                            .textInputAutocapitalization(.words)
                    }
                }
                .dsCardBackground()

                SectionHeader("Quién lo activa")
                VStack(spacing: 0) {
                    field("Correo", .email) {
                        TextField("nombre@correo.com", text: $email)
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                    }
                    CardRule()
                    field("Contraseña", .password) {
                        HStack {
                            Group {
                                if showsPassword { TextField("Tu contraseña", text: $password).textInputAutocapitalization(.never) }
                                else { SecureField("Tu contraseña", text: $password) }
                            }
                            .textContentType(.password)
                            Button(showsPassword ? "Ocultar" : "Mostrar") {
                                showsPassword.toggle()
                                // The field is replaced: keep the keyboard up.
                                focus = .password
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ds.ink)
                            .buttonStyle(.plain)
                            .accessibilityLabel(showsPassword ? "Ocultar contraseña" : "Mostrar contraseña")
                        }
                    }
                }
                .dsCardBackground()
                Text("Solo el dueño o un encargado puede activarlo. No es el PIN: es la contraseña de la cuenta.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s3)
                    .padding(.horizontal, DS.Space.s1)

                if needsSetup {
                    Button { showSetup = true } label: {
                        LinkRow(title: "¿Primera vez usando Farmacia?", detail: "Configura tu farmacia")
                    }
                    .buttonStyle(.plain)
                    .dsCardBackground()
                    .padding(.top, DS.Space.s6)
                }
            }
            .padding(.horizontal, DS.Space.s6)
            .padding(.top, DS.Space.s7)
            .padding(.bottom, DS.Space.s6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ds.paper)
        // Rides on the keyboard, so the button and what went wrong are always in view.
        .safeAreaInset(edge: .bottom, spacing: 0) { activateBar }
        .disabled(isSending)
        .autocorrectionDisabled()
    }

    private func field(_ title: String, _ id: ActivationForm.Field, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(problem?.field == id ? Tone.critical.color : Color.ds.muted)
                .accessibilityHidden(true)
            input()
                .font(.body)
                .foregroundStyle(Color.ds.ink)
                .focused($focus, equals: id)
                .submitLabel(id == .password ? .go : .next)
                .onSubmit { advance(from: id) }
                .accessibilityLabel(title)
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .onTapGesture { focus = id }
    }

    private var activateBar: some View {
        VStack(spacing: DS.Space.s4) {
            if let problem {
                StatusLabel(problem.text, tone: .critical)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let failure {
                SignInFailureLabel(failure: failure).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { Task { await activate() } } label: {
                Group {
                    if isSending { ProgressView().tint(Color.ds.card) } else { Text("Activar") }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.card)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.ds.ink, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSending ? "Activando" : "Activar")
        }
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.paper)
    }

    private func advance(from field: ActivationForm.Field) {
        switch field {
        case .deviceName: focus = .email
        case .email: focus = .password
        case .password: Task { await activate() }
        }
    }

    private func activate() async {
        guard !isSending else { return }
        let form = ActivationForm(deviceName: deviceName, email: email, password: password)
        failure = nil
        problem = form.problem
        if let problem {
            focus = problem.field
            return
        }
        focus = nil
        isSending = true
        defer { isSending = false }
        do {
            try await authManager.activateDevice(email: form.email, password: form.password, deviceName: form.deviceName)
        } catch {
            failure = .activation(error as? NetworkError ?? .unknown(error))
        }
    }

    // MARK: - Check Setup Status
    
    private func checkSetupStatus() async {
        do {
            let response: SetupStatusResponse = try await APIClient.shared.request(
                endpoint: .setupStatus
            )
            needsSetup = response.data.needsSetup
            showSetup = response.data.needsSetup
        } catch {
            // If we can't check, assume setup is done
            needsSetup = false
        }
        checkingSetup = false
    }
}

// MARK: - Preview

#Preview {
    DeviceActivationView()
        .environmentObject(AuthManager.shared)
}
