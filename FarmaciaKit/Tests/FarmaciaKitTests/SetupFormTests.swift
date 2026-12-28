import Testing
@testable import FarmaciaKit

@Suite("First-time setup")
struct SetupFormTests {
    private func form(name: String = "Ana Ruiz", email: String = "ana@correo.com", password: String = "secreta-1", repeatedPassword: String = "secreta-1",
                      pin: String = "4821", repeatedPin: String = "4821", store: SetupForm.Store = .new("Farmacia Centro")) -> SetupForm {
        SetupForm(name: name, email: email, password: password, repeatedPassword: repeatedPassword, pin: pin, repeatedPin: repeatedPin, store: store)
    }

    @Test("complete, with a new store or one from Square: it can be sent, without spaces around")
    func complete() {
        #expect(form().problem == nil)
        #expect(form(store: .existing("loc-1")).problem == nil)
        #expect(form(name: "  Ana Ruiz ", email: " Ana@Correo.com ").name == "Ana Ruiz")
        #expect(form(email: " Ana@Correo.com ").email == "ana@correo.com")
        #expect(form(store: .new(" Centro ")).newStoreName == "Centro")
        #expect(form(store: .existing("loc-1")).existingStoreId == "loc-1")
    }

    @Test("says the first thing to fix, top to bottom")
    func problems() {
        #expect(form(name: "A", email: "x").problem == .init(field: .name, text: "Escribe tu nombre"))
        #expect(form(email: "ana@").problem == .init(field: .email, text: "Escribe un correo completo"))
        #expect(form(password: "corta12", repeatedPassword: "corta12").problem == .init(field: .password, text: "La contraseña lleva al menos 8 caracteres"))
        #expect(form(repeatedPassword: "otra-cosa").problem == .init(field: .repeatedPassword, text: "Las dos contraseñas no son iguales"))
        #expect(form(pin: "482", repeatedPin: "482").problem == .init(field: .pin, text: "El PIN lleva 4 dígitos"))
        #expect(form(repeatedPin: "4822").problem == .init(field: .repeatedPin, text: "Los dos PIN no son iguales"))
        #expect(form(store: .new("C")).problem == .init(field: .store, text: "Escribe el nombre de la sucursal"))
        #expect(form(store: .existing("")).problem == .init(field: .store, text: "Elige una sucursal"))
    }

    @Test("no answer: the account may exist, so it points to activating; a refusal says its own reason")
    func failures() {
        #expect(SetupForm.failure(.timeout) == "No hubo respuesta y puede que la cuenta sí se haya creado. Prueba a activar este teléfono con tu correo y contraseña.")
        #expect(SetupForm.failure(.unauthorized(message: "Ya existe")) == "Ya existe")
    }
}
