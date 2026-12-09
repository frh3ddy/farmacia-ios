import Foundation

// MARK: - Nuevo producto board copy
//
// docs/design/boards/NewProduct.dc.html: the bottom bar's "Falta" line, the Margen line, the availability
// subtitles and the initial lot's value at cost.

extension ProductDraft.Issue {
    /// The word in the bottom bar's "Falta: …" line.
    public var missingWord: String {
        switch self {
        case .nameMissing: "nombre"
        case .costNeeded: "costo"
        case .priceMissing, .priceNotPositive: "precio"
        case .barcodeInvalid: "código de barras"
        }
    }
}

extension ProductDraft {
    /// "Falta: nombre · precio", in form order; nil when Guardar can save.
    public var missingLine: String? {
        // One word per issue: the two price issues never come together.
        issues.isEmpty ? nil : "Falta: " + issues.map(\.missingWord).joined(separator: " · ")
    }

    /// Under "Vender en todas las sucursales": every store's name, or only the session's.
    public func locationNote(stores: [String], current: String?) -> String {
        guard soldAtAllLocations else { return "Solo en \(current ?? "esta sucursal")" }
        guard let last = stores.last, stores.count > 1 else { return stores.first ?? "Todas las sucursales" }
        return stores.dropLast().joined(separator: ", ") + " y " + last
    }

    /// Under "Sincronizar con Square".
    public var syncNote: String {
        syncToSquare ? "Crea el artículo con precio, SKU, código e inventario" : "Solo en Inventario · no aparece en el POS"
    }

    /// "valor del lote a costo": quantity × cost, or "falta costo".
    public var lotValue: String {
        guard let cost = costPrice, cost >= 0 else { return "falta costo" }
        return ReportFormat.currency(Double(initialStock ?? 0) * cost)
    }
}

extension PriceMargin {
    /// The Margen line: "40% · $8.00 por unidad".
    public var line: String {
        "\(Int(percent.rounded()))% · \(ReportFormat.currency(perUnit)) por unidad"
    }
}

extension PriceMargin {
    /// The board's Margen color (marginStyle): a loss is critical, under 25% (rounded) caution, else neutral (ink).
    public var boardTone: Tone {
        if perUnit < 0 { return .critical }
        return percent.rounded() < 25 ? .caution : .neutral
    }
}
