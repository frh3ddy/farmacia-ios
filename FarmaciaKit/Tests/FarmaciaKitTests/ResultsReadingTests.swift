import Foundation
import Testing
@testable import FarmaciaKit

/// Board Resultados, "En pocas palabras": sentences built from the numbers on screen.
@Suite("Results in a few words")
struct ResultsReadingTests {
    typealias Store = ResultsReading.Store
    typealias Unpaid = ResultsReading.Unpaid

    private static let lolita = StoreResultTests.result(sales: 125_300, returns: 500, cost: 79_870, yastas: 900, merma: 640,
                                                        expenses: [("RENT", 4_500), ("PAYROLL", 9_250)])
    private static let empty = StoreResultTests.result(sales: 0, returns: 0, cost: 0, yastas: 0, merma: 0, expenses: [])

    private func compare(_ oriente: StoreResult = StoreResultTests.result(), _ lolita: StoreResult = Self.lolita,
                         unpaid: [Unpaid?] = [nil, nil], netProfit: Decimal? = nil, month: ResultsReading.Month? = nil) -> [String] {
        ResultsReading.compare([Store(name: "Oriente", result: oriente, unpaid: unpaid[0]),
                                Store(name: "Lolita", result: lolita, unpaid: unpaid[1])],
                               general: 3_799, netProfit: netProfit ?? oriente.leaves + lolita.leaves - 3_799, month: month)
    }

