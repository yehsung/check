import CheckCore
import Foundation

// 순위 공개 스위치(명세 12-4 · RK-02 · 계약 §1-8 · §13-7 — `my_account.rank` 읽기 · `set_rank_visibility(p_board, p_scope, p_on)` 쓰기).
//
// 판마다 둘 + 대결 한 쌍(안드로이드 판 10 · 맥과 같은 판정):
//  · '내 그룹 순위에 보이기' — 토큰 · 미니게임은 **지금 PATCH 그대로**(`token_usage_public` · `minigame_public` — 지금 값 승계, 나 탭 스토어 몫).
//    대결은 `set_rank_visibility(duel, group)`.
//  · '전체 순위 공개'(처음 꺼짐) — 토큰 · 미니게임 · 대결 모두 `set_rank_visibility(판, global)`. 전체 순위 문(`global_rank`)이 열렸을 때만.
//  · 값을 모르면 끈 채 잠근다(지어내지 않는다). 함수가 없는 서버면 전체 · 대결 줄을 숨긴다.
// 순위 탭 [전체] 의 '켜면 보여요' 카드도 이 값으로 판단한다(서버는 내 스위치가 꺼져 있으면 빈 배열을 준다 — §13-6 H).

/// 스위치 한 칸 저장의 결과(`GroupsStore.rankCall`).
package enum GroupRankSaveResult: Equatable, Sendable {
    /// 저장했다 — 서버가 준 여섯 칸(없으면 nil, 누른 값 그대로 둔다).
    case saved(RankVisibility?)
    case failed
    /// 서버에 함수가 없다.
    case unavailable
}

extension GroupGlobalBoard {
    /// 순위 탭 판 → 서버 판 이름.
    package var rankBoard: RankBoardKind {
        switch self {
        case .tokens: return .token
        case .minigame: return .minigame
        }
    }
}

extension RankVisibility {
    /// 한 칸을 바꾼 값(모르는 판이면 그 판 한 쌍을 새로 둔다).
    package func setting(_ board: RankBoardKind, _ scope: RankScope, _ on: Bool) -> RankVisibility {
        var next = self
        var pair = pair(for: board) ?? RankSwitchPair()
        if scope == .global { pair.global = on } else { pair.group = on }
        switch board {
        case .token: next.token = pair
        case .minigame: next.minigame = pair
        case .duel: next.duel = pair
        default: break
        }
        return next
    }
}

extension GroupsStore {
    private static func rankKey(_ board: RankBoardKind, _ scope: RankScope) -> String { "\(board.rawValue).\(scope.rawValue)" }

    /// 서버(`my_account`)에서 받은 값을 놓는다. `unavailable` = 함수(또는 rank 칸)가 없는 서버, `failed` = 이번 읽기 실패(앞 값 유지).
    package func applyRankSwitches(_ rank: RankVisibility?, unavailable: Bool = false, failed: Bool = false) {
        if failed {
            rankSwitchesLoadFailed = true
            return
        }
        rankSwitchesLoadFailed = false
        rankSwitchesUnavailable = unavailable
        // 저장 중인 칸은 누른 값을 지킨다(늦게 온 읽기가 낙관 값을 되돌리지 않게).
        var next = rank
        if var merged = next {
            for key in savingRankSwitches {
                let parts = key.split(separator: ".").map(String.init)
                guard parts.count == 2, let mine = rankSwitchValue(RankBoardKind(rawValue: parts[0]), RankScope(rawValue: parts[1])) else { continue }
                merged = merged.setting(RankBoardKind(rawValue: parts[0]), RankScope(rawValue: parts[1]), mine)
            }
            next = merged
        }
        rankSwitches = next
    }

    /// 스위치 한 칸의 지금 값(모르면 nil — 화면은 끈 채 잠근다).
    package func rankSwitchValue(_ board: RankBoardKind, _ scope: RankScope) -> Bool? {
        guard let pair = rankSwitches?.pair(for: board) else { return nil }
        return scope == .global ? pair.global : pair.group
    }

    package func isSavingRankSwitch(_ board: RankBoardKind, _ scope: RankScope) -> Bool {
        savingRankSwitches.contains(Self.rankKey(board, scope))
    }

    /// '전체 순위 공개' · 대결 줄을 세우는가 — 함수가 있는 서버(`my_account.rank`)일 때.
    package var showsGlobalRankSwitches: Bool { isVisible && globalRankOpen && !rankSwitchesUnavailable }
    package var showsDuelGroupSwitch: Bool { isVisible && !rankSwitchesUnavailable }

    /// 한 칸 저장: 낙관 반영 → `set_rank_visibility` → 서버가 준 여섯 칸으로 맞춤, 실패면 그 칸만 되돌리고 한 줄. 값을 모르거나 같으면 보내지 않는다.
    @discardableResult
    package func setRankSwitch(_ board: RankBoardKind, _ scope: RankScope, _ on: Bool) async -> Bool {
        guard let current = rankSwitchValue(board, scope), current != on, !isSavingRankSwitch(board, scope) else { return false }
        let key = Self.rankKey(board, scope)
        rankSwitches = (rankSwitches ?? RankVisibility()).setting(board, scope, on)
        rankNotice = nil
        guard let rankCall else { return true }
        savingRankSwitches.insert(key)
        let result = await rankCall(board, scope, on)
        savingRankSwitches.remove(key)
        switch result {
        case .saved(let rank):
            if let rank { rankSwitches = rank }
            return true
        case .failed, .unavailable:
            rankSwitches = rankSwitches?.setting(board, scope, current)
            rankNotice = GroupsText.rankSaveFailed
            if result == .unavailable { rankSwitchesUnavailable = true }
            return false
        }
    }

    /// 순위 탭 [전체] × 토큰 · 미니게임: 내 '전체 순위 공개'가 **꺼져 있다고 알 때만** 카드(모름 nil 은 아님 — 공용 층 `ScopedBoard.resolved` 와 같은 규칙).
    package func needsGlobalOptIn(_ board: GroupGlobalBoard) -> Bool {
        globalRankOpen && rankSwitchValue(board.rankBoard, .global) == false
    }

    /// need_opt_in 카드의 [켜기] — 확인 없이 켠다(명세 12-2 ◇). 켰으면 true(부른 쪽이 순위를 다시 읽는다).
    @discardableResult
    package func optInGlobal(_ board: GroupGlobalBoard) async -> Bool {
        await setRankSwitch(board.rankBoard, .global, true)
    }
}
