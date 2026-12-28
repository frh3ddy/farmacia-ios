import Foundation

// MARK: - Setup Form
//
// The very first use, before any account exists: the owner's account and their first store.

public struct SetupForm: Sendable {
    public enum Field: Hashable, Sendable { case name, email, password, repeatedPassword, pin, repeatedPin, store }
    public enum Store: Equatable, Sendable {
        case existing(String)
        case new(String)
    }
    public struct Problem: Equatable, Sendable {
        public let field: Field
        public let text: String

        public init(field: Field, text: String) {
            self.field = field
            self.text = text
        }
    }

    public let name: String
    public let email: String
    public let password: String
    public let pin: String
    private let repeatedPassword: String
    private let repeatedPin: String
    private let store: Store

    public init(name: String, email: String, password: String, repeatedPassword: String, pin: String, repeatedPin: String, store: Store) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        (self.password, self.repeatedPassword, self.pin, self.repeatedPin, self.store) = (password, repeatedPassword, pin, repeatedPin, store)
    }

    public var existingStoreId: String? { if case .existing(let id) = store { id } else { nil } }
    public var newStoreName: String? {
        if case .new(let name) = store { name.trimmingCharacters(in: .whitespacesAndNewlines) } else { nil }
    }

    /// The first thing to fix, top to bottom; nil when it can be sent.
    public var problem: Problem? {
        if name.count < 2 { return Problem(field: .name, text: "Escribe tu nombre") }
        if !ActivationForm.isEmail(email) { return Problem(field: .email, text: "Escribe un correo completo") }
        if password.count < 8 { return Problem(field: .password, text: "La contraseña lleva al menos 8 caracteres") }
        if repeatedPassword != password { return Problem(field: .repeatedPassword, text: "Las dos contraseñas no son iguales") }
        if !PINRule.isValid(pin) { return Problem(field: .pin, text: "El PIN lleva \(PINRule.length) dígitos") }
        if repeatedPin != pin { return Problem(field: .repeatedPin, text: "Los dos PIN no son iguales") }
        if let id = existingStoreId, id.isEmpty { return Problem(field: .store, text: "Elige una sucursal") }
        if let name = newStoreName, name.count < 2 { return Problem(field: .store, text: "Escribe el nombre de la sucursal") }
        return nil
    }

    public static func failure(_ error: NetworkError) -> String {
        guard NetworkError.mayHaveCommitted(error) else { return error.errorDescription ?? "No se pudo crear la cuenta" }
        return "No hubo respuesta y puede que la cuenta sí se haya creado. Prueba a activar este teléfono con tu correo y contraseña."
    }
}
