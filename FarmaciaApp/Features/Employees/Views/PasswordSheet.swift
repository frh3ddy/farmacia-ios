import SwiftUI
import FarmaciaKit

/// Changes my password, sets someone's, or sets a new one with a recovery code. `save` returns what went wrong, nil when it worked.
struct PasswordSheet: View {
    let title: String
    let asksEmail: Bool
    let asksCurrent: Bool
    var asksCode = false
    var initialEmail = ""
    let note: String
    let save: (PasswordForm) async -> String?

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: PasswordForm.Field?
    @State private var email = ""
    @State private var code = ""
    @State private var current = ""
    @State private var new = ""
    @State private var repeated = ""
    @State private var showsText = false
    @State private var isSaving = false
    @State private var problem: PasswordForm.Problem?
    @State private var failure: String?

    private var isMine: Bool { asksCurrent || asksCode }

    private var fields: [PasswordForm.Field] {
        (asksEmail ? [.email] : []) + (asksCode ? [.code] : []) + (asksCurrent ? [.current] : []) + [.new, .repeated]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    VStack(spacing: 0) {
                        ForEach(fields, id: \.self) { field in
                            if field != fields.first { CardRule() }
                            row(field)
                        }
                    }
                    .dsCardBackground()
                    if let text = problem?.text ?? failure {
                        StatusLabel(text, tone: .critical).font(.footnote)
                    }
                    Toggle("Mostrar lo que escribo", isOn: $showsText)
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.ink)
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .padding(DS.Space.s6)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.ds.paper)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                // Up here the keyboard never covers it.
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving { ProgressView() } else { Button("Guardar") { Task { await submit() } } }
                }
            }
        }
        .disabled(isSaving)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(isSaving)
        .onAppear {
            // Someone else's is read out to them.
            showsText = !isMine
            email = initialEmail
            focus = fields.first { $0 != .email || initialEmail.isEmpty }
        }
    }

    private func row(_ field: PasswordForm.Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label(field))
                .font(.caption.weight(.semibold))
                .foregroundStyle(problem?.field == field ? Tone.critical.color : Color.ds.muted)
                .accessibilityHidden(true)
            input(field)
                .font(.body)
                .foregroundStyle(Color.ds.ink)
                .textInputAutocapitalization(field == .code ? .characters : .never)
                .autocorrectionDisabled()
                .focused($focus, equals: field)
                .submitLabel(field == fields.last ? .done : .next)
                .onSubmit { advance(from: field) }
                .accessibilityLabel(label(field))
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .onTapGesture { focus = field }
    }

    /// Only for my own: iOS would invent someone else's and save it in the owner's Passwords.
    private var newType: UITextContentType? { isMine ? .newPassword : nil }

    @ViewBuilder private func input(_ field: PasswordForm.Field) -> some View {
        switch field {
        case .email: TextField("nombre@correo.com", text: $email).keyboardType(.emailAddress).textContentType(.emailAddress)
        case .code: TextField("XXXX-XXXX-XXXX-XXXX", text: $code).keyboardType(.asciiCapable)
        case .current: secret("La que usas ahora", $current).textContentType(.password)
        case .new: secret("8 caracteres o más", $new).textContentType(newType)
        case .repeated: secret("La misma otra vez", $repeated).textContentType(newType)
        }
    }

    @ViewBuilder private func secret(_ prompt: String, _ text: Binding<String>) -> some View {
        if showsText { TextField(prompt, text: text) } else { SecureField(prompt, text: text) }
    }

    private func label(_ field: PasswordForm.Field) -> String {
        switch field {
        case .email: "Correo"
        case .code: "Código de recuperación"
        case .current: "Contraseña actual"
        case .new: "Contraseña nueva"
        case .repeated: "Repite la nueva"
        }
    }

    private func advance(from field: PasswordForm.Field) {
        guard let index = fields.firstIndex(of: field), index + 1 < fields.count else {
            Task { await submit() }
            return
        }
        focus = fields[index + 1]
    }

    private func submit() async {
        guard !isSaving else { return }
        let form = PasswordForm(email: asksEmail ? email : nil, code: asksCode ? code : nil, current: asksCurrent ? current : nil, new: new, repeated: repeated)
        failure = nil
        problem = form.problem
        if let problem {
            focus = problem.field
            return
        }
        isSaving = true
        failure = await save(form)
        isSaving = false
        if failure == nil { dismiss() }
    }
}
