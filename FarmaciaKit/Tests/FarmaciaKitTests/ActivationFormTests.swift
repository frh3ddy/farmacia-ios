import Testing
@testable import FarmaciaKit

@Suite("Activation form")
struct ActivationFormTests {
    @Test("Names the first thing missing, in the order of the form")
    func problems() {
        func problem(_ device: String, _ email: String, _ password: String) -> ActivationForm.Field? {
            ActivationForm(deviceName: device, email: email, password: password).problem?.field
        }
        #expect(problem(" ", "", "") == .deviceName)
        #expect(problem("Mostrador", "ana", "secreta") == .email)
        #expect(problem("Mostrador", "ana@", "secreta") == .email)
        #expect(problem("Mostrador", "ana@correo.com", "12345") == .password)
        #expect(problem("Mostrador", "ana@correo.com", "secreta") == nil)
    }

    @Test("Spaces a keyboard adds around the name and email aren't sent; the password goes as typed")
    func trims() {
        let form = ActivationForm(deviceName: " Mostrador ", email: "ana@correo.com ", password: " secreta ")
        #expect(form.deviceName == "Mostrador" && form.email == "ana@correo.com" && form.password == " secreta ")
    }
}
