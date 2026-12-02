import Foundation

extension AppModel {
    func skill(_ id: String) -> PendingSkill? {
        for case .skill(let k) in state?.pending ?? [] where k.id == id { return k }
        return nil
    }

    /// Approves or refuses a skill proposal. Voice and buttons both come here after the 3 s window.
    func decideSkill(_ skill: PendingSkill, approve: Bool) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let result = try await api.decideSkill(id: skill.id, approve: approve)
            Haptics.success()
            settle("s:" + skill.id)
            if approve {
                screen = .skillDone(SkillDonePayload(agentId: skill.agentId, title: skill.title, undo: result.undo))
            } else {
                screen = .success("Recusado")
            }
            Task { await refresh() }
        } catch {
            if isResolvedElsewhere(error) { settle("s:" + skill.id) }
            handle(error, fallback: .skill(skill.id))
        }
    }

    /// Takes an approval back. The server restores the old version, or archives a skill that was new.
    func undoSkill(_ payload: SkillDonePayload) async {
        guard let api, let undo = payload.undo, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.undoSkill(id: undo.skillId, versionId: undo.versionId)
            Haptics.success()
            showNotice("Desfeito")
            Task { await refresh() }
            advance()
        } catch APIError.gone {
            Haptics.failure()
            showNotice("Não deu para desfazer: a skill mudou de novo.")
            advance()
            Task { await refresh() }
        } catch {
            handle(error, fallback: .skillDone(payload))
        }
    }
}
