import CheckCore
import Foundation

// 맥 셋째 판 §4-3-3 2 · 6 — 가입 요청의 결과를 한 번 말한다('들어왔어요' · '들어가지 못했어요').
// 지금은 승인돼도 거절 · 끝나도 아무 말이 없다. 판정은 내 그룹 목록(`team_mine`) 하나로 한다:
//  · 실시간 'team' 신호(approved · rejected · 요청 끝남)는 이미 `refreshTeamMeta` → 목록 다시 읽기로 이어진다.
//  · 앱이 꺼져 있던 동안은 이 맥에 적어 둔 기다림(그룹 id → 이름)을 다음 목록과 견준다(syn p3 'group.outgoing.lastSeen').
// 그래서 신호가 오든 다음에 켜든 같은 한 곳(`applyGroupList`)에서 갈린다:
//  · 지난번 기다리던 그룹이 이제 내 그룹 → '들어왔어요'(▾ 목록 그 그룹 줄 끝)
//  · 기다림에도 내 그룹에도 없다 → '들어가지 못했어요'(그 줄이 있던 자리 — 그룹 없는 홈 카드 · ▾ 목록 기다림 칸)
//  · 내가 거둔 요청은 적어 둔 것에서 먼저 지운다(거둔 것을 '못 들어갔다'고 말하지 않는다).
// 한 번 보이고 그 줄이 사라지면(목록을 접거나 팝오버를 닫음) 지운다. 맨 위 띠 갈래는 늘리지 않는다. 서버는 그대로.

/// 가입 요청 결과 한 줄(순수 값 — 시험이 값으로 묻는다).
struct GroupJoinOutcome: Codable, Equatable, Sendable, Identifiable {
    let teamID: String
    var name: String
    var photoPath: String?
    /// 참 = 들어왔어요 · 거짓 = 들어가지 못했어요.
    var joined: Bool

    var id: String { teamID }
}

enum GroupJoinOutcomeText {
    static let joined = "들어왔어요"
    static let notJoined = "들어가지 못했어요"
    /// ▾ 목록의 기다리는 요청 줄(둘째 판의 '2일' · 두 줄은 뺐다).
    static let waiting = "기다리는 중"
    static let cancel = "거두기"
}

enum GroupJoinOutcomeRules {
    /// 지난번 적어 둔 기다림(그룹 id → 이름 · 사진) · 지금 기다림 · 지금 내 그룹 → 새로 생긴 결과(지난번 순서 · 이름 순).
    static func outcomes(previous: [String: GroupJoinPending], outgoing: Set<String>, groups: Set<String>) -> [GroupJoinOutcome] {
        previous
            .filter { !outgoing.contains($0.key) }
            .map { teamID, pending in
                GroupJoinOutcome(teamID: teamID, name: pending.name, photoPath: pending.photoPath, joined: groups.contains(teamID))
            }
            .sorted { $0.name == $1.name ? $0.teamID < $1.teamID : $0.name < $1.name }
    }
}

/// 이 맥에 적어 두는 기다림 한 줄(이름 · 사진은 결과 줄을 그리려고 — 끝난 요청은 목록에서 사라져 다시 읽을 수 없다).
struct GroupJoinPending: Codable, Equatable, Sendable {
    var name: String
    var photoPath: String?
}

extension WorkTimerStore {
    static let groupOutgoingLastSeenKeyPrefix = "group.outgoing.lastSeen."
    static let groupJoinOutcomesKeyPrefix = "group.joinOutcomes."

    /// 아직 안 보인(또는 보이는 중인) 가입 결과.
    var groupJoinOutcomes: [GroupJoinOutcome] { groupState.joinOutcomes }

    /// 목록이 올 때마다(`applyGroupList`) — 지난 기다림과 견주어 결과를 더하고, 지금 기다림을 다시 적는다.
    func noteGroupJoinOutcomes(_ list: GroupList) {
        // 목록에 기다림 칸 자체가 없으면(옛 서버 · 접은 응답) 판정하지 않는다 — 빈 칸을 '다 끝났다'로 읽으면 거짓 결과가 선다.
        guard let userID = session?.userID, let outgoing = list.requestsOut else { return }
        let lastSeenKey = Self.groupOutgoingLastSeenKeyPrefix + userID
        var current: [String: GroupJoinPending] = [:]
        for request in outgoing {
            guard let teamID = request.teamId else { continue }
            current[teamID] = GroupJoinPending(name: request.name ?? "그룹", photoPath: request.photoPath)
        }
        let previous: [String: GroupJoinPending]? = defaults.data(forKey: lastSeenKey)
            .flatMap { try? JSONDecoder().decode([String: GroupJoinPending].self, from: $0) }
        loadGroupJoinOutcomesIfNeeded(userID: userID)
        if let previous {
            let found = GroupJoinOutcomeRules.outcomes(
                previous: previous, outgoing: Set(current.keys), groups: Set(list.groups.map(\.teamId))
            )
            if !found.isEmpty {
                var outcomes = groupState.joinOutcomes.filter { old in !found.contains { $0.teamID == old.teamID } }
                outcomes.append(contentsOf: found)
                storeGroupJoinOutcomes(outcomes, userID: userID)
            }
        }
        if previous != current, let data = try? JSONEncoder().encode(current) {
            defaults.set(data, forKey: lastSeenKey)
        }
    }

    /// 내가 요청을 거둔다 — 거둔 것을 '들어가지 못했어요'로 말하지 않게 적어 둔 기다림에서 먼저 지운다(실패하면 다음 목록이 다시 적는다).
    func forgetOutgoingJoinRequest(teamID: String) {
        guard let userID = session?.userID else { return }
        let key = Self.groupOutgoingLastSeenKeyPrefix + userID
        guard var pending = defaults.data(forKey: key)
            .flatMap({ try? JSONDecoder().decode([String: GroupJoinPending].self, from: $0) }),
            pending.removeValue(forKey: teamID) != nil,
            let data = try? JSONEncoder().encode(pending)
        else { return }
        defaults.set(data, forKey: key)
    }

    /// 결과 줄이 보였다가 사라졌다(▾ 목록을 접음 · 팝오버를 닫음) — 한 번 말했으니 지운다.
    func acknowledgeGroupJoinOutcomes(_ teamIDs: [String]) {
        guard !teamIDs.isEmpty, let userID = session?.userID else { return }
        let ids = Set(teamIDs)
        let remaining = groupState.joinOutcomes.filter { !ids.contains($0.teamID) }
        guard remaining != groupState.joinOutcomes else { return }
        storeGroupJoinOutcomes(remaining, userID: userID)
    }

    private func loadGroupJoinOutcomesIfNeeded(userID: String) {
        guard groupState.joinOutcomesUserID != userID else { return }
        groupState.joinOutcomesUserID = userID
        groupState.joinOutcomes = defaults.data(forKey: Self.groupJoinOutcomesKeyPrefix + userID)
            .flatMap { try? JSONDecoder().decode([GroupJoinOutcome].self, from: $0) } ?? []
    }

    private func storeGroupJoinOutcomes(_ outcomes: [GroupJoinOutcome], userID: String) {
        if groupState.joinOutcomes != outcomes { groupState.joinOutcomes = outcomes }
        let key = Self.groupJoinOutcomesKeyPrefix + userID
        if outcomes.isEmpty {
            defaults.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(outcomes) {
            defaults.set(data, forKey: key)
        }
    }
}
