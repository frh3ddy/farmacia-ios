import Foundation

// MARK: - Fusionar productos (S38 #21 slice 4, owner only)
//
// Board: farmacia-design boards/Editar.dc.html, the merge sheet. API (farmacia-ops
// `product-merge.ts`): GET /products/:id/merge-preview?into=<keptId> and
// POST /products/:id/merge { intoProductId }; `:id` is merged away and archived,
// `intoProductId` stays. No undo.

public struct MergePreview: Decodable, Equatable, Sendable {
    public struct Barcode: Decodable, Equatable, Sendable {
        public let code: String
        /// "EXTRA" or "RETIRED" on the kept product (text, so a new kind can't fail the sheet).
        public let becomes: String
    }

    public struct Store: Decodable, Equatable, Sendable {
        public let locationId: String
        public let name: String
        public let units: Int
        public let keptBefore: Int
        public let keptAfter: Int
    }

    public struct Lots: Decodable, Equatable, Sendable {
        public let count: Int
        public let units: Int
        public let byStore: [Store]
    }

    public struct Movements: Decodable, Equatable, Sendable {
        public let saleItems: Int
        public let receivings: Int
        public let adjustments: Int
        public let transfers: Int
        public let countLines: Int
    }

    public struct SupplierCost: Decodable, Equatable, Sendable {
        public let supplierName: String
        public let cost: Decimal

        private enum CodingKeys: String, CodingKey { case supplierName, cost }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            supplierName = try c.decode(String.self, forKey: .supplierName)
            // The API sends `Number(cost)`; a Double's shortest text is the exact amount ("11.45").
            let text: String
            if let stringCost = try? c.decode(String.self, forKey: .cost) {
                text = stringCost
            } else {
                text = String(try c.decode(Double.self, forKey: .cost))
            }
            guard let cost = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
                throw DecodingError.dataCorruptedError(forKey: .cost, in: c, debugDescription: "Not an amount: \(text)")
            }
            self.cost = cost
        }
    }

    public let barcodes: [Barcode]
    public let lots: Lots
    public let movements: Movements
    public let supplierCosts: [SupplierCost]
    /// The merged product's Square links; its item is archived in Square.
    public let squareLinks: Int
}

public struct MergePreviewResponse: Decodable, Sendable {
    public let data: MergePreview
}

/// `kept` (a raw product row) isn't decoded: the app refetches this product.
public struct MergeResult: Decodable, Equatable, Sendable {
    public struct Moved: Decodable, Equatable, Sendable {
        public let lots: Int
        public let adjustments: Int
        public let receivings: Int
        public let saleItems: Int
        public let transfers: Int
        public let countLines: Int
        public let barcodes: Int
    }

    public let mergedId: String
    public let moved: Moved
    public let squareLinks: Int
}

public struct MergeResultResponse: Decodable, Sendable {
    public let data: MergeResult
}

public struct MergeRequest: Encodable, Sendable {
    public let intoProductId: String

    public init(intoProductId: String) {
        self.intoProductId = intoProductId
    }
}

