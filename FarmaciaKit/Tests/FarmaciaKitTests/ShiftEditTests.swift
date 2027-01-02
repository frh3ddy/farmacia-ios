import Foundation
import Testing
@testable import FarmaciaKit

// S24 step 5 (D7, D8): the "Ajustar turno" sheet.
struct ShiftEditTests {
    typealias F = NominaFixtures
    static let monday = F.week[0] // 16 nov 8:00 – 2:48 p.m., Oriente, $170.00

    func edit(_ shift: PayrollSummaryRecord.Shift = monday, paysByHour: Bool = true) -> ShiftEdit {
        ShiftEdit(shift: shift, personName: "Jaquelín Perez Asencion", storeName: "Oriente", paysByHour: paysByHour,
                  now: F.now)
    }

    @Test("given a closed shift and salida moved to 2:57, the diff and a body with only endAt")
    func moveSalida() throws {
        var e = edit()
        e.setSalida(F.at(16, "14:57"))
        #expect(e.diff == [.init(label: "Salida", value: "2:48 p.m. → 2:57 p.m."),
                           .init(label: "Duración", value: "6:48 → 6:57"),
                           .init(label: "Pago del día", value: "$170.00 → $173.75")])
        #expect(e.body == ShiftUpdateBody(startAt: nil, endAt: "2026-11-16T14:57:00-06:00"))
        #expect(e.canSave)
        #expect(e.saveLabel == "Guardar cambios")
        let json = String(decoding: try JSONEncoder().encode(e.body), as: UTF8.self)
        #expect(json == #"{"endAt":"2026-11-16T14:57:00-06:00"}"#)
    }

    @Test("given a time picked on any day, the entrada stays on the shift's day")
    func entradaDay() {
        var e = edit()
        e.setEntrada(F.at(20, "07:45"))
        #expect(e.entrada == F.at(16, "07:45"))
        #expect(e.body == ShiftUpdateBody(startAt: "2026-11-16T07:45:00-06:00", endAt: nil))
        #expect(e.diff.first == .init(label: "Entrada", value: "8:00 a.m. → 7:45 a.m."))
    }

    @Test("given no change, canSave false and Sin cambios, with the duration and pay line")
    func noChange() {
        var e = edit()
        e.setSalida(F.at(16, "14:48"))
        #expect(!e.canSave)
        #expect(e.saveLabel == "Sin cambios")
        #expect(e.body == nil)
        #expect(e.durationNow == "6:48 · $170.00")
    }

    @Test("given an open shift and the switch on, salida = now to the minute and only endAt is sent")
    func closeOpen() {
        let open = F.shift("now", day: 23, "08:00", nil, cost: "192.50")
        var e = edit(open)
        #expect(e.showsSwitch)
        #expect(!e.hasSalida)
        #expect(e.salidaHint == "Sigue en turno: el tiempo cuenta hasta ahora")
        e.setHasSalida(true)
        #expect(e.salida == F.at(23, "15:42"))
        #expect(e.salidaHint == "Apágalo si sigue trabajando")
        #expect(e.body == ShiftUpdateBody(startAt: nil, endAt: "2026-11-23T15:42:00-06:00"))
        #expect(e.diff.first == .init(label: "Salida", value: "sin salida → 3:42 p.m."))
    }

    @Test("given a closed shift, no switch: endAt null is never sent")
    func noReopen() {
        var e = edit()
        #expect(!e.showsSwitch)
        e.setHasSalida(false)
        #expect(e.hasSalida)
        #expect(e.body == nil)
    }

    @Test("given entrada 10:00 p.m. and salida 6:00 a.m., the salida is the next day (+1 día), 8:00")
    func overnight() {
        let night = F.shift("n", day: 16, "22:00", "23:00", cost: "25.00")
        var e = edit(night)
        e.setSalida(F.at(16, "06:00"))
        #expect(e.salida == F.at(17, "06:00"))
        #expect(e.salidaIsNextDay)
        #expect(e.diff.contains(.init(label: "Duración", value: "1:00 → 8:00")))
    }

    @Test("given salida = entrada, the error; given a salida after now, the future error")
    func errors() {
        var same = edit()
        same.setSalida(F.at(16, "08:00"))
        #expect(same.error == "La salida debe ser después de la entrada.")
        #expect(!same.canSave)
        var moved = edit()
        moved.setEntrada(F.at(16, "14:48"))
        #expect(moved.error == "La salida debe ser después de la entrada.")

        let open = F.shift("now", day: 23, "08:00", nil, cost: "192.50")
        var late = edit(open)
        late.setHasSalida(true)
        late.setSalida(F.at(23, "16:30"))
        #expect(late.error == "No puede ser después de ahora.")
        #expect(!late.canSave)
    }

    @Test("given a fixed-salary person, no Pago del día line")
    func fixed() {
        var e = edit(paysByHour: false)
        e.setSalida(F.at(16, "14:57"))
        #expect(!e.diff.contains { $0.label == "Pago del día" })
        #expect(edit(paysByHour: false).durationNow == "6:48")
    }

    @Test("given a shift in last week, the paid-week line; this week, none")
    func pastWeek() {
        #expect(edit().pastWeekNote(today: F.today) == "Si esta semana ya se pagó, el cambio no corrige el gasto: ajústalo en Gastos.")
        #expect(edit(F.shift("now", day: 23, "08:00", nil, cost: "1")).pastWeekNote(today: F.today) == nil)
    }

    @Test("given delete of 16 nov, the confirm title and text, and both toasts")
    func delete() {
        let e = edit()
        #expect(e.whoLine == "Jaquelín Perez Asencion · lunes 16 de noviembre · Oriente")
        #expect(e.deleteTitle == "¿Eliminar el turno del lunes 16 de noviembre?")
        #expect(e.deleteText == "Se borra de Square y deja de contar en la nómina (6:48 · $170.00). Úsalo solo si marcó entrada por error. No se puede deshacer.")
        #expect(edit(paysByHour: false).deleteText.hasPrefix("Se borra de Square y deja de contar en la nómina (6:48). "))
        #expect(e.savedToast == "Turno del lunes 16 de noviembre guardado en Square")
        #expect(e.deletedToast == "Turno del lunes 16 de noviembre eliminado")
    }

    // H1 (review): a closed shift longer than a day keeps its salida's day until the salida is edited.
    static let long = PayrollSummaryRecord.Shift(id: "long", day: StoreDay(year: 2026, month: 11, day: 16),
                                                 startAt: F.at(16, "20:00"), endAt: F.at(17, "21:00"), workedMinutes: 1500,
                                                 hourlyRate: 25, cost: 625, locationId: "ori", locationName: "Oriente")

    @Test("given a 25 h closed shift, untouched, isChanged false and body nil")
    func longUntouched() {
        let e = edit(Self.long)
        #expect(!e.isChanged)
        #expect(e.body == nil)
        #expect(e.error == nil)
        #expect(e.salida == F.at(17, "21:00"))
        #expect(e.durationNow == "25:00 · $625.00")
    }

    @Test("given a 25 h shift with its entrada moved, the body has startAt only")
    func longEntradaMoved() {
        var e = edit(Self.long)
        e.setEntrada(F.at(16, "20:30"))
        #expect(e.body == ShiftUpdateBody(startAt: "2026-11-16T20:30:00-06:00", endAt: nil))
        #expect(e.diff.contains(.init(label: "Duración", value: "25:00 → 24:30")))
    }

    @Test("given an exactly 24 h closed shift, untouched, no error; its salida picked at the same time, still unchanged")
    func exactly24() {
        let day = PayrollSummaryRecord.Shift(id: "d", day: StoreDay(year: 2026, month: 11, day: 16),
                                             startAt: F.at(16, "08:00"), endAt: F.at(17, "08:00"), workedMinutes: 1440,
                                             hourlyRate: 25, cost: 600, locationId: "ori", locationName: "Oriente")
        var e = edit(day)
        #expect(e.error == nil)
        #expect(!e.isChanged)
        e.setSalida(F.at(17, "08:00"))
        #expect(e.error == nil)
        #expect(!e.isChanged)
    }

    // Square closes a forgotten shift 24 h after its entrada: the picked salida is when the person really left.
    @Test("given a 2 p.m. shift closed by itself 24 h later, the salida picked is the first one after the entrada", arguments: [
        ("22:00", 16, "", "24:00 → 8:00"), ("23:30", 16, "", "24:00 → 9:30"), ("15:00", 16, "", "24:00 → 1:00"),
        ("01:00", 17, " +1 día", "24:00 → 11:00"),
    ])
    func forgotten(time: String, day: Int, dayText: String, duration: String) {
        let shift = PayrollSummaryRecord.Shift(id: "f", day: StoreDay(year: 2026, month: 11, day: 16),
                                               startAt: F.at(16, "14:00"), endAt: F.at(17, "14:00"), workedMinutes: 1440,
                                               hourlyRate: 25, cost: 600, locationId: "ori", locationName: "Oriente")
        var e = edit(shift)
        // The wheel passes through other times, and always hands over the day it shows.
        e.setSalida(F.at(17, "01:00"))
        e.setSalida(F.at(17, time))
        #expect(e.salida == F.at(day, time))
        #expect(e.salidaDayText == dayText)
        #expect(e.diff.contains(.init(label: "Duración", value: duration)))
        #expect(e.error == nil)
    }

    @Test("given a 25 h shift with 9:30 p.m. picked, 1:30 h, not 25:30")
    func longSalidaPicked() {
        var e = edit(Self.long)
        e.setSalida(F.at(16, "21:30"))
        #expect(e.salida == F.at(16, "21:30"))
        #expect(e.diff.contains(.init(label: "Duración", value: "25:00 → 1:30")))
        #expect(e.body == ShiftUpdateBody(startAt: nil, endAt: "2026-11-16T21:30:00-06:00"))
    }

    @Test("given a 25 h shift with the picker scrolled away and back to 9:00 p.m., unchanged and not isChanged")
    func longPickerBack() {
        var e = edit(Self.long)
        e.setSalida(F.at(16, "06:00"))
        e.setSalida(F.at(16, "21:00"))
        #expect(e.salida == F.at(17, "21:00"))
        #expect(!e.isChanged)
        #expect(e.body == nil)
    }

    @Test("given a 73 h shift with a time picked, it ends the day it started")
    func threeDays() {
        let long = PayrollSummaryRecord.Shift(id: "l", day: StoreDay(year: 2026, month: 11, day: 16),
                                              startAt: F.at(16, "20:00"), endAt: F.at(19, "21:00"), workedMinutes: 4380,
                                              hourlyRate: 25, cost: 1825, locationId: "ori", locationName: "Oriente")
        var e = edit(long)
        e.setSalida(F.at(16, "22:00"))
        #expect(e.salida == F.at(16, "22:00"))
        #expect(e.salidaDayText == "")
    }

    // Review of 16b0e40: an ordinary overnight shift must not gain a day when its salida is corrected.
    static let overnight = PayrollSummaryRecord.Shift(id: "o", day: StoreDay(year: 2026, month: 11, day: 16),
                                                      startAt: F.at(16, "22:00"), endAt: F.at(17, "06:00"), workedMinutes: 480,
                                                      hourlyRate: 25, cost: 200, locationId: "ori", locationName: "Oriente")

    @Test("given an overnight 10 p.m.–6 a.m. shift with 11:30 p.m. picked, the same day, 1:30")
    func overnightBeforeMidnight() {
        var e = edit(Self.overnight)
        e.setSalida(F.at(17, "23:30"))
        #expect(e.salida == F.at(16, "23:30"))
        #expect(e.salidaDayText == "")
        #expect(e.diff.contains(.init(label: "Duración", value: "8:00 → 1:30")))
    }

    @Test("given an overnight 10 p.m.–6 a.m. shift with 7:00 a.m. picked, the next day, 9:00")
    func overnightLater() {
        var e = edit(Self.overnight)
        e.setSalida(F.at(16, "07:00"))
        #expect(e.salida == F.at(17, "07:00"))
        #expect(e.diff.contains(.init(label: "Duración", value: "8:00 → 9:00")))
    }

    @Test("given a same-day shift with a time before the entrada picked, still +1 día")
    func sameDayEarlier() {
        var e = edit()
        e.setSalida(F.at(16, "07:00"))
        #expect(e.salida == F.at(17, "07:00"))
        #expect(e.salidaDayText == " +1 día")
        #expect(e.diff.first == .init(label: "Salida", value: "2:48 p.m. → 7:00 a.m. +1 día"))
    }

    @Test("given a fixed salary or no rate, the label reads Duración; else Duración · pago")
    func durationLabel() {
        #expect(edit().durationLabel == "Duración · pago")
        #expect(edit(paysByHour: false).durationLabel == "Duración")
    }
}
