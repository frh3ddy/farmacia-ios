import Testing
@testable import FarmaciaKit

struct AdjustSheetTests {
    @Test func eachTypeOpensInItsModeAndEachModeHasItsReasons() {
        #expect(AdjustMode(.expired) == .sacar)
        #expect(AdjustMode(.writeOff) == .sacar)
        #expect(AdjustMode(.found) == .agregar)
        #expect(AdjustMode(.openingCount) == .contar)
        #expect(AdjustMode.sacar.reasons == [.expired, .damage, .theft, .other])
        #expect(AdjustMode.agregar.reasons == [.returnType, .found])
        #expect(AdjustMode.contar.defaultType == .countCorrection)
        #expect(AdjustMode.sacar.defaultType == .expired)
    }

    @Test func onlyOtroIsSentWithAMinusSign() {
        #expect(AdjustSheet.sentQuantity(.other, 3) == -3)
        #expect(AdjustSheet.sentQuantity(.damage, 3) == 3)
        #expect(AdjustSheet.sentQuantity(.found, 3) == 3)
    }

    @Test func theButtonSaysWhatIsMissingThenWhatItDoes() {
        #expect(AdjustSheet.submit(.expired, quantity: 0, stock: 7, note: "") == .blocked("Indica la cantidad"))
        #expect(AdjustSheet.submit(.other, quantity: 1, stock: 7, note: "  ") == .blocked("Escribe qué pasó"))
        #expect(AdjustSheet.submit(.expired, quantity: 2, stock: 7, note: "") == .ready("Registrar vencido · 2 uds"))
        #expect(AdjustSheet.submit(.found, quantity: 1, stock: 0, note: "") == .ready("Agregar encontrado · 1 ud"))
    }

    @Test func moreThanThereIsCannotBeTakenOut() {
        #expect(AdjustSheet.submit(.theft, quantity: 8, stock: 7, note: "") == .blocked("Solo hay 7 uds"))
        #expect(AdjustSheet.submit(.theft, quantity: 8, stock: nil, note: "") == .ready("Registrar robo · 8 uds"))
        #expect(AdjustSheet.submit(.returnType, quantity: 8, stock: 7, note: "") == .ready("Agregar devolución · 8 uds"))
    }

    @Test func theLastChipFillsTheExpiredUnitsOrEverything() {
        #expect(AdjustSheet.fillChip(.expired, stock: 7, expired: 2) == .init(label: "Vencidas · 2", quantity: 2))
        #expect(AdjustSheet.fillChip(.expired, stock: 7, expired: 0) == nil)
        #expect(AdjustSheet.fillChip(.damage, stock: 7, expired: 2) == .init(label: "Todo · 7", quantity: 7))
        #expect(AdjustSheet.fillChip(.found, stock: 7, expired: 2) == nil)
    }

    @Test func warnsWhenVencidoReachesIntoGoodLotsOrACountIsFarOff() {
        #expect(AdjustSheet.expiredWarning(.expired, quantity: 3, expired: 2)
                == "Solo 2 uds están vencidas. Las demás saldrían de un lote vigente.")
        #expect(AdjustSheet.expiredWarning(.expired, quantity: 2, expired: 2) == nil)
        #expect(AdjustSheet.expiredWarning(.expired, quantity: 3, expired: nil) == nil)
        #expect(AdjustSheet.countWarning(change: -3, stock: 7)
                == "Diferencia de 3 uds (43%). Vuelve a contar antes de guardar.")
        #expect(AdjustSheet.countWarning(change: 2, stock: 3) == nil)
    }
}
