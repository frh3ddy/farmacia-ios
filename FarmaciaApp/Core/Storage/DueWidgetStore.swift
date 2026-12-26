import Foundation
import WidgetKit
import FarmaciaKit

/// What the app leaves for its widget, in the storage both can open (the app group). In both targets.
enum DueWidgetStore {
    private static let defaults = UserDefaults(suiteName: DueWidget.group(bundleId: Bundle.main.bundleIdentifier ?? "")) ?? .standard

    /// Nil: nobody who may see the bills has signed in.
    static var data: DueWidget? {
        get { defaults.data(forKey: "widget.datos").flatMap { try? JSONDecoder().decode(DueWidget.self, from: $0) } }
        set { set(newValue.flatMap { try? JSONEncoder().encode($0) }, "widget.datos") }
    }

    /// Nil: both stores.
    static var storeId: String? {
        get { defaults.string(forKey: "widget.sucursal") }
        set { set(newValue, "widget.sucursal") }
    }

    static var showsLockAmounts: Bool {
        get { defaults.bool(forKey: "avisos.montos") }
        set { set(newValue, "avisos.montos") }
    }

    private static func set(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
