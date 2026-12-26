import SwiftUI
import FarmaciaKit

/// Agregar empleado: name, role and PIN; the person starts in the store the owner is working in.
struct NewEmployeeView: View {
    let viewModel: EmployeesViewModel

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    private enum Field: Hashable { case name, email, pin }
    @FocusState private var focusedField: Field?
    @State private var name = ""
    @State private var email = ""
    @State private var pin = ""
    @State private var role = StaffRole.cashier
    @State private var isSaving = false
    @State private var isDone = false
    @State private var error: String?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    /// Activation looks the email up exactly as saved.
    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var isReady: Bool { !trimmedName.isEmpty && (pin.isEmpty || PINRule.isValid(pin)) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre") {
                    TextField("Nombre y apellido", text: $name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .formField(Field.name, focus: $focusedField)
                }
                Section {
                    Picker("Rol", selection: $role) {
                        // An owner isn't created from here.
                        ForEach([StaffRole.manager, .cashier, .accountant], id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } header: {
                    Text("Rol")
                } footer: {
                    Text(EmployeeRoster.access(role))
                }
                Section {
                    SecureField("4 números", text: $pin)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .formField(Field.pin, focus: $focusedField)
                        .onChange(of: pin) { pin = PINRule.clean(pin) }
                } header: {
                    OptionalHeader(title: "PIN")
                } footer: {
                    Text("Sin PIN no puede entrar. Puedes ponerlo después.")
                }
                Section {
                    TextField("nombre@correo.com", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.emailAddress)
                        .formField(Field.email, focus: $focusedField)
                } header: {
                    OptionalHeader(title: "Correo")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ds.paper)
            .formKeyboard(focus: $focusedField, order: FocusOrder([.name, .pin, .email]))
            .primaryActionBar(PrimaryActionBar(title: "Agregar empleado", doneTitle: "Agregado", summary: error, summaryTone: .critical,
                                               isSubmitting: isSaving, isDone: isDone, isReady: isReady, ink: true,
                                               destination: authManager.currentLocation?.name) { Task { await save() } })
            .navigationTitle("Agregar empleado")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
        .onAppear { focusedField = .name }
    }

    private func save() async {
        guard !isSaving, !isDone else { return }
        guard !trimmedName.isEmpty else {
            error = "Escribe el nombre"
            focusedField = .name
            return
        }
        guard pin.isEmpty || PINRule.isValid(pin) else {
            error = "El PIN lleva 4 números"
            focusedField = .pin
            return
        }
        guard let locationId = authManager.currentLocation?.id else { return }
        isSaving = true
        error = await viewModel.create(CreateEmployeeRequest(name: trimmedName, email: trimmedEmail.isEmpty ? nil : trimmedEmail, pin: pin.isEmpty ? nil : pin,
                                                             locationId: locationId, role: role))
        isSaving = false
        guard error == nil else { return }
        isDone = true
        try? await Task.sleep(for: .milliseconds(600))
        dismiss()
    }
}
