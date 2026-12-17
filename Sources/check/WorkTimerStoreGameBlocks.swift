import CheckCore
import Foundation

// 〔GGL v2 · 12-11 — 그룹 게임 잠그기〕 맥 세션의 '내 그룹들이 막은 게임' 한 값 + 거절 고리 조립.
// 대표 #d_7cormrLxxfAD "막은 그룹 사람끼리만 못 하게" · #d_HrSigZXx2cNw(추천대로 · 맥 0.4.6 · 아이폰 1.0.25 · 안드로이드 판 14 에 넣음).
// 계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6.
//
// v2 에서 막힘은 **상대와의 쌍 판정**이라 서버만 안다 — 1:1 신청 · 수락 · 방 들어가기 · 초대 · 시작이 `game_blocked` 로 거절되고,
// 로비 사람 줄은 보는 사람 기준 `game_blocked`(이 게임 못 함)가 온다. 앱은 입구(혼자 칸 · 1:1 문 · 컴퓨터 상대 · 연습 · 미션 · 순위)를
// 미리 잠그지 않는다. 이 파일은 거절 글에 **어느 그룹**인지 붙이는 한 값과 고리만 둔다(아이폰 `MobileSessionStore.gameBlocks` 와 같은 식).

extension WorkTimerStore {
    /// 내 그룹들이 막은 게임(스위치 `features.team_game_blocks` ∧ `team_mine.teams[].game_blocks`). 로그아웃 · legacy · 꺼짐 · 옛 서버면 `.none`.
    var gameBlocks: GameBlocks {
        guard session != nil else { return .none }
        return .of(switchOn: groupGates.teamGameBlocks, groups: groupState.list?.gameBlockGroups ?? [])
    }

    /// 앱 조립 — 게임 스토어의 거절 고리(`game_blocked` → 그룹 이름 붙은 까닭 + 그룹 목록 다시 읽기).
    func makeGameBlockHook() -> GameBlockHook {
        GameBlockHook(blocks: { [weak self] in self?.gameBlocks ?? .none },
                      onRefusal: { [weak self] in self?.reloadGroupsAfterGameBlockRefusal() },
                      // 〔게임 스위치〕 서버가 `game_off` 로 거절했다 — 스위치를 바로 다시 읽어 그 게임 문 · 신청을 숨긴다.
                      onSwitchOff: { [weak self] in self?.refreshGameSwitches(force: true) })
    }

    /// 서버가 `game_blocked` 로 거절했다 — 그사이 그룹장이 막았을 수 있으니 그룹 목록(`team_mine`)을 다시 읽어 이름을 맞춘다.
    func reloadGroupsAfterGameBlockRefusal() {
        Task { @MainActor [weak self] in await self?.reloadGroups() }
    }

    /// 받은 박치기 축구 신청(팝오버 띠 · 로비 카드)의 까닭 — 수락이 `game_blocked`(같은 그룹 사람끼리)로 거절됐으면 한 줄, 아니면 nil.
    /// 있으면 [수락]을 빼고 [거절]만(언덕 1:1 과 같은 꼴).
    func bumpSoccerInviteBlockReason(_ matchID: String) -> String? {
        bumpSoccerDuel.inviteBlockReason(matchID)
    }

    /// 받은 탱크 1:1 신청의 그룹 막기 까닭(축구와 같은 꼴).
    func tankDuelInviteBlockReason(_ matchID: String) -> String? {
        tankDuel.inviteBlockReason(matchID)
    }

    /// 앱 조립 — 고리가 없던 열 스토어에 같은 고리를 단다(대기방 · 언덕 · 박치기 축구는 attach 자리에서 따로 단다).
    /// 고리가 있어야 `game_blocked` 가 그룹 이름 붙은 까닭으로 바뀌고 그룹 목록을 다시 읽는다.
    func installGameBlockHooks() {
        gomoku.gameBlockHook = makeGameBlockHook()
        chess.gameBlockHook = makeGameBlockHook()
        tetris.gameBlockHook = makeGameBlockHook()
        rummy.gameBlockHook = makeGameBlockHook()
        reversi.gameBlockHook = makeGameBlockHook()
        mahjong.gameBlockHook = makeGameBlockHook()
        crossyDuel.gameBlockHook = makeGameBlockHook()
        alkkagi.gameBlockHook = makeGameBlockHook()
        yut.gameBlockHook = makeGameBlockHook()
        tug.gameBlockHook = makeGameBlockHook()
    }
}
