import SwiftUI
import FarmaciaKit

// MARK: - En camino (board `EnCamino`, owner and manager)

/// Counts what arrived: each quantity starts at what was sent. What's missing is recorded as the sending store's loss.
struct ShipmentReceiveView: View {
    @State var shipment: Shipment
    /// Received, or a Square retry went through: the lists behind it are old.
    let onChanged: () -> Void

    @EnvironmentObject private var authManager: AuthManager
    @State private var receipt: ShipmentReceipt
    @State private var isReceived = false
    @State private var isReceiving = false
    @State private var isConfirming = false
    @State private var errorMessage: String?
    /// The transfer being resent to Square, and those already resent.
    @State private var retrying: String?
    @State private var resent: Set<String> = []
    @State private var retryMessage: String?

    init(shipment: Shipment, onChanged: @escaping () -> Void) {
        _shipment = State(initialValue: shipment)
        self.onChanged = onChanged
        _receipt = State(initialValue: ShipmentReceipt(transfers: shipment.transfers
            .filter(\.isInTransit)
            .map { .init(id: $0.id, lines: $0.lines.map { .init(id: $0.id, quantity: $0.quantity) }) }))
    }

    private var store: String { shipment.toLocation.name }
    /// The ones being counted; they stay listed once received.
    private var transfers: [ShipmentTransfer] { shipment.transfers.filter { transfer in receipt.transfers.contains { $0.id == transfer.id } } }
    private var squareFailures: [ShipmentTransfer] { transfers.filter { $0.squareSyncError != nil && !resent.contains($0.id) } }

