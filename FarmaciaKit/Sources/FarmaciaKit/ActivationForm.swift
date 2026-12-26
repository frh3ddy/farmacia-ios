import Foundation

// MARK: - Activation Form
//
// Activating a phone: its name, and the email and password of the owner or an encargado.

public struct ActivationForm: Sendable {
    public enum Field: Hashable, Sendable { case deviceName, email, password }
    public struct Problem: Equatable, Sendable {
        public let field: Field
        public let text: String
    }

    public let deviceName: String
    public let email: String
    public let password: String

    public init(deviceName: String, email: String, password: String) {
        self.deviceName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        self.password = password
    }

    /// The first thing to fix, top to bottom; nil when it can be sent.
    public var problem: Problem? {
        if deviceName.isEmpty { return Problem(field: .deviceName, text: "Ponle un nombre a este teléfono") }
        if !Self.isEmail(email) { return Problem(field: .email, text: "Escribe un correo completo") }
        if password.count < 6 { return Problem(field: .password, text: "La contraseña lleva al menos 6 caracteres") }
        return nil
    }

    static func isEmail(_ text: String) -> Bool {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts.contains(where: \.isEmpty)
    }
}
