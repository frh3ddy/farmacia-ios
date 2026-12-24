import Foundation

// MARK: - Costo pencil
//
// The board puts a pencil on Costo in the detail. It leads to Movimientos (where costs change, through receivings),
// not to an edit field. Owner and manager only (Fredy, D4); a product that doesn't track stock has no Movimientos.

public enum CostPencil {
    public static func isVisible(isManagerOrOwner: Bool, tracksInventory: Bool?) -> Bool {
        isManagerOrOwner && tracksInventory != false
    }
}
