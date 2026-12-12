import CheckCore
import Foundation
import Observation

// 그룹 개편 M4(맥 화면 2) — 순위 그룹/전체(결정 RK-01 · RK-02, 계약 판 1 §3-1 set_rank_visibility · §3-10 · §13-6 H · §13-7 rank).
// 대상은 **AI 토큰 순위 · 혼자 하는 미니게임 순위**다. 1:1 대결 순위 8종(`*_ranking`)과 그 스위치는 '게임 추가' 몫이라 여기서 다루지 않는다.
//
// 규칙:
//  · 순위마다 스위치가 둘 — 지금 '공개'(뜻만 '내 그룹 순위에 보임'으로 이어감 — 지금 PATCH 그대로)와 새 '전체 순위 공개'(모두 꺼진 채 시작).
//  · [그룹] 판 = 고른 그룹 사람만(`p_scope=group, p_team_id=고른 그룹`). 개인(그룹 없음)은 요청 없이 '그룹에 들면 보여요'.
//  · [전체] 판 = '전체 순위 공개'를 켠 사람끼리(`p_scope=global`). 내 전체 스위치가 꺼져 있으면 서버는 **빈 배열**을 준다(§13-6 H) —
//    '켜면 보여요'는 내 스위치(`my_account.rank`)로 세운다. 스위치를 모르면(옛 서버 · 아직 못 읽음) 띄우지 않는다.
//  · legacy(켜는 날 전): 범위 단추가 없고 인자도 싣지 않는다(nil = 지금 바이트 — 공용 층 `ScopedBoard` 시험이 잰다).
// 문: `showsRankScopePicker`(groups_ui ∧ group 모드). 화면의 범위 단추와 요청의 범위 인자가 이 술어 하나를 본다(짝).

@MainActor
@Observable
final class GroupRankState {
    /// 지금 보는 범위(토큰 · 미니게임 순위가 같이 쓴다 — 한 번 고르면 두 판이 같은 범위).
    var scope: RankScope = .group
    /// 내 순위 스위치 여섯의 지금 값(`my_account.rank`). nil = 모름(옛 서버 · 아직 못 읽음).
    var visibility: RankVisibility?
    /// 스위치를 바꾸는 중인 판(두 번 눌림 막기).
    var switchInFlight: Set<String> = []
    /// 스위치 쓰기의 결과 한 줄(실패만).
    var notice: String?
    @ObservationIgnored var visibilityFetchedAt: Date?
    @ObservationIgnored var visibilityFetching = false

    init() {}

    func reset() {
        scope = .group
        visibility = nil
        switchInFlight = []
        notice = nil
        visibilityFetchedAt = nil
        visibilityFetching = false
    }
}

enum GroupRankCopy {
    static let groupTab = "그룹"
    static let globalTab = "전체"
    static let needsGroup = "그룹에 들면 그룹 순위가 보여요"
    static func needsOptIn(_ board: RankBoardKind) -> String {
        board == .minigame
            ? "전체 순위는 '전체 순위 공개'를 켠 사람끼리 보여요"
            // 맥 셋째 판(decl-09): 토큰 순위판 꺼짐 본문은 한 줄 '켠 사람끼리 보여요 [켜기]'(머리와 본문이 같은 말을 두 번 하던 것).
            : "켠 사람끼리 보여요"
    }
    static let turnOn = "켜기"
    static func groupCaption(_ name: String?) -> String { "\(name ?? "그룹") 사람끼리" }
    static let globalCaption = "공개를 켠 사람끼리"
    /// 설정 — 그룹 모드의 스위치 글자(legacy 는 지금 글자 그대로).
    static let tokenGroupTitle = "내 그룹 토큰 순위에 보이기"
    static let tokenGroupDetail = "끄면 그룹 토큰 순위에서 내 사용량이 다른 사람에게 보이지 않아요."
    static let tokenGlobalTitle = "전체 토큰 순위에 보이기"
    static let tokenGlobalDetail = "켜면 그룹 밖 사람에게도 별명과 캐릭터, 사용량이 보여요. 켠 사람끼리만 전체 순위를 봐요."
    static let miniGroupTitle = "내 그룹 미니게임 순위에 보이기"
    static let miniGroupDetail = "끄면 그룹 순위에 내 최고기록이 안 보이고 올라가지도 않아요."
    static let miniGlobalTitle = "전체 미니게임 순위에 보이기"
    static let miniGlobalDetail = "켜면 그룹 밖 사람에게도 별명과 캐릭터, 기록이 보여요. 하루 상금은 켠 사람끼리 겨뤄요."
    static let switchFailed = "바꾸지 못했어요. 잠시 후 다시 해 주세요"
}

