import Testing
@testable import FarmaciaKit

struct TabResetTests {
    enum Tab: CaseIterable { case dashboard, products, alerts, more }

    @Test("given a store change while Más is selected, should rebuild Inicio, Productos and Alertas but not Más")
    func moreSelected() {
        #expect(TabReset.tabsToReset(all: Tab.allCases, selected: .more) == [.dashboard, .products, .alerts])
    }

    @Test("given Inicio selected, should rebuild the other three")
    func dashboardSelected() {
        #expect(TabReset.tabsToReset(all: Tab.allCases, selected: .dashboard) == [.products, .alerts, .more])
    }

    @Test("given a switch from a tab root's sheet, should reset every tab, the selected one too (its root shows the old store)")
    func fromSheet() {
        #expect(TabReset.tabsToReset(all: Tab.allCases, selected: .products, source: .sheet) == Tab.allCases)
    }

    @Test("given a switch from LocationSwitchView, should reset every tab but the selected one")
    func fromSwitchScreen() {
        #expect(TabReset.tabsToReset(all: Tab.allCases, selected: .more, source: .switchScreen) == [.dashboard, .products, .alerts])
    }
}
