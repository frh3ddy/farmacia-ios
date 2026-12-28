import SwiftUI
import FarmaciaKit

// MARK: - Store Switcher (S0 step 8)
//
// The store name at the top of a tab root. Tapping it opens a sheet with one
// radio row per store (name, role there) and picking one switches the whole
// app (`authManager.switchLocation(to:)`); MainTabView then rebuilds every tab.
// Ajustes opens the same sheet. Rows and copy come from `StoreSwitcher` in FarmaciaKit.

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

extension AuthManager {
    /// The store a screen shows: the app's, or another one this person may read, looked at without switching.
    func storePeek(_ selection: String?, allowed: Set<StaffRole>) -> StorePeek {
        func store(_ location: SessionLocation) -> StorePeek.Store {
            .init(id: location.id, name: location.name, role: isOwner ? .owner : location.role)
        }
        return StorePeek(current: currentLocation.map(store), available: availableLocations.map(store),
                         selection: selection, allowed: allowed)
    }
}

/// Picks the store to look at; under it, that another store is read only.
struct StorePeekPicker: View {
    let peek: StorePeek
    @Binding var selection: String?
    /// What can't be done while looking: "registrar o pagar".
    let action: String

    var body: some View {
        if peek.showsPicker {
            let picker = Picker("Ver sucursal", selection: Binding(get: { peek.shown?.id ?? "" }, set: { selection = $0 })) {
                ForEach(peek.stores) { Text(PayrollEntry.shortStore($0.name)).tag($0.id) }
            }
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                if peek.stores.count > 3 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
                if peek.isReadOnly, let name = peek.shown?.name {
                    Text("Solo estás viendo \(name). Para \(action), cambia de sucursal.")
                        .font(.footnote)
                        .foregroundStyle(Color.ds.muted)
                }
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
        do {
            try await authManager.switchLocation(to: row.id)
            dismiss()
        } catch {
            errorMessage = (error as? NetworkError)?.errorDescription ?? "No se pudo cambiar de sucursal"
        }
    }
}