    var body: some View {
        AlertListScreen(title: isReceived ? "Traspaso recibido" : "Traspaso en camino", intro: intro, reload: {}) {
            if let errorMessage {
                StatusLabel(errorMessage, tone: .critical).padding(.top, DS.Space.s4)
            }
            if isReceived {
                card { StatusLabel(receipt.doneText(store: store), tone: .positive) }
                if !squareFailures.isEmpty { squareCard }
            } else {
                card {
                    Text("Cuenta lo que llegó. Cada cantidad ya trae lo que se envió: baja solo lo que falte.")
                        .font(.footnote)
                        .foregroundStyle(Color.ds.ink2)
                    if receipt.missing > 0 {
                        Button("Llegó todo", systemImage: "checkmark") { receipt.received = [:] }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: DS.minTapSize)
                    }
                }
                if let warning = expiryWarning { card { StatusLabel(warning, tone: .caution) } }
            }
            SectionHeader(isReceived ? "Lo que llegó" : "Cuenta lo que llegó")
            VStack(spacing: 0) {
                ForEach(transfers) { transfer in
                    if transfer.id != transfers.first?.id { CardRule() }
                    row(transfer)
                }
            }
            .disabled(isReceiving)
            .dsCardBackground()
        }
        .safeAreaInset(edge: .bottom) { if !isReceived { bar } }
        .alert("Square", isPresented: Binding(get: { retryMessage != nil }, set: { if !$0 { retryMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(retryMessage ?? "")
        }
    }

    private var intro: String {
        ["De \(shipment.fromLocation.name)",
         shipment.shippedAt.map { "salió \($0.formatted(.dateTime.day().month().hour().minute().locale(MonthYear.locale)))" },
         shipment.shippedByName.map { "lo envió \($0)" },
         TransferDraft.summary(products: transfers.count, pieces: transfers.reduce(0) { $0 + $1.quantity })]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var expiryWarning: String? {
        let soon = transfers.compactMap { transfer in ShippedLot.daysIfSoon(transfer.lots).map { "\(transfer.product.name) (\($0) d)" } }
        guard !soon.isEmpty else { return nil }
        return soon.count == 1
            ? "1 llega por vencer: \(soon[0]). Acomódalo al frente para que se venda primero."
            : "\(soon.count) llegan por vencer: \(soon.joined(separator: " · ")). Acomódalos al frente para que se vendan primero."
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.s5)
            .dsCardBackground()
            .padding(.top, DS.Space.s4)
    }

    private func row(_ transfer: ShipmentTransfer) -> some View {
        let sent = receipt.sent(for: transfer.id), got = receipt.received[transfer.id] ?? sent
        let color = got < sent ? Tone.critical.color : Color.ds.ink
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(alignment: .top, spacing: DS.Space.s4) {
                ProductThumbnail(url: transfer.product.squareImageUrl)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(transfer.product.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Text("Enviadas \(sent)").font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
                    if !transfer.lots.isEmpty {
                        Text(ShippedLot.text(transfer.lots))
                            .font(.caption)
                            .foregroundStyle(ShippedLot.daysIfSoon(transfer.lots) == nil ? Color.ds.muted : Tone.caution.color)
                    }
                }
                Spacer(minLength: 0)
                if isReceived {
                    Text(got < sent ? "\(got) de \(sent)" : "+\(got)")
                        .font(.body.weight(.medium).monospacedDigit())
                        .foregroundStyle(color)
                } else {
                    RowStepper(value: got, range: 0...sent, caption: "llegaron", name: transfer.product.name, color: color) {
                        receipt.received[transfer.id] = $0
                    }
                }
            }
            if let note = receipt.note(for: transfer.id) { RowNote(text: note, tone: .critical) }
        }
        .padding(.leading, DS.Space.s5)
        .padding(.trailing, DS.Space.s4)
        .padding(.vertical, DS.Space.s4)
    }

    /// The app's stock is right already; only Square is behind.
    private var squareCard: some View {
        card {
            StatusLabel(authManager.isOwner
                        ? "Square no se actualizó. El inventario de la app ya cambió: reintenta para que Square cuadre."
                        : "Square no se actualizó. El inventario de la app ya cambió: avisa al dueño para que lo reintente.", tone: .caution)
            ForEach(squareFailures) { transfer in
                HStack {
                    Text(transfer.product.name).font(.footnote).foregroundStyle(Color.ds.ink)
                    Spacer()
                    if authManager.isOwner {
                        if retrying == transfer.id {
                            ProgressView()
                        } else {
                            Button("Reintentar") { Task { await retry(transfer) } }
                                .font(.footnote.weight(.semibold))
                                .frame(minHeight: DS.minTapSize)
                                .disabled(retrying != nil)
                        }
                    }
                }
            }
        }
    }

    private var bar: some View {
        PrimaryActionBar(title: receipt.receiveTitle(store: store), doneTitle: "Recibido",
                         summary: "\(receipt.barText) · \(receipt.barFigure)", summaryTone: receipt.missing > 0 ? .critical : .neutral,
                         isSubmitting: isReceiving, isDone: false, ink: true) {
            if receipt.missing > 0 { isConfirming = true } else { Task { await receive() } }
        }
        .confirmationDialog(receipt.confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(receipt.receiveTitle(store: store), role: .destructive) { Task { await receive() } }
        } message: {
            Text("Se registran como perdidas en el camino: cuentan como merma de \(shipment.fromLocation.name), que ya las descontó al enviarlas. No se puede deshacer.")
        }
    }

    // MARK: - Actions

    private func receive() async {
        guard !isReceiving else { return }
        isReceiving = true
        defer { isReceiving = false }
        errorMessage = nil
        do {
            let response: ShipmentResponse = try await APIClient.shared.request(
                endpoint: .receiveShipment(id: shipment.id), body: receipt.request)
            shipment = response.data
            isReceived = true
            onChanged()
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            errorMessage = NetworkError.mayHaveCommitted(error)
                ? "No hubo respuesta: puede que ya se haya recibido. Revisa Movimientos antes de intentar de nuevo; no se recibe dos veces."
                : (error as? NetworkError)?.errorDescription ?? error.localizedDescription
            onChanged() // it may be received already, by this try or by someone else
        }
    }

    private func retry(_ transfer: ShipmentTransfer) async {
        retrying = transfer.id
        defer { retrying = nil }
        let result = await SquareSyncRetry.run(.retryTransferSquareSync(transferId: transfer.id))
        retryMessage = result.message
        if result.synced {
            resent.insert(transfer.id)
            onChanged()
        }
    }
}
