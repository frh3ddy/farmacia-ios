import SwiftUI
import FarmaciaKit

/// One person: their PIN, the stores they open and their role in each. Everything here is the owner's.
struct EmployeeDetailView: View {
    let employeeId: String
    let viewModel: EmployeesViewModel

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var hasPassword: Bool?
    @State private var asksReactivate = false
    @State private var showsPIN = false
    @State private var showsPassword = false
    @State private var asksDeactivate = false
    @State private var change: AccessChange?
    @State private var isWorking = false
    @State private var error: String?

    private var employee: Employee? { viewModel.employees.first { $0.id == employeeId } }

    var body: some View {
        AlertListScreen(title: employee?.name ?? "", intro: employee?.email ?? "Sin correo", reload: reload) {
            // The list's own failure too: a change may be saved while what's below is still the old one.
            if let error = error ?? viewModel.failure {
                StatusLabel(error, tone: .critical).font(.caption).padding(.top, DS.Space.s4)
            }
            if let employee {
                SectionHeader("Acceso")
                access(employee)
                SectionHeader("Sucursales")
                stores(employee)
                if !employee.isActive {
                    Button("Reactivar a \(employee.name)") { asksReactivate = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.sel)
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                        .padding(.top, DS.Space.s6)
                }
                if employee.isActive, employee.id != authManager.currentEmployee?.id {
                    Button("Desactivar a \(employee.name)", role: .destructive) { asksDeactivate = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Tone.critical.color)
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                        .padding(.top, DS.Space.s6)
                }
            }
        }
        .disabled(isWorking)
        .task { hasPassword = await viewModel.hasPassword(id: employeeId) }
        .sheet(isPresented: $showsPIN) {
            if let employee { EmployeePINSheet(employee: employee, viewModel: viewModel) }
        }
        .sheet(isPresented: $showsPassword) {
            if let employee {
                PasswordSheet(title: "Contraseña", asksEmail: (employee.email ?? "").isEmpty, asksCurrent: false,
                              note: "Dásela en persona a \(employee.name). Con su correo y esta contraseña puede activar un teléfono; para entrar sigue usando su PIN.") { form in
                    let error = await viewModel.setPassword(id: employeeId, form: form)
                    hasPassword = await viewModel.hasPassword(id: employeeId) ?? hasPassword
                    return error
                }
            }
        }
        .alert(change?.title ?? "", isPresented: Binding(get: { change != nil }, set: { if !$0 { change = nil } }), presenting: change) { change in
            Button("Cancelar", role: .cancel) {}
            Button(change.action, role: change.isRemoval ? .destructive : nil) { Task { await apply(change) } }
        } message: { Text($0.message) }
        .confirmationDialog("¿En qué sucursal vuelve?", isPresented: $asksReactivate, titleVisibility: .visible) {
            ForEach(authManager.availableLocations) { store in
                Button(store.name) { Task { await send { await viewModel.reactivate(id: employeeId, storeId: store.id) } } }
            }
        } message: {
            Text("Vuelve como cajero, con el PIN que tenía; si alguien ahí ya usa ese PIN, hay que ponerle uno nuevo. Después puedes cambiarle el rol o darle otra sucursal.")
        }
        .alert("Desactivar a \(employee?.name ?? "")", isPresented: $asksDeactivate) {
            Button("Cancelar", role: .cancel) {}
            Button("Desactivar", role: .destructive) { Task { await deactivate() } }
        } message: {
            Text("Ya no podrá entrar con su PIN en ninguna sucursal. Lo que registró se conserva.")
        }
    }

    /// Unknown until it loads, and it may not: don't say there is none.
    private var passwordTitle: String {
        switch hasPassword {
        case true?: "Cambiar la contraseña"
        case false?: "Poner una contraseña"
        case nil: "Contraseña"
        }
    }

