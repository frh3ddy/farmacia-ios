import SwiftUI
import FarmaciaKit

/// One person: their PIN, the stores they open and their role in each. Everything here is the owner's.
struct EmployeeDetailView: View {
    let employeeId: String
    let viewModel: EmployeesViewModel

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var detail: EmployeeDetail?
    @State private var showsPIN = false
    @State private var asksDeactivate = false
    @State private var isWorking = false
    @State private var error: String?

    private var employee: Employee? { viewModel.employees.first { $0.id == employeeId } }

    var body: some View {
        AlertListScreen(title: employee?.name ?? "", intro: employee?.email ?? "Sin correo", reload: reload) {
            if let error {
                StatusLabel(error, tone: .critical).font(.caption).padding(.top, DS.Space.s4)
            }
            if let employee {
                if let until = lockedUntil { locked(until) }
                SectionHeader("Acceso")
                access(employee)
                SectionHeader("Sucursales")
                stores(employee.assignments ?? [])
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
        .task { detail = await viewModel.detail(id: employeeId) }
        .sheet(isPresented: $showsPIN) {
            if let employee { EmployeePINSheet(employee: employee, viewModel: viewModel) }
        }
        .alert("Desactivar a \(employee?.name ?? "")", isPresented: $asksDeactivate) {
            Button("Cancelar", role: .cancel) {}
            Button("Desactivar", role: .destructive) { Task { await deactivate() } }
        } message: {
            Text("Ya no podrá entrar con su PIN en ninguna sucursal. Lo que registró se conserva.")
        }
    }

    private var lockedUntil: Date? { detail.flatMap { $0.isLocked ? $0.lockedUntil : nil } }

    private func locked(_ until: Date) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            StatusLabel("Bloqueado hasta las \(DisplayDate.time(until))", tone: .critical, systemImage: "lock.fill")
                .font(.subheadline.weight(.semibold))
            Text("Falló el PIN \(detail?.failedPinAttempts ?? 0) veces. Al desbloquear puede volver a intentar con el mismo PIN.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
            Button("Desbloquear") { Task { await unlock() } }
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.ink)
                .foregroundStyle(Color.ds.paper)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(.top, DS.Space.s4)
    }

    private func access(_ employee: Employee) -> some View {
        VStack(spacing: 0) {
            if employee.isActive {
                Button { showsPIN = true } label: {
                    LinkRow(title: employee.hasPIN ? "Cambiar el PIN" : "Poner un PIN",
                            detail: employee.hasPIN ? "El anterior deja de servir al guardar" : "Sin PIN no puede entrar")
                }
                .buttonStyle(.plain)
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

    private func stores(_ assignments: [EmployeeAssignment]) -> some View {
        VStack(spacing: 0) {
            if assignments.isEmpty { line("Sin sucursal", "") }
            ForEach(assignments) { assignment in
                if assignment.id != assignments.first?.id { CardRule() }
                line(assignment.locationName, assignment.role.displayName)
            }
        }
        .dsCardBackground()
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
        detail = await viewModel.detail(id: employeeId) ?? detail
    }

    private func unlock() async {
        isWorking = true
        defer { isWorking = false }
        error = await viewModel.unlock(id: employeeId)
        if error == nil { detail = await viewModel.detail(id: employeeId) }
    }

    private func deactivate() async {
        isWorking = true
        defer { isWorking = false }
        error = await viewModel.deactivate(id: employeeId)
        if error == nil { dismiss() }
    }
}
