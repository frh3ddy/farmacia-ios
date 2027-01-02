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
    @State private var showsRecovery = false
    @State private var showsTour = false
    /// What just worked elsewhere (a new password, a new account): only activating is left.
    @State private var ready: String?
    @State private var showSetup = false
    @State private var needsSetup = false
    @State private var checkingSetup = true
    
    var body: some View {
        Group {
            if checkingSetup {
                loadingView
            } else if showSetup && needsSetup {
                InitialSetupView(
                    onSetupComplete: { form in
                        (email, password) = (form.email, form.password)
                        (problem, failure, ready) = (nil, nil, "Cuenta creada. Ponle nombre a este teléfono y actívalo.")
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
                Button("Ver cómo funciona") { showsTour = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(minHeight: DS.minTapSize)
                    .sheet(isPresented: $showsTour) { AppTourView { showsTour = false } }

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

                Button("Olvidé mi contraseña") { showsRecovery = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(minHeight: DS.minTapSize)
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
        .sheet(isPresented: $showsRecovery) {
            PasswordSheet(title: "Nueva contraseña", asksEmail: true, asksCurrent: false, asksCode: true, initialEmail: email,
                          note: "Usa uno de los códigos de recuperación que guardaste; cada uno sirve una vez. Si no tienes, un dueño puede ponerte una contraseña nueva en Empleados.",
                          save: recover)
        }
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
            } else if let ready {
                StatusLabel(ready, tone: .positive)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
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

    private func recover(_ form: PasswordForm) async -> String? {
        do {
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .recoverPassword,
                body: RecoverPasswordRequest(email: form.email ?? "", code: form.code ?? "", newPassword: form.new))
            // Ready to activate: only the button is left.
            (email, password) = (form.email ?? "", form.new)
            (problem, failure, ready) = (nil, nil, "Contraseña guardada. Ya puedes activar. Si fallaste varias veces, espera 15 minutos.")
            return nil
        } catch {
            return PasswordForm.recoveryFailure(error as? NetworkError ?? .unknown(error))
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
