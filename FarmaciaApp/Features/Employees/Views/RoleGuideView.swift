import SwiftUI
import FarmaciaKit

/// What each role opens in the app.
struct RoleGuideView: View {
    @Environment(\.dismiss) private var dismiss
    private let roles: [StaffRole] = [.owner, .manager, .accountant, .cashier]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    VStack(spacing: 0) {
                        ForEach(roles, id: \.self) { role in
                            if role != roles.first { CardRule() }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(role.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                                Text(EmployeeRoster.access(role)).font(.caption).foregroundStyle(Color.ds.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(DS.Space.s5)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .dsCardBackground()
                    Text("El rol es por sucursal: alguien puede ser encargado en una y cajero en otra.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .padding(DS.Space.s6)
            }
            .background(Color.ds.paper)
            .navigationTitle("Roles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(DS.Radius.sheet)
    }
}