extension WorkTimerStore {
    // MARK: 판정

    /// 순위판에 [그룹 | 전체] 단추를 세우고 요청에 범위 인자를 싣는가(짝 — 화면 · 요청이 이 술어 하나).
    var showsRankScopePicker: Bool { showsGroupScreens && isGroupMode }

    /// 지금 범위(단추가 없으면 의미 없음 — `.group`).
    var rankScope: RankScope { showsRankScopePicker ? groupRank.scope : .group }

    /// 순위 요청에 실을 인자. legacy · 문 닫힘 = (nil, nil) — 지금 바이트.
    var rankArguments: (scope: RankScope?, teamID: String?) {
        guard showsRankScopePicker else { return (nil, nil) }
        if groupRank.scope == .global { return (.global, nil) }
        return (.group, currentTeamID)
    }

    /// 순위 요청을 구별하는 열쇠(응답이 오는 사이 범위 · 그룹을 바꿨으면 그 응답을 버린다).
    var rankArgumentsKey: String {
        let args = rankArguments
        return "\(args.scope?.rawValue ?? "-")|\(args.teamID ?? "-")"
    }

    /// [그룹] 판인데 든 그룹이 없다(개인) — 요청 없이 '그룹에 들면 보여요'.
    var rankScopeNeedsGroup: Bool {
        showsRankScopePicker && groupRank.scope == .group && currentTeamID == nil
    }

    /// 내 '전체 순위 공개' 스위치(모르면 nil).
    func rankGlobalSwitch(_ board: RankBoardKind) -> Bool? {
        switch board {
        case .token: return groupRank.visibility?.token?.global
        case .minigame: return groupRank.visibility?.minigame?.global
        default: return groupRank.visibility?.duel?.global
        }
    }

    /// [전체] 판인데 내 스위치가 꺼져 있다 — '켜면 보여요'(§13-6 H). 스위치를 모르면 거짓.
    func rankScopeNeedsOptIn(_ board: RankBoardKind) -> Bool {
        showsRankScopePicker && groupRank.scope == .global && rankGlobalSwitch(board) == false
    }

    /// 범위 단추 옆 한 줄.
    var rankScopeCaption: String {
        groupRank.scope == .global ? GroupRankCopy.globalCaption : GroupRankCopy.groupCaption(selectedGroup?.name)
    }

    /// 설정에 '전체 순위 공개' 스위치를 세우는가 — group 모드이고 서버가 내 스위치 값을 말해 줬을 때(옛 서버면 숨김).
    var showsGlobalRankSwitches: Bool {
        showsRankScopePicker && groupRank.visibility != nil
    }

    // MARK: 흐름

    /// [그룹 | 전체] 고르기. 같은 쪽이면 아무 일도 없다. 바꾸면 보이는 판을 비우고 다시 읽는다(앞 범위의 줄이 새 범위 밑에 남지 않게).
    func selectRankScope(_ scope: RankScope) {
        guard showsRankScopePicker, scope != groupRank.scope else { return }
        groupRank.scope = scope
        if scope == .global { Task { @MainActor in await loadRankVisibilityIfNeeded() } }
        if isTokenBoardVisible {
            if !tokenBoard.isEmpty { tokenBoard = [] }
            tokenBoardLoaded = false
            loadTokenBoard()
        }
        resetMiniGameBoardsForScopeChange()
    }

