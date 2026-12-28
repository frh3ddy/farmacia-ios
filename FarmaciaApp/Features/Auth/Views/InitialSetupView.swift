import SwiftUI
import FarmaciaKit

/// The very first use, before any account exists: the owner's account and their first store.
struct InitialSetupView: View {
    var onSetupComplete: (SetupForm) -> Void
    var onSwitchToLogin: () -> Void

    @FocusState private var focus: SetupForm.Field?
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var repeatedPassword = ""
    @State private var pin = ""
    @State private var repeatedPin = ""
    @State private var showsText = false
    /// nil until loaded.
    @State private var stores: [SetupAvailableLocation]?
    @State private var storesFailed = false
    /// nil: a new store.
    @State private var storeId: String?
    @State private var storeName = ""
    @State private var isSyncing = false
    @State private var storesNote: String?
    @State private var isSaving = false
    /// After the first try, what's missing shows and follows what's typed.
    @State private var tried = false
    @State private var failure: String?

    private var form: SetupForm {
        SetupForm(name: name, email: email, password: password, repeatedPassword: repeatedPassword, pin: pin, repeatedPin: repeatedPin,
                  store: storeId.map { .existing($0) } ?? .new(storeName))
    }

    private var problem: SetupForm.Problem? { tried ? form.problem : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Configura tu farmacia")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.ds.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Crea la cuenta del dueño y la primera sucursal. Se hace una sola vez.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s3)

                SectionHeader("Tu cuenta")
                VStack(spacing: 0) {
                    field("Nombre", .name) {
                        TextField("Nombre y apellido", text: $name).textContentType(.name).textInputAutocapitalization(.words)
                    }
                    CardRule()
                    field("Correo", .email) {
                        TextField("nombre@correo.com", text: $email)
                            .textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    }
                    CardRule()
                    field("Contraseña", .password) { secret("Al menos 8 caracteres", $password).textContentType(.newPassword) }
                    CardRule()
                    field("Repite la contraseña", .repeatedPassword) { secret("La misma", $repeatedPassword).textContentType(.newPassword) }
                }
                .dsCardBackground()
                note("Con el correo y la contraseña activas teléfonos nuevos.")

                SectionHeader("Tu PIN")
                VStack(spacing: 0) {
                    field("PIN", .pin) { pinInput("\(PINRule.length) números", $pin) }
                    CardRule()
                    field("Repite el PIN", .repeatedPin) { pinInput("El mismo", $repeatedPin) }
                }
                .dsCardBackground()
                note("Con el PIN entras a la app todos los días.")
                Toggle("Mostrar lo que escribo", isOn: $showsText)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.ink)
                    .padding(.top, DS.Space.s4)
                    .padding(.horizontal, DS.Space.s1)

                SectionHeader("Primera sucursal")
                storeSection

