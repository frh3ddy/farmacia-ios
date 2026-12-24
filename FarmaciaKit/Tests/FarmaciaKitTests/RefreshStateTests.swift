import Foundation
import Testing
@testable import FarmaciaKit

/// Inicio loads four things apart; one that fails keeps its old figure, so the screen must say so.
@Suite("How old Inicio's figures are")
struct RefreshStateTests {
    private let ten = Date(timeIntervalSince1970: 36_000), eleven = Date(timeIntervalSince1970: 39_600)
    private func note(_ state: RefreshState) -> String? { state.note { $0 == ten ? "10:00" : "11:00" } }

    @Test("given everything loaded, should say nothing")
    func allLoaded() {
        var state = RefreshState()
        state.finish([true, true], at: ten)
        #expect(note(state) == nil && !state.hasFailed)
    }

    @Test("given any failure on a refresh, should give the time of the last complete load")
    func refreshFailed() {
        var state = RefreshState()
        state.finish([true, true], at: ten)
        state.finish([true, false], at: eleven)
        #expect(note(state) == "No se actualizó todo · hay datos de las 10:00")
        state.finish([true, true], at: eleven)
        #expect(note(state) == nil)
    }

    @Test("given a first load that only got part, should say some of it is missing")
    func firstLoadPartial() {
        var state = RefreshState()
        state.finish([true, false], at: ten)
        #expect(note(state) == "Algunos datos no cargaron. Desliza hacia abajo para actualizar.")
    }

    @Test("given a cancelled load, should change nothing")
    func cancelled() {
        var state = RefreshState()
        state.finish([true, true], at: ten)
        state.finish([true, nil], at: eleven)
        #expect(state == { var s = RefreshState(); s.finish([true, true], at: ten); return s }())
    }
}