    /// 내 순위 스위치를 읽는다(`my_account.rank`). 순위판 · 설정을 열 때. 60초 하한(`force` 면 바로). 문이 닫혀 있으면 0건.
    func loadRankVisibilityIfNeeded(force: Bool = false, now: Date = Date()) async {
        guard showsRankScopePicker, session != nil, !groupRank.visibilityFetching else { return }
        if !force, let last = groupRank.visibilityFetchedAt, now.timeIntervalSince(last) < 60 { return }
        groupRank.visibilityFetching = true
        groupRank.visibilityFetchedAt = now
        defer { groupRank.visibilityFetching = false }
        let generation = sessionGeneration
        guard let account = try? await withSessionRetry({ activeSession in
            try await service.fetchMyAccount(accessToken: activeSession.accessToken)
        }) else { return }
        guard generation == sessionGeneration, (account.status ?? .ok) == .ok else { return }
        if let rank = account.rank, groupRank.visibility != rank { groupRank.visibility = rank }
    }

    /// '전체 순위 공개' 스위치(설정 · 순위판의 [켜기]). 낙관 반영 → `set_rank_visibility` → 서버가 준 값으로 맞춤, 실패면 되돌림.
    /// 그룹 스위치는 지금 PATCH(`setTokenUsagePublic` · `setMiniGamePublic`)가 같은 칸이라 이 함수를 지나지 않는다.
    @discardableResult
    func setGlobalRankVisibility(_ board: RankBoardKind, on: Bool) async -> Bool {
        guard showsRankScopePicker, session != nil, !groupRank.switchInFlight.contains(board.rawValue) else { return false }
        groupRank.switchInFlight.insert(board.rawValue)
        defer { groupRank.switchInFlight.remove(board.rawValue) }
        let before = groupRank.visibility
        groupRank.visibility = Self.rankVisibility(before ?? RankVisibility(), board: board, global: on)
        groupRank.notice = nil
        let generation = sessionGeneration
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.setRankVisibility(accessToken: activeSession.accessToken, board: board, scope: .global, on: on)
            }
            guard generation == sessionGeneration else { return false }
            guard let response, (response.status ?? .ok) == .ok else {
                groupRank.visibility = before
                groupRank.notice = GroupRankCopy.switchFailed
                return false
            }
            if let rank = response.rank { groupRank.visibility = rank }
            // 켜고 끈 판이 보이고 있으면 다시 읽는다(전체 판은 켜야 줄이 온다).
            if board == .token, isTokenBoardVisible { loadTokenBoard() }
            if board == .minigame { resetMiniGameBoardsForScopeChange() }
            return true
        } catch {
            guard generation == sessionGeneration else { return false }
            groupRank.visibility = before
            if case .cancelled = classifyAuthError(error) { return false }
            groupRank.notice = authMessage(for: error, fallback: GroupRankCopy.switchFailed)
            return false
        }
    }

    /// 한 판의 전체 스위치만 바꾼 값(순수).
    nonisolated static func rankVisibility(_ base: RankVisibility, board: RankBoardKind, global: Bool) -> RankVisibility {
        var value = base
        switch board {
        case .token:
            var pair = value.token ?? RankSwitchPair()
            pair.global = global
            value.token = pair
        case .minigame:
            var pair = value.minigame ?? RankSwitchPair()
            pair.global = global
            value.minigame = pair
        default:
            var pair = value.duel ?? RankSwitchPair()
            pair.global = global
            value.duel = pair
        }
        return value
    }

    /// 범위가 바뀌었다 — 미니게임 오늘/역대 판을 비우고(앞 범위 줄이 남지 않게) 보이는 판이면 다시 읽는다.
    func resetMiniGameBoardsForScopeChange() {
        if !miniGameBoard.isEmpty { miniGameBoard = [] }
        miniGameBoardLoaded = false
        if miniGameYesterdayWinner != nil { miniGameYesterdayWinner = nil }
        if !miniGameAllTimeBoard.isEmpty { miniGameAllTimeBoard = [] }
        miniGameAllTimeLoaded = false
        miniGameAllTimeFreshKind = nil
        guard isMiniGamePanelVisible else { return }
        loadMiniGameBoard()
        if miniGameBoardScope == .allTime { loadMiniGameAllTimeBoard() }
    }
}
