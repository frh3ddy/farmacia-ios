import Testing
@testable import FarmaciaKit

struct UnknownCodeTests {
    @Test("given a code that isn't in the catalog and someone who can add products, should offer Dar de alta with the code")
    func managerCreates() {
        let unknown = UnknownCode(code: "7501234999990", wasChecked: true, canCreate: true, mode: .receive)
        #expect(unknown.title == "Este código no está en el catálogo")
        #expect(unknown.hint == "Dalo de alta: el código ya va capturado. Después vuelves aquí para seguir escaneando.")
        #expect(unknown.offersCreate)
    }

    @Test("given Consultar, which opens the new product and doesn't come back to the scanner, shouldn't promise it")
    func consultDoesNotComeBack() {
        let unknown = UnknownCode(code: "1", wasChecked: true, canCreate: true, mode: .consult)
        #expect(unknown.hint == "Dalo de alta: el código ya va capturado.")
    }

    @Test("given a cashier, should say who can add it and never offer to create")
    func cashierShowsTheCode() {
        let unknown = UnknownCode(code: "1", wasChecked: true, canCreate: false, mode: .consult)
        #expect(unknown.title == "Este código no está en el catálogo")
        #expect(unknown.hint == "Pídele al encargado que lo dé de alta. Muéstrale este código.")
        #expect(!unknown.offersCreate)
    }

    @Test("given the catalog couldn't be asked, shouldn't say the code is new", arguments: [true, false])
    func notChecked(canCreate: Bool) {
        let unknown = UnknownCode(code: "1", wasChecked: false, canCreate: canCreate, mode: .receive)
        #expect(unknown.title == "No se pudo buscar este código")
        #expect(unknown.offersCreate == canCreate)
        #expect(unknown.hint == (canCreate
            ? "Revisa tu conexión y escanéalo otra vez. Dalo de alta solo si sabes que es nuevo."
            : "Revisa tu conexión y escanéalo otra vez."))
    }

    @Test("given a 14-digit read of an EAN-13, should show the 13 digits printed on the box")
    func showsTheDigitsOnTheBox() {
        #expect(UnknownCode(code: "07501065026439", wasChecked: true, canCreate: false, mode: .consult).code == "7501065026439")
    }
}