    @Test("who sold less, what each keeps of $100, and what's left together, as on the board")
    func board() {
        #expect(compare() == [
            "Lolita vendió 33% menos que Oriente, y de cada $100 que vende le quedan $25 (a Oriente, $25).",
            "Las dos dejan dinero: juntas $78,065, y $74,266 después de gastos generales.",
        ])
    }

    @Test("given the one that sold less keeps more: pero, and the line that explains it")
    func keepsMore() {
        let lean = StoreResultTests.result(sales: 125_300, returns: 500, cost: 79_870, yastas: 900, merma: 640, expenses: [("RENT", 4_500)])
        let reads = compare(StoreResultTests.result(), lean)
        #expect(reads[0] == "Lolita vendió 33% menos que Oriente, pero de cada $100 que vende le quedan $33 (a Oriente, $25).")
        #expect(reads[1] == "La mayor diferencia está en la nómina: 6% de lo que vende Oriente y 0% en Lolita.")
    }

    @Test("given a difference that no line explains, it says so")
    func manySmall() {
        let near = StoreResultTests.result(sales: 100_000, returns: 0, cost: 65_000, yastas: 0, merma: 1_000, expenses: [("RENT", 5_000), ("PAYROLL", 5_500)])
        let far = StoreResultTests.result(sales: 90_000, returns: 0, cost: 59_400, yastas: 0, merma: 1_800, expenses: [("RENT", 5_400), ("PAYROLL", 5_850)])
        #expect(compare(near, far).contains("Ningún gasto explica solo la diferencia: son varios pequeños."))
    }

    @Test("given merma on one side and recovery on the other, it says which is which")
    func recoveredMerma() {
        let lost = StoreResultTests.result(sales: 100_000, returns: 0, cost: 60_000, yastas: 0, merma: 2_000, expenses: [])
        let found = StoreResultTests.result(sales: 90_000, returns: 0, cost: 54_000, yastas: 0, merma: -1_800, expenses: [])
        #expect(compare(lost, found).contains("La mayor diferencia está en la merma: Oriente perdió 2% de lo que vende y Lolita recuperó 2%."))
    }

    @Test("given a bigger gap the other way, it names the line that does explain it")
    func rightDirection() {
        // Lolita keeps less: its cost is 6 points better, but payroll takes 8 more.
        let oriente = StoreResultTests.result(sales: 100_000, returns: 0, cost: 60_000, yastas: 0, merma: 0, expenses: [("PAYROLL", 10_000), ("RENT", 5_000)])
        let lolita = StoreResultTests.result(sales: 90_000, returns: 0, cost: 48_600, yastas: 0, merma: 0, expenses: [("PAYROLL", 13_950), ("RENT", 6_300)])
        #expect(compare(oriente, lolita).contains("La mayor diferencia está en la nómina: 10% de lo que vende Oriente y 16% en Lolita."))
    }

    @Test("given a store that isn't in the list, no sentence about the whole business")
    func hiddenStore() {
        #expect(compare(netProfit: 80_000).last == "Las dos dejan dinero: juntas $78,065.")
    }

    @Test("given a store that loses, it says what it loses and that only one leaves money")
    func oneLoses() {
        let loses = StoreResultTests.result(sales: 125_300, returns: 500, cost: 79_870, yastas: 900, merma: 640, expenses: [("RENT", 57_800)])
        let reads = compare(StoreResultTests.result(), loses)
        #expect(reads[0] == "Lolita vendió 33% menos que Oriente, y de cada $100 que vende pierde $10 (a Oriente le quedan $25).")
        #expect(reads.last == "Solo Oriente deja dinero. Juntas: $34,015, y $30,216 después de gastos generales.")
    }

    @Test("given the same sales, neither sold less")
    func sameSales() {
        #expect(compare(StoreResultTests.result(), StoreResultTests.result()).first
            == "Oriente y Lolita vendieron casi lo mismo. De cada $100 que venden, a Oriente le quedan $25 y a Lolita le quedan $25.")
    }

    @Test("given three stores, which ones leave money, and no pairwise sentences")
    func threeStores() {
        let three = ["Oriente", "Lolita", "Centro"].map { Store(name: $0, result: StoreResultTests.result()) }
        #expect(ResultsReading.compare(three, general: 0, netProfit: 139_875, month: nil) == ["Las tres dejan dinero: juntas $139,875."])
    }

    @Test("given unpaid bills bigger than what's left, it says the store would lose money")
    func wouldLose() {
        let reads = ResultsReading.store(Store(name: "Oriente", result: StoreResultTests.result(), unpaid: Unpaid(total: 50_000, unknown: 0)),
                                         month: .init(name: "noviembre", isOver: false))
        #expect(reads.last == "Ojo: faltan gastos de noviembre sin pagar: $50,000. Con eso, Oriente perdería dinero.")
    }

    @Test("given a store without sales, it says that instead of comparing")
    func noSales() {
        #expect(compare(StoreResultTests.result(), Self.empty).first == "Lolita no tuvo ventas en este periodo.")
        #expect(compare(Self.empty, Self.empty) == ["No hubo ventas en este periodo."])
    }

    @Test("given a store that didn't load, no sentence compares or adds up")
    func missing() {
        let reads = ResultsReading.compare([Store(name: "Oriente", result: StoreResultTests.result()), Store(name: "Lolita", result: nil)],
                                           general: 3_799, netProfit: 0, month: nil)
        #expect(reads.isEmpty)
    }

    @Test("given unpaid bills this month, what each would keep after paying them")
    func unpaid() {
        let reads = compare(unpaid: [Unpaid(total: 5_622, unknown: 0), Unpaid(total: 3_844, unknown: 1)], month: .init(name: "noviembre", isOver: false))
        #expect(reads[1] == "Ojo: faltan gastos de noviembre sin pagar: Oriente $5,622 y Lolita $3,844 (y 1 gasto sin monto). "
            + "Con eso, de cada $100 le quedarían $22 a Oriente y $22 a Lolita.")
    }

    @Test("given a month that's over, it says it closed")
    func closed() {
        let reads = compare(unpaid: [Unpaid(total: 737, unknown: 0), nil], month: .init(name: "octubre", isOver: true))
        #expect(reads[1] == "Ojo: octubre ya cerró, pero faltan gastos sin pagar: Oriente $737. Con eso, de cada $100 le quedarían $25 a Oriente.")
    }

    @Test("given Square down, payroll is named without an amount, and the estimate says it's not in")
    func squareDown() {
        let reads = compare(unpaid: [Unpaid(total: 320, unknown: 0, isPayrollMissing: true), Unpaid(total: 0, unknown: 0, isPayrollMissing: true)],
                            month: .init(name: "noviembre", isOver: false))
        #expect(reads[1] == "Ojo: faltan gastos de noviembre sin pagar: Oriente $320 más su nómina y la nómina de Lolita. "
            + "Con eso, de cada $100 le quedarían $25 a Oriente, sin contar la nómina.")
    }

    @Test("given one store: what goods earn, what expenses and merma take")
    func oneStore() {
        let reads = ResultsReading.store(Store(name: "Oriente", result: StoreResultTests.result(), unpaid: Unpaid(total: 5_622, unknown: 0)),
                                         month: .init(name: "noviembre", isOver: false))
        #expect(reads == [
            "De cada $100 que vende Oriente, $35 son ganancia en mercancía; los gastos se llevan $10 y la merma $0.7.",
            "Ojo: faltan gastos de noviembre sin pagar: $5,622. Con eso, de cada $100 le quedarían $22.",
        ])
    }

    @Test("given a manager, goods only")
    func manager() {
        let reads = ResultsReading.store(Store(name: "Oriente", result: StoreResultTests.result(expenses: nil)), month: nil)
        #expect(reads == ["De cada $100 que vende Oriente en productos, $35 son ganancia en mercancía y la merma se lleva $0.7."])
    }

    @Test("given one store without sales or with nothing lost")
    func oneStoreEdges() {
        #expect(ResultsReading.store(Store(name: "Oriente", result: Self.empty), month: nil) == ["Oriente no tuvo ventas en este periodo."])
        #expect(ResultsReading.store(Store(name: "Oriente", result: StoreResultTests.result(merma: 0, expenses: nil)), month: nil)
            == ["De cada $100 que vende Oriente en productos, $35 son ganancia en mercancía."])
    }
}
