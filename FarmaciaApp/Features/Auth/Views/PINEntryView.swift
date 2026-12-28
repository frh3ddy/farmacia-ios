import SwiftUI
import FarmaciaKit

// MARK: - PIN Entry View

struct PINEntryView: View {
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pin = ""
    @State private var isLoading = false
    @State private var failure: SignInFailure?
    /// Goes up with each refusal: shakes the dots and vibrates.
    @State private var refusals = 0
    @State private var showDeactivateAlert = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer(minLength: DS.Space.s5)
                VStack(spacing: DS.Space.s6) {
                    Text("Escribe tu PIN")
                        .font(.title2.bold())
                        .foregroundStyle(Color.ds.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let store = authManager.phoneStoreName {
                        Text("Teléfono de \(store)")
                            .font(.subheadline)
                            .foregroundStyle(Color.ds.muted)
                            .padding(.top, -DS.Space.s5)
                    }
                    dots
                    // Always there, so the keypad doesn't move when a message comes or goes.
                    message.frame(minHeight: 44, alignment: .top)
                }
                keypad.padding(.top, DS.Space.s5)
                Spacer(minLength: 0)
            }
            .padding(DS.Space.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.ds.paper)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Más opciones", systemImage: "ellipsis.circle") {
                        Button("Desactivar este teléfono", systemImage: "xmark.shield", role: .destructive) { showDeactivateAlert = true }
                    }
                }
            }
            .alert("Desactivar este teléfono", isPresented: $showDeactivateAlert) {
                Button("Cancelar", role: .cancel) {}
                Button("Desactivar", role: .destructive) { authManager.deactivateDevice() }
            } message: {
                Text("Sale de Farmacia para todos los que lo usan. Para volver a usarlo se necesita la clave del dueño o del encargado.")
            }
            .sensoryFeedback(.error, trigger: refusals)
        }
    }

    private var dots: some View {
        HStack(spacing: DS.Space.s6) {
            ForEach(0..<PINRule.length, id: \.self) { index in
                Circle()
                    .fill(index < pin.count ? Color.ds.ink : Color.ds.line)
                    .frame(width: 16, height: 16)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: pin.count)
        .phaseAnimator([0, -8, 8, 0], trigger: refusals) { view, offset in
            view.offset(x: reduceMotion ? 0 : offset)
        } animation: { _ in .linear(duration: 0.08) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PIN")
        .accessibilityValue("\(pin.count) de \(PINRule.length) dígitos")
    }

    @ViewBuilder private var message: some View {
        if isLoading {
            ProgressView().accessibilityLabel("Entrando")
        } else if let failure {
            SignInFailureLabel(failure: failure).multilineTextAlignment(.center)
        } else if case .sessionExpired = authManager.error {
            // The server ended the session while the app was in use.
            StatusLabel(NetworkError.sessionExpired.errorDescription ?? "", tone: .caution, systemImage: "clock.badge.exclamationmark")
                .font(.footnote)
                .multilineTextAlignment(.center)
        } else {
            Text(" ").accessibilityHidden(true)
        }
    }

    private var keypad: some View {
        Grid(horizontalSpacing: DS.Space.s6, verticalSpacing: DS.Space.s5) {
            ForEach(0..<3) { row in
                GridRow {
                    ForEach(1...3, id: \.self) { digitKey(row * 3 + $0) }
                }
            }
            GridRow {
                Color.clear.frame(width: 76, height: 76).accessibilityHidden(true)
                digitKey(0)
                Button { _ = pin.popLast() } label: { key { Image(systemName: "delete.left").font(.title2) } }
                    .buttonStyle(.plain)
                    .disabled(pin.isEmpty || isLoading)
                    .accessibilityLabel("Borrar")
            }
        }
    }

    private func digitKey(_ digit: Int) -> some View {
        Button { add(digit) } label: { key { Text("\(digit)").font(.title.weight(.medium)) } }
            .buttonStyle(.plain)
            .disabled(isLoading)
    }

    private func key(@ViewBuilder _ label: () -> some View) -> some View {
        label()
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(Color.ds.ink)
            .frame(width: 76, height: 76)
            .background(Color.ds.card, in: .circle)
            .overlay { Circle().strokeBorder(Color.ds.line2) }
            .contentShape(.circle)
    }

    private func add(_ digit: Int) {
        guard pin.count < PINRule.length else { return }
        failure = nil
        pin += "\(digit)"
        if pin.count == PINRule.length { Task { await login() } }
    }

    private func login() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await authManager.loginWithPIN(pin: pin)
        } catch {
            // Device revoked or unknown: go back to activation
            if case .deviceNotActivated? = error as? NetworkError {
                authManager.deactivateDevice()
                return
            }
            failure = .pin(error as? NetworkError ?? .unknown(error))
            pin = ""
            refusals += 1
        }
    }
}

// MARK: - Preview

#Preview {
    PINEntryView()
        .environmentObject(AuthManager.shared)
}
