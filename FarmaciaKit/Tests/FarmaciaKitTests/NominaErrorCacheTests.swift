import Foundation
import Testing
@testable import FarmaciaKit

// S24 step 6 (D10, D11): errors by status, never by message text; the session cache.
struct NominaErrorTests {
    @Test("given a 502 on a shift write, the API's message (Spanish since 469c9df); on a load, our line")
    func squareDown() {
        let refused = NetworkError.from(statusCode: 502, body: Data(#"{"message":"Square no aceptó el cambio del turno; no se cambió nada"}"#.utf8))!
        let unread = NetworkError.from(statusCode: 502, body: Data(#"{"message":"No pudimos leer el turno en Square; inténtalo de nuevo"}"#.utf8))!
        #expect(NominaError.text(refused, action: .save) == "Square no aceptó el cambio del turno; no se cambió nada")
        #expect(NominaError.text(unread, action: .delete) == "No pudimos leer el turno en Square; inténtalo de nuevo")
        let fetch = NetworkError.from(statusCode: 502, body: Data(#"{"message":"Failed to fetch timecards from Square"}"#.utf8))!
        #expect(NominaError.text(fetch, action: .load) == "Square no respondió. Intenta de nuevo en un momento.")
    }

    @Test("given a 5xx with an empty message on a write, our line per action")
    func squareDownNoMessage() {
        #expect(NominaError.text(NetworkError.serverError(message: ""), action: .save) == "Square no aceptó el cambio; no se cambió nada. Intenta de nuevo.")
        #expect(NominaError.text(NetworkError.serverError(message: ""), action: .delete) == "Square no borró el turno. Intenta de nuevo.")
    }

    @Test("given a 404 or a 400 with a Spanish message, that message")
    func apiMessage() {
        let missing = NetworkError.from(statusCode: 404, body: Data(#"{"message":"No se encontró el turno x en Square"}"#.utf8))!
        let late = NetworkError.from(statusCode: 400, body: Data(#"{"message":"No puedes registrar horas futuras"}"#.utf8))!
        #expect(NominaError.text(missing, action: .save) == "No se encontró el turno x en Square")
        #expect(NominaError.text(late, action: .save) == "No puedes registrar horas futuras")
    }

    @Test("given a 403 with the server's reason, show it (store check or role at that store, ops #20)")
    func forbidden() {
        let denied = NetworkError.from(statusCode: 403, body: Data(#"{"message":"No tienes acceso a esta sucursal"}"#.utf8))!
        let role = NetworkError.from(statusCode: 403, body: Data(#"{"message":"Tu rol en esa sucursal no permite esto"}"#.utf8))!
        #expect(NominaError.text(denied, action: .delete) == "No tienes acceso a esta sucursal")
        #expect(NominaError.text(role, action: .save) == "Tu rol en esa sucursal no permite esto")
    }

    @Test("given a 403 with no body, the access line")
    func forbiddenNoBody() {
        let denied = NetworkError.from(statusCode: 403, body: Data())!
        #expect(NominaError.text(denied, action: .save) == "No tienes acceso a esta sucursal.")
    }

    @Test("given a cancelled load (store switch), it should be ignored, not shown as an error")
    func cancelled() {
        #expect(NominaError.isCancelled(CancellationError()))
        #expect(NominaError.isCancelled(NetworkError.cancelled))
        #expect(!NominaError.isCancelled(NetworkError.timeout))
    }

    @Test("given no network or a timeout, offline; a 502, not")
    func offline() {
        #expect(NominaError.isOffline(NetworkError.networkUnavailable))
        #expect(NominaError.isOffline(NetworkError.timeout))
        #expect(!NominaError.isOffline(NetworkError.serverError(message: "x")))
    }
}

struct NominaCacheTests {
    typealias F = NominaFixtures
    static let record = try! JSONDecoder().decode(PayrollSummaryEnvelope.self,
                                                  from: Data(NominaModelsTests.summaryJSON.utf8)).data
    let week1 = NominaPeriod.week(offset: 1).bounds(today: F.today)
    let week2 = NominaPeriod.week(offset: 2).bounds(today: F.today)
    let week0 = NominaPeriod.week(offset: 0).bounds(today: F.today)

    @Test("given Jaquelín cached for 9–15 and 16–22 nov and asked for 23–29 offline, Ver lo guardado: 16 – 22 nov")
    func savedOther() throws {
        var cache = NominaCache(session: "emp|ori")
        cache.store(Self.record, member: "jaq", scope: nil, period: week2, at: F.now, session: "emp|ori")
        cache.store(Self.record, member: "jaq", scope: nil, period: week1, at: F.now, session: "emp|ori")
        #expect(cache.summary(member: "jaq", scope: nil, period: week0) == nil)
        let saved = try #require(cache.latestSaved(member: "jaq", scope: nil))
        #expect(saved == week1)
        #expect(NominaCache.savedLabel(saved) == "Ver lo guardado: 16 – 22 nov")
        #expect(NominaPeriod.containing(saved, today: F.today) == .week(offset: 1))
        #expect(cache.latestSaved(member: "mar", scope: nil) == nil)
    }

    @Test("given another session (store switch, other employee), the cache should be empty")
    func reset() {
        var cache = NominaCache(session: "emp|ori")
        cache.store(Self.record, member: "jaq", scope: nil, period: week1, at: F.now, session: "emp|ori")
        cache.storeTeam(members: [], config: [], at: F.now, session: "emp|ori")
        cache.reset(session: "emp|ori")
        #expect(cache.summary(member: "jaq", scope: nil, period: week1) != nil)
        cache.reset(session: "emp|lol")
        #expect(cache.summary(member: "jaq", scope: nil, period: week1) == nil)
        #expect(cache.team == nil)
    }

    @Test("given an answer asked for in another session, it should not enter this one's cache")
    func lateAnswer() {
        var cache = NominaCache(session: "emp|ori")
        cache.reset(session: "other|ori")
        cache.storeTeam(members: [], config: [], at: F.now, session: "emp|ori")
        cache.store(Self.record, member: "jaq", scope: nil, period: week1, at: F.now, session: "emp|ori")
        #expect(cache.team == nil)
        #expect(cache.summary(member: "jaq", scope: nil, period: week1) == nil)
    }

    @Test("given a month or a range saved, the period it goes back to")
    func containing() {
        let nov = NominaPeriod.month(offset: 0).bounds(today: F.today)
        #expect(NominaPeriod.containing(nov, today: F.today) == .month(offset: 0))
        let r = StoreDay(year: 2026, month: 11, day: 1)...StoreDay(year: 2026, month: 11, day: 15)
        #expect(NominaPeriod.containing(r, today: F.today) == .custom(r.lowerBound, r.upperBound))
    }

    @Test("given something saved at 9:15 a.m. today, the offline banner text")
    func staleText() {
        let saved = StoreClock.date("2026-11-23T09:15:00-06:00")!
        #expect(NominaCache.staleText(savedAt: saved, now: F.now) == "Guardado hoy a las 9:15 a.m. Pudo cambiar en Square desde entonces. Para ajustar turnos necesitas conexión.")
        let yesterday = StoreClock.date("2026-11-22T18:05:00-06:00")!
        #expect(NominaCache.staleText(savedAt: yesterday, now: F.now).hasPrefix("Guardado el 22 nov a las 6:05 p.m."))
    }
}
