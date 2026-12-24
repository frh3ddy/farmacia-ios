import Foundation
import Testing
@testable import FarmaciaKit

struct ScanEntryTests {
    @Test("given where the scanner opens, the mode should be fixed by it: Productos consults, Inventario › Recibir receives, Conteo general counts")
    func modeByEntry() {
        #expect(ScanEntry.productos.mode(canManageInventory: true) == .consult)
        #expect(ScanEntry.recibir.mode(canManageInventory: true) == .receive)
        #expect(ScanEntry.conteo.mode(canManageInventory: true) == .count)
    }

    @Test("given a cashier, any entry should only consult (the API refuses receiving and counting)")
    func cashierConsults() {
        for entry in [ScanEntry.productos, .recibir, .conteo] {
            #expect(entry.mode(canManageInventory: false) == .consult)
        }
    }

    @Test("given Recibir without a supplier choice, the camera should ask who it is from before scanning; other modes never ask")
    func supplierGate() {
        #expect(ScanSetup.needsSupplier(mode: .receive, supplierChosen: false))
        #expect(!ScanSetup.needsSupplier(mode: .receive, supplierChosen: true))
        #expect(!ScanSetup.needsSupplier(mode: .consult, supplierChosen: false))
        #expect(!ScanSetup.needsSupplier(mode: .count, supplierChosen: false))
    }

    @Test("given each view of the one sheet, should pick its height: small to search, medium for a product, full for search results and the summary")
    func sheetDetents() {
        #expect(ScanSheetView.idle.detent == .small)
        #expect(ScanSheetView.product.detent == .medium)
        #expect(ScanSheetView.unknownCode.detent == .medium)
        #expect(ScanSheetView.searching.detent == .large)
        #expect(ScanSheetView.summary.detent == .large)
    }

    @Test("given typing in the search or a session summary, should show those over a product; a product over idle")
    func sheetView() {
        #expect(ScanSheetView.current(isSearching: false, hasProduct: false, unknownCode: false, showsSummary: false) == .idle)
        #expect(ScanSheetView.current(isSearching: false, hasProduct: true, unknownCode: false, showsSummary: false) == .product)
        #expect(ScanSheetView.current(isSearching: false, hasProduct: false, unknownCode: true, showsSummary: false) == .unknownCode)
        #expect(ScanSheetView.current(isSearching: true, hasProduct: true, unknownCode: false, showsSummary: false) == .searching)
        #expect(ScanSheetView.current(isSearching: true, hasProduct: true, unknownCode: false, showsSummary: true) == .summary)
    }

    @Test("given the search is in use, a read should be ignored so a stray barcode can't open a product; also ignored until the supplier is chosen")
    func cameraRuns() {
        #expect(ScanSetup.cameraRuns(mode: .receive, supplierChosen: true, isSearching: false))
        #expect(!ScanSetup.cameraRuns(mode: .receive, supplierChosen: true, isSearching: true))
        #expect(!ScanSetup.cameraRuns(mode: .receive, supplierChosen: false, isSearching: false))
        #expect(ScanSetup.cameraRuns(mode: .consult, supplierChosen: false, isSearching: false))
        #expect(!ScanSetup.cameraRuns(mode: .count, supplierChosen: false, isSearching: true))
    }
}
