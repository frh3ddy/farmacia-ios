import SwiftUI
import FarmaciaKit

/// Who can get in, with which role and where (owner only). Rows and words come from `EmployeeRoster`.
struct EmployeesView: View {
    @State private var viewModel = EmployeesViewModel()
    @EnvironmentObject private var authManager: AuthManager
    @State private var showsNew = false
    @State private var showsRoles = false
    @State private var pinFor: Employee?

    private var roster: EmployeeRoster { EmployeeRoster(viewModel.employees.map(\.rosterPerson), here: authManager.currentLocation?.name) }

    var body: some View {
        let roster = roster
        AlertListScreen(title: "Empleados", intro: viewModel.hasLoaded ? roster.intro : "Quién entra a la app y qué puede hacer", reload: viewModel.load) {
            if let failure = viewModel.failure {
                StatusLabel(failure, tone: .critical)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            if viewModel.hasLoaded {
                if !roster.needs.isEmpty {
                    SectionHeader("Necesitan algo")
                    needs(roster.needs)
                }
                SectionHeader("Activos")
                card(roster.active)
                if !roster.inactive.isEmpty {
                    SectionHeader("Desactivados")
                    card(roster.inactive)
                }
                Button { showsRoles = true } label: { LinkRow(title: "Qué puede hacer cada rol") }
                    .buttonStyle(.plain)
                    .dsCardBackground()
                    .padding(.top, DS.Space.s6)
            } else if viewModel.failure == nil {
                SkeletonCard(rows: 4).padding(.top, DS.Space.s4)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Agregar empleado", systemImage: "plus") { showsNew = true }
            }
        }
        .sheet(isPresented: $showsNew) { NewEmployeeView(viewModel: viewModel) }
        .sheet(isPresented: $showsRoles) { RoleGuideView() }
        .sheet(item: $pinFor) { EmployeePINSheet(employee: $0, viewModel: viewModel) }
        .task { await viewModel.load() }
    }

    private func needs(_ needs: [EmployeeRoster.Need]) -> some View {
        VStack(spacing: 0) {
            ForEach(needs) { need in
                if need.id != needs.first?.id { CardRule() }
                switch need.missing {
                case .pin:
                    Button { pinFor = viewModel.employees.first { $0.id == need.id } } label: {
                        needRow(need.row, "Sin PIN: no puede entrar", "key.slash", action: "Poner PIN")
                    }
                case .store:
                    NavigationLink { EmployeeDetailView(employeeId: need.id, viewModel: viewModel) } label: {
                        needRow(need.row, "Sin sucursal: no puede entrar", "building.2", action: "Dar acceso")
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .dsCardBackground()
    }

    private func needRow(_ row: EmployeeRoster.Row, _ issue: String, _ icon: String, action: String) -> some View {
        HStack(spacing: DS.Space.s4) {
            EmployeeInitials(text: row.initials)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                StatusLabel(issue, tone: .caution, systemImage: icon).font(.caption)
            }
            Spacer(minLength: DS.Space.s4)
            Text(action).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.sel)
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
    }

    private func card(_ rows: [EmployeeRoster.Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                if row.id != rows.first?.id { CardRule() }
                if let employee = viewModel.employees.first(where: { $0.id == row.id }) {
                    NavigationLink { EmployeeDetailView(employeeId: employee.id, viewModel: viewModel) } label: { EmployeeRow(row: row) }
                        .buttonStyle(.plain)
                }
            }
        }
        .dsCardBackground()
    }
}

private struct EmployeeRow: View {
    let row: EmployeeRoster.Row

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            EmployeeInitials(text: row.initials)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s2) { tags }
                    VStack(alignment: .leading, spacing: DS.Space.s1) { tags }
                }
                .padding(.vertical, 2)
                Text(row.lastLogin)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: DS.Space.s4)
            AlertChevron()
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var tags: some View {
        ForEach(row.tags, id: \.self) { tag in
            Text(tag.label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tag.isHere ? Color.ds.ink : Color.ds.muted)
                .padding(.horizontal, DS.Space.s3)
                .padding(.vertical, 2)
                .background(tag.isHere ? Color.ds.line2 : .clear, in: .rect(cornerRadius: DS.Radius.s))
                .overlay { RoundedRectangle(cornerRadius: DS.Radius.s).strokeBorder(tag.isHere ? .clear : Color.ds.line, lineWidth: 0.5) }
        }
    }
}

struct EmployeeInitials: View {
    let text: String
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 36

    var body: some View {
        Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color.ds.ink2)
            .frame(width: size, height: size)
            .background(Color.ds.line2, in: .circle)
            .accessibilityHidden(true)
    }
}

extension Employee {
    var rosterPerson: EmployeeRoster.Person {
        .init(id: id, name: name, stores: (assignments ?? []).map { .init(name: $0.locationName, role: $0.role) },
              hasPIN: hasPIN, isActive: isActive, lastLogin: lastLoginAt)
    }
}

#Preview {
    NavigationStack { EmployeesView() }
        .environmentObject(AuthManager.shared)
}