/// The merge sheet's words, from the preview.
public struct MergeSummary: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public let label: String
        public let value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    /// Why a preview or a merge failed, and whether trying again can help.
    public struct Failure: Equatable, Sendable {
        public let message: String
        public let canRetry: Bool
    }

    public let leavingCaption = "Se archiva"
    public let leavingName: String
    public let keptName: String
    public let lines: [Line]
    public let foot: String

    public static let noUndo = "No se puede deshacer."

    public init(preview: MergePreview, mergedName: String, keptName: String) {
        leavingName = mergedName
        self.keptName = keptName

        var lines: [Line] = preview.barcodes.map {
            Line(label: "Código", value: "\($0.code) · \($0.becomes == "RETIRED" ? "ya no llega" : "adicional")")
        }
        let lots = preview.lots
        if lots.count == 0 {
            lines.append(Line(label: "Existencia", value: "0 uds"))
        } else {
            let units = "\(lots.units) \(lots.units == 1 ? "ud" : "uds")"
            let lotText = "\(lots.count) \(lots.count == 1 ? "lote" : "lotes")"
            let stores = lots.byStore.map(\.name).joined(separator: ", ")
            lines.append(Line(label: "Existencia", value: stores.isEmpty ? "\(units) en \(lotText)" : "\(units) en \(lotText) · \(stores)"))
        }
        let m = preview.movements
        let kinds: [(Int, String)] = [(m.saleItems, "ventas"), (m.receivings, "recepción"), (m.adjustments, "ajuste"),
                                      (m.transfers, "traslado"), (m.countLines, "conteo")]
        let total = kinds.reduce(0) { $0 + $1.0 }
        if total == 0 {
            lines.append(Line(label: "Movimientos", value: "Ninguno"))
        } else {
            lines.append(Line(label: "Movimientos", value: "\(total) · \(Self.list(kinds.filter { $0.0 > 0 }.map(\.1)))"))
        }
        if !preview.supplierCosts.isEmpty {
            let costs = preview.supplierCosts.map { "\($0.supplierName) \(ExpenseFormat.money($0.cost))" }.joined(separator: ", ")
            lines.append(Line(label: "Costos de proveedor", value: costs))
        }
        lines.append(Line(label: "Se mantiene", value: "nombre, precio y foto de este"))
        self.lines = lines

        var foot = lots.byStore.isEmpty
            ? ["Las existencias no cambian."]
            : lots.byStore.map { "\($0.name) pasa de \($0.keptBefore) a \(Units.text($0.keptAfter))." }
        foot.append(preview.squareLinks > 0
            ? "El producto archivado sale de Square; sus ventas pasadas se quedan en el historial de este."
            : "Sus ventas pasadas se quedan en el historial de este.")
        self.foot = foot.joined(separator: " ")
    }

    /// "a", "a y b", "a, b y c".
    private static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " y " + items[items.count - 1]
    }

    public static func toast(units: Int) -> String {
        switch units {
        case ..<1: "Productos fusionados"
        case 1: "Productos fusionados · 1 ud pasó a este"
        default: "Productos fusionados · \(units) uds pasaron a este"
        }
    }

    /// What a lost answer left behind.
    public enum LostAnswerOutcome: Equatable, Sendable {
        /// The preview answers again: the merge didn't happen and trying again is safe.
        case notMerged
        /// The merged product now refuses (404 gone, 409 archived): the merge went through.
        case merged
        case unknown
    }

    /// The POST timed out or lost its connection: it may have committed. Ask the preview again: a product that
    /// was previewable before and now answers 404 or 409 is the merge having happened (a second POST would only
    /// say "archivado").
    public static func isLostAnswer(_ error: Error) -> Bool {
        switch error as? NetworkError {
        case .timeout?, .networkUnavailable?: true
        default: false
        }
    }

    /// Shown when the answer was lost and the preview can't tell either.
    public static let unknownOutcome = Failure(
        message: "No sabemos si se fusionó. Revisa el producto antes de intentar de nuevo.", canRetry: false)

    public static func afterLostAnswer(preview error: Error?) -> LostAnswerOutcome {
        guard let error else { return .notMerged }
        if case .httpError(let status, _)? = error as? NetworkError, status == 404 || status == 409 { return .merged }
        return .unknown
    }

    /// By status, never by the text: the API's Spanish is shown as sent, and our own line stands in when it sent none.
    public static func failure(for error: Error) -> Failure {
        func text(_ message: String?, _ fallback: String) -> String {
            message.flatMap { $0.isEmpty ? nil : $0 } ?? fallback
        }
        switch error as? NetworkError {
        case .httpError(_, let message)?:
            return Failure(message: text(message, "No se pueden fusionar estos productos"), canRetry: false)
        case .unauthorized(let message)?:
            return Failure(message: text(message, "Solo el dueño puede fusionar productos"), canRetry: false)
        case .serverError(let message)?:
            return Failure(message: text(message, "No se pudo guardar en Square; no se cambió nada"), canRetry: true)
        case .networkUnavailable?, .timeout?:
            return Failure(message: (error as? NetworkError)?.errorDescription ?? "Sin conexión", canRetry: true)
        default:
            return Failure(message: (error as? NetworkError)?.errorDescription ?? "No se pudo fusionar", canRetry: false)
        }
    }
}
