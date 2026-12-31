import Foundation
import NailCore

/// Tindakan pemilik pada tim. Isinya langsung berlaku di memori dan untuk pekerjaan baru.
extension AppModel {
    /// Setiap ketikan lewat sini, jadi ditulis setelah pemilik berhenti sebentar. Nama yang belum sah diabaikan.
    func updateRole(_ role: Role) {
        guard let index = team.firstIndex(where: { $0.id == role.id }),
              Role.nameIssue(role.name, for: role.id, in: team) == nil else { return }
        var role = role
        role.name = role.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard team[index] != role else { return }
        team[index] = role
        teamPending = true
        teamWrite?.cancel()
        teamWrite = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            self?.keepTeam()
        }
    }

    @discardableResult
    func addRole() -> Role {
        let role = Role.new(in: team)
        team.append(role)
        keepTeam()
        return role
    }

    /// Alurnya tidak ditulis ulang: tahap yang perannya hilang berarti tanpa peran.
    func deleteRole(_ id: String) {
        guard let index = team.firstIndex(where: { $0.id == id }) else { return }
        let removed = team.remove(at: index)
        guard keepTeam() else { return }
        toast("Peran \(removed.name) dihapus", symbol: "trash", actionTitle: "Urungkan") {
            guard !self.team.contains(where: { $0.id == id }) else { return }
            self.team.insert(self.withFreeName(removed), at: min(index, self.team.count))
            self.keepTeam()
        }
    }

    func resetRole(_ id: String) {
        guard let original = Role.builtIns.first(where: { $0.id == id }),
              let index = team.firstIndex(where: { $0.id == id }) else { return }
        team[index] = withFreeName(original)
        keepTeam()
    }

    /// Nama lamanya bisa sudah dipakai peran lain.
    private func withFreeName(_ role: Role) -> Role {
        guard Role.nameIssue(role.name, for: role.id, in: team) != nil else { return role }
        var role = role
        role.name = Role.new(in: team).name
        return role
    }

    /// Menambah peran bawaan yang hilang; peran lain tidak disentuh.
    func restoreBuiltInRoles() {
        for role in missingRoles { team.append(withFreeName(role)) }
        keepTeam()
    }

    var missingRoles: [Role] { Role.builtIns.filter { role in !team.contains { $0.id == role.id } } }

    func heldStages(_ roleID: String) -> [(workflow: Workflow, stages: [Stage])] {
        workflows.compactMap { workflow in
            let stages = workflow.stages.filter { $0.roleID == roleID && $0.kind != .tryOut }
            return stages.isEmpty ? nil : (workflow, stages)
        }
    }

    func openStage(_ stageID: String, in workflowID: String) {
        requestedWorkflowID = workflowID
        requestedStageID = stageID
        select(.workflows)
    }

    /// Kegagalan dikabarkan sekali sampai berhasil, karena ketikan berikutnya mencoba lagi.
    @discardableResult
    func keepTeam() -> Bool {
        teamWrite?.cancel()
        teamPending = true
        let reason: String
        if let store {
            do {
                try store.save(TeamChanges(library: team, base: Role.builtIns))
                teamPending = false
                teamFailed = false
                return true
            } catch { reason = Self.reason(error) }
        } else {
            guard storeProblem != nil else { return true }
            reason = "Data Nail tidak bisa dibuka"
        }
        if !teamFailed { toast("Tim tidak disimpan. \(reason).", symbol: "exclamationmark.triangle") }
        teamFailed = true
        return false
    }
}
