import Foundation

// MARK: - Tab Reset
//
// After a store switch, tabs are rebuilt so no screen keeps the previous
// store's data or the previous role's access.
//
// - From `LocationSwitchView` (Inicio's root or Más → Ajustes): every tab but
//   the selected one. That tab hosts the switch screen, already shows nothing
//   store-bound, and rebuilding it would cut its success animation short.
// - From the store switcher sheet on a tab root (S0): every tab, the selected
//   one too, because its root shows the old store.

public enum TabReset {
    public enum Source: Sendable {
        case sheet
        case switchScreen
    }

    public static func tabsToReset<Tab: Equatable>(all: [Tab], selected: Tab) -> [Tab] {
        all.filter { $0 != selected }
    }

    public static func tabsToReset<Tab: Equatable>(all: [Tab], selected: Tab, source: Source) -> [Tab] {
        switch source {
        case .sheet: all
        case .switchScreen: tabsToReset(all: all, selected: selected)
        }
    }
}
