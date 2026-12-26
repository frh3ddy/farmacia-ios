import SwiftUI
import FarmaciaKit

/// Sets or changes someone's PIN, with the number pad already up.
struct EmployeePINSheet: View {
    let employee: Employee
    let viewModel: EmployeesViewModel

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var pin = ""
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                SecureField("4 números", text: $pin)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.title2.monospaced())
                    .focused($isFocused)
                    .padding(DS.Space.s5)
                    .dsCardBackground()
                    .onChange(of: pin) {
                        pin = PINRule.clean(pin)
                        error = nil
                    }
                    .accessibilityLabel("PIN nuevo")
                if let error {
                    StatusLabel(error, tone: .critical).font(.caption)
                } else {
                    Text(employee.hasPIN ? "El PIN anterior deja de servir al guardar." : "Dáselo en persona: con él entra a la app.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(DS.Space.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.ds.paper)
            .navigationTitle("PIN de \(employee.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    // Above the keyboard's reach: the number pad has no return key.
                    if isSaving { ProgressView() } else {
                        Button("Guardar") { Task { await save() } }.disabled(!PINRule.isValid(pin))
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
        .onAppear { isFocused = true }
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        error = await viewModel.setPIN(employeeId: employee.id, pin: pin)
        isSaving = false
        if error == nil { dismiss() }
    }
}