    private func access(_ employee: Employee) -> some View {
        VStack(spacing: 0) {
            if employee.isActive {
                Button { showsPIN = true } label: {
                    LinkRow(title: employee.hasPIN ? "Cambiar el PIN" : "Poner un PIN",
                            detail: employee.hasPIN ? "El anterior deja de servir al guardar" : "Sin PIN no puede entrar")
                }
                .buttonStyle(.plain)
                // My own is changed in Ajustes, with the current one.
                if employee.id != authManager.currentEmployee?.id, PasswordForm.isUseful(roles: (employee.assignments ?? []).map(\.role)) {
                    CardRule()
                    Button { showsPassword = true } label: {
                        LinkRow(title: passwordTitle,
                                detail: "Para activar teléfonos, junto con su correo")
                    }
                    .buttonStyle(.plain)
                }
            } else {
                StatusLabel("Desactivado: no puede entrar", tone: .neutral)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DS.Space.s5)
            }
            CardRule()
            line("Último acceso", employee.lastLoginAt.map { DisplayDate.relative($0) } ?? "Todavía no entra")
        }
        .dsCardBackground()
    }

    private func stores(_ employee: Employee) -> some View {
        let assignments = employee.assignments ?? []
        let missing = authManager.availableLocations.filter { store in !assignments.contains { $0.locationId == store.id } }
        return VStack(spacing: 0) {
            if assignments.isEmpty { line("Sin sucursal", "") }
            ForEach(assignments) { assignment in
                if assignment.id != assignments.first?.id { CardRule() }
                store(assignment, of: employee, others: assignments.filter { $0.id != assignment.id }.map(\.locationName))
            }
            if employee.isActive {
                ForEach(missing) { store in
                    CardRule()
                    Button { change = .add(storeId: store.id, storeName: store.name) } label: {
                        Label("Darle acceso a \(PayrollEntry.shortStore(store.name))", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.ds.sel)
                            .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
                            .padding(.horizontal, DS.Space.s5)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .dsCardBackground()
    }

    /// An owner's role isn't changed from here, so nobody can leave a store without its owner.
    @ViewBuilder
    private func store(_ assignment: EmployeeAssignment, of employee: Employee, others: [String]) -> some View {
        if employee.isActive, assignment.role != .owner {
            Menu {
                Section("Rol en \(assignment.locationName)") {
                    ForEach([StaffRole.manager, .cashier, .accountant], id: \.self) { role in
                        if role == assignment.role {
                            Button(role.displayName, systemImage: "checkmark") {}
                        } else {
                            Button(role.displayName) {
                                change = .role(storeId: assignment.locationId, new: role,
                                               text: EmployeeRoster.roleChange(store: assignment.locationName, from: assignment.role, to: role, otherStores: others))
                            }
                        }
                    }
                }
                if !others.isEmpty {
                    Button("Quitar acceso", systemImage: "minus.circle", role: .destructive) {
                        change = .remove(storeId: assignment.locationId, storeName: assignment.locationName)
                    }
                }
            } label: {
                HStack(spacing: DS.Space.s4) {
                    storeText(assignment)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Color.ds.muted).accessibilityHidden(true)
                }
                .padding(DS.Space.s5)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Cambia el rol o quita el acceso")
        } else {
            storeText(assignment).padding(DS.Space.s5)
        }
    }

    private func storeText(_ assignment: EmployeeAssignment) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent {
                Text(assignment.role.displayName).foregroundStyle(Color.ds.ink)
            } label: {
                Text(assignment.locationName).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
            }
            .font(.subheadline)
            Text(EmployeeRoster.access(assignment.role))
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).foregroundStyle(Color.ds.muted)
        } label: {
            Text(title).foregroundStyle(Color.ds.ink)
        }
        .font(.subheadline)
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
    }

    private func reload() async {
        await viewModel.load()
        hasPassword = await viewModel.hasPassword(id: employeeId) ?? hasPassword
    }

    private func apply(_ change: AccessChange) async {
        await send {
            switch change {
            case .role(let storeId, let new, _): await viewModel.changeRole(id: employeeId, storeId: storeId, to: new)
            // The role with the least access: the owner raises it after.
            case .add(let storeId, _): await viewModel.addStore(id: employeeId, storeId: storeId, role: .cashier)
            case .remove(let storeId, _): await viewModel.removeStore(id: employeeId, storeId: storeId)
            }
        }
    }

    private func send(_ action: () async -> String?) async {
        isWorking = true
        defer { isWorking = false }
        error = await action()
    }

    private func deactivate() async {
        isWorking = true
        defer { isWorking = false }
        error = await viewModel.deactivate(id: employeeId)
        if error == nil { dismiss() }
    }
}

/// A change to someone's access, asked before it's sent.
private enum AccessChange {
    case role(storeId: String, new: StaffRole, text: String)
    case add(storeId: String, storeName: String)
    case remove(storeId: String, storeName: String)

    var title: String {
        switch self {
        case .role: "Cambiar el rol"
        case .add(_, let store): "Darle acceso a \(store)"
        case .remove(_, let store): "Quitar el acceso a \(store)"
        }
    }

    var message: String {
        switch self {
        case .role(_, _, let text): text
        case .add: "Entra como cajero, con el mismo PIN; si alguien ahí ya usa ese PIN, hay que ponerle uno nuevo. Después puedes cambiarle el rol."
        case .remove: "Ya no podrá entrar en esa sucursal. En las demás no cambia, y lo que registró se conserva."
        }
    }

    var action: String {
        switch self {
        case .role: "Cambiar"
        case .add: "Dar acceso"
        case .remove: "Quitar"
        }
    }

    var isRemoval: Bool { if case .remove = self { true } else { false } }
}
