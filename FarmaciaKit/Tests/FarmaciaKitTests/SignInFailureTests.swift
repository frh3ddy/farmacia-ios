import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Sign-in failures")
struct SignInFailureTests {
    private func error(_ status: Int, _ body: String) -> NetworkError { .from(statusCode: status, body: Data(body.utf8))! }

    @Test("Activation: accounts that can't activate say why and who fixes it, in Spanish")
    func activationRefusals() {
        let inactive = SignInFailure.activation(error(401, #"{"message":"La cuenta del empleado está desactivada","code":"EMPLOYEE_INACTIVE"}"#))
        #expect(inactive.title == "Esta cuenta está desactivada")
        let noPassword = SignInFailure.activation(error(401, #"{"message":"Account not set up for device activation. Contact administrator.","code":"ACTIVATION_NOT_ALLOWED"}"#))
        #expect(noPassword.title == "Esta cuenta no está lista")
        #expect(!noPassword.text.contains("Account"))
        let cashier = SignInFailure.activation(error(403, #"{"message":"Solo propietarios o gerentes pueden activar dispositivos"}"#))
        #expect(cashier.title == "Esta cuenta no activa teléfonos")
    }

    @Test("Activation: a wrong password, too many tries and no connection read differently")
    func activationRetries() {
        #expect(SignInFailure.activation(error(401, #"{"message":"Correo o contraseña incorrectos","code":"CREDENTIALS_INVALID"}"#)).title == "Correo o contraseña incorrectos")
        #expect(SignInFailure.activation(.accountLocked(until: nil)).title == "Demasiados intentos")
        let offline = SignInFailure.activation(.networkUnavailable)
        #expect(offline.title == "Sin conexión" && offline.isConnection)
    }

    @Test("PIN: a lock says until when and where the owner clears it")
    func pin() {
        let zone = TimeZone(identifier: "America/Mexico_City")!
        let locked = SignInFailure.pin(.accountLocked(until: Date(timeIntervalSince1970: 1_798_321_500)), timeZone: zone)
        #expect(locked.title == "Demasiados intentos")
        #expect(locked.text.hasPrefix("Intenta otra vez a las 3:45 p.m."))
        #expect(locked.text.contains("Dispositivos"))
        #expect(SignInFailure.pin(error(401, #"{"message":"PIN incorrecto","code":"PIN_INVALID"}"#)).title == "PIN incorrecto")
        #expect(SignInFailure.pin(.timeout).isConnection)
    }
}
