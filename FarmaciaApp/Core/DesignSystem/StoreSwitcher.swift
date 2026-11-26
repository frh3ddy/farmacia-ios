import SwiftUI
import FarmaciaKit

// MARK: - Store Switcher (S0 step 8)
//
// The store name at the top of a tab root. Tapping it opens a sheet with one
// radio row per store (name, role there) and picking one switches the whole
// app (`authManager.switchLocation(to:)`); MainTabView then rebuilds every tab
// (`TabReset.Source.sheet`). Rows and copy come from `StoreSwitcher` in
// FarmaciaKit. `LocationSwitchView` stays in Inicio and Ajustes until S32/S33.

extension EnvironmentValues {
    /// Set by MainTabView: tells it where the next store switch comes from, so
    /// it knows which tabs to rebuild.
    @Entry var markStoreSwitchSource: @MainActor (TabReset.Source) -> Void = { _ in }
}

extension View {
    /// Adds the store switcher button to this tab root's navigation bar.
    func storeSwitcherToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                StoreSwitcherButton()
            }
        }
    }
}

struct StoreSwitcherButton: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var isPresented = false

    private var storeName: String { authManager.currentLocation?.name ?? "Sucursal" }

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: DS.Space.s2) {
                Image(systemName: "mappin")
                    .foregroundStyle(Color.ds.muted)
                    .imageScale(.small)
                Text(storeName)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(Color.ds.muted)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ds.ink2)
            .frame(minHeight: DS.minTapSize)
        }
        .accessibilityLabel(StoreSwitcher.accessibilityLabel(currentName: storeName))
        .sheet(isPresented: $isPresented) {
            StoreSwitcherSheet()
        }
    }
}

struct StoreSwitcherSheet: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.markStoreSwitchSource) private var markStoreSwitchSource
    @State private var switchingId: String?
    @State private var errorMessage: String?
    /// Store icon and radio grow with Dynamic Type (D6).
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 38
    @ScaledMetric(relativeTo: .body) private var radioSize: CGFloat = 22

    private var locations: [StoreSwitcher.Location] {
        authManager.availableLocations.map { StoreSwitcher.Location(id: $0.id, name: $0.name, role: $0.role) }
    }

    private var rows: [StoreSwitcher.Row] {
        StoreSwitcher.rows(locations: locations, currentId: authManager.currentLocation?.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle().fill(Color.ds.line2).frame(height: DS.hairline)
                        }
                        rowButton(row)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(Tone.critical.color)
                            .padding(.top, DS.Space.s4)
                    }

                    Text(StoreSwitcher.footer(locations: locations, currentName: authManager.currentLocation?.name ?? ""))
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .padding(.top, DS.Space.s4)
                }
                .padding(.horizontal, DS.Space.gutterList)
            }
            .background(Color.ds.card)
            .navigationTitle("Cambiar de sucursal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .foregroundStyle(Color.ds.ink)
                        // Closing mid-switch would hide a failure
                        .disabled(switchingId != nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(DS.Radius.sheet)
        .presentationBackground(Color.ds.card)
        .interactiveDismissDisabled(switchingId != nil)
    }

    private func rowButton(_ row: StoreSwitcher.Row) -> some View {
        Button {
            Task { await pick(row) }
        } label: {
            HStack(spacing: DS.Space.s5) {
                Image(systemName: "building.2")
                    .font(.body)
                    .foregroundStyle(Color.ds.ink2)
                    .frame(width: iconSize, height: iconSize)
                    .background(Color.ds.line2, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(row.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                    Text(row.roleLabel)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                Spacer(minLength: 0)
                if switchingId == row.id {
                    ProgressView()
                        .accessibilityLabel("Cambiando de sucursal")
                } else {
                    radio(isOn: row.isSelected)
                }
            }
            .padding(.vertical, DS.Space.s4)
            .frame(minHeight: 60)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(switchingId != nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(row.isSelected ? .isSelected : [])
    }

    private func radio(isOn: Bool) -> some View {
        ZStack {
            if isOn {
                Circle().fill(Color.ds.sel)
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(Color.ds.selInk)
            } else {
                Circle().strokeBorder(Color.ds.line, lineWidth: 1.5)
            }
        }
        .frame(width: radioSize, height: radioSize)
        .accessibilityHidden(true)
    }

    private func pick(_ row: StoreSwitcher.Row) async {
        // A second tap can queue its Task before the first one disables the rows
        guard switchingId == nil else { return }
        guard !row.isSelected else {
            dismiss()
            return
        }
        errorMessage = nil
        switchingId = row.id
        defer { switchingId = nil }
        markStoreSwitchSource(.sheet)
        do {
            try await authManager.switchLocation(to: row.id)
            dismiss()
        } catch {
            // No location change, so MainTabView won't clear it: put the default back
            markStoreSwitchSource(.switchScreen)
            errorMessage = (error as? NetworkError)?.errorDescription ?? "No se pudo cambiar de sucursal"
        }
    }
}
