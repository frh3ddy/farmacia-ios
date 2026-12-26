import SwiftUI
import FarmaciaKit

/// Who can get in, with which role and where (owner only). Rows and words come from `EmployeeRoster`.
struct EmployeesView: View {
    @State private var viewModel = EmployeesViewModel()
    @State private var showsNew = false

    private var roster: EmployeeRoster { EmployeeRoster(viewModel.employees.map(\.rosterPerson)) }

    var body: some View {
        let roster = roster
        AlertListScreen(title: "Empleados", intro: viewModel.hasLoaded ? roster.intro : "Quién entra a la app y qué puede hacer", reload: viewModel.load) {
            if let failure = viewModel.failure {
                StatusLabel(failure, tone: .critical)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            if viewModel.hasLoaded {
                card(roster.active).padding(.top, DS.Space.s4)
                if !roster.inactive.isEmpty {
                    SectionHeader("Desactivados")
                    card(roster.inactive)
                }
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
        .task { await viewModel.load() }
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
                Text(row.detail)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                if let warning = row.warning {
                    StatusLabel(warning, tone: .caution, systemImage: "key.slash").font(.caption)
                }
            }
            Spacer(minLength: DS.Space.s4)
            AlertChevron()
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
              hasPIN: hasPIN, isActive: isActive)
    }
}

#Preview {
    NavigationStack { EmployeesView() }
        .environmentObject(AuthManager.shared)
}