                Button("Ya tengo cuenta", action: onSwitchToLogin)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(minHeight: DS.minTapSize)
                    .padding(.horizontal, DS.Space.s1)
                    .padding(.top, DS.Space.s4)
            }
            .padding(.horizontal, DS.Space.s6)
            .padding(.top, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .autocorrectionDisabled()
        .formKeyboard(focus: $focus, order: FocusOrder([.name, .email, .password, .repeatedPassword, .pin, .repeatedPin] + (storeId == nil ? [.store] : [])))
        .primaryActionBar(PrimaryActionBar(title: "Crear cuenta", doneTitle: "Cuenta creada", summary: failure ?? problem?.text, summaryTone: .critical,
                                           isSubmitting: isSaving, isDone: false, isReady: form.problem == nil) { Task { await save() } })
        .disabled(isSaving)
        .task { await loadStores() }
    }

    // MARK: - Store

    @ViewBuilder private var storeSection: some View {
        if storesFailed {
            RetryCard(message: "No pudimos ver si ya hay sucursales.") { Task { await loadStores() } }
        } else if let list = stores {
            VStack(spacing: 0) {
                if !list.isEmpty {
                    ForEach(list, id: \.id) { store in
                        choice(store.name, isOn: storeId == store.id) { storeId = store.id }
                        CardRule()
                    }
                    choice("Una sucursal nueva", isOn: storeId == nil) { storeId = nil }
                }
                if storeId == nil {
                    if !list.isEmpty { CardRule() }
                    field("Nombre de la sucursal", .store) {
                        TextField("Farmacia Centro", text: $storeName).textInputAutocapitalization(.words)
                    }
                }
            }
            .dsCardBackground()
        } else {
            SkeletonCard(rows: 2)
        }
        Button { Task { await syncFromSquare() } } label: {
            HStack(spacing: DS.Space.s3) {
                if isSyncing { ProgressView() }
                Text("Traer sucursales de Square")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isSyncing)
        .padding(.horizontal, DS.Space.s1)
        if let storesNote { note(storesNote) }
    }

    private func choice(_ title: String, isOn: Bool, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack {
                Text(title).foregroundStyle(Color.ds.ink)
                Spacer()
                if isOn { Image(systemName: "checkmark").foregroundStyle(Color.ds.sel).accessibilityHidden(true) }
            }
            .padding(DS.Space.s5)
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - Fields

    private func field(_ title: String, _ id: SetupForm.Field, @ViewBuilder input: () -> some View) -> some View {
        let isWrong = problem?.field == id
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isWrong ? Tone.critical.color : Color.ds.muted)
                .accessibilityHidden(true)
            input()
                .font(.body)
                .foregroundStyle(Color.ds.ink)
                .focused($focus, equals: id)
                .accessibilityLabel(title)
            // The bar hides behind the keyboard, so what's wrong is said here too.
            if isWrong, let problem { StatusLabel(problem.text, tone: .critical).font(.footnote) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .onTapGesture { focus = id }
        .id(id)
    }

    @ViewBuilder private func secret(_ placeholder: String, _ text: Binding<String>) -> some View {
        if showsText { TextField(placeholder, text: text).textInputAutocapitalization(.never) } else { SecureField(placeholder, text: text) }
    }

    private func pinInput(_ placeholder: String, _ text: Binding<String>) -> some View {
        secret(placeholder, text)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .onChange(of: text.wrappedValue) { _, new in text.wrappedValue = PINRule.clean(new) }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.top, DS.Space.s3)
            .padding(.horizontal, DS.Space.s1)
    }

    // MARK: - Server

    private func loadStores() async {
        storesFailed = false
        do {
            let response: SetupStatusResponse = try await APIClient.shared.request(endpoint: .setupStatus)
            show(response.data.locations)
        } catch {
            storesFailed = true
        }
    }

    private func syncFromSquare() async {
        isSyncing = true
        defer { isSyncing = false }
        storesNote = nil
        do {
            let response: SyncLocationsResponse = try await APIClient.shared.request(endpoint: .setupSyncLocations)
            show(response.data.locations)
            if response.data.locations?.isEmpty != false { storesNote = "Square no tiene sucursales. Escribe el nombre de la tuya." }
        } catch {
            storesNote = (error as? NetworkError)?.errorDescription ?? "No pudimos traer las sucursales de Square."
        }
    }

    private func show(_ list: [SetupAvailableLocation]?) {
        stores = list ?? []
        storesFailed = false
        storeId = list?.first?.id
    }

    private func save() async {
        guard !isSaving else { return }
        failure = nil
        tried = true
        if let problem {
            focus = problem.field
            return
        }
        focus = nil
        isSaving = true
        defer { isSaving = false }
        let form = form
        do {
            let _: InitialSetupResponse = try await APIClient.shared.request(
                endpoint: .initialSetup,
                body: InitialSetupRequest(ownerName: form.name, ownerEmail: form.email, ownerPassword: form.password, ownerPin: form.pin,
                                          locationId: form.existingStoreId, locationName: form.newStoreName, squareLocationId: nil))
            onSetupComplete(form)
        } catch {
            failure = SetupForm.failure(error as? NetworkError ?? .unknown(error))
        }
    }
}

#Preview {
    InitialSetupView(onSetupComplete: { _ in }, onSwitchToLogin: {})
}
