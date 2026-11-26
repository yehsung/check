import CheckCore
import Foundation

// 그룹 개편 대결 묶음 연결(게임 추가 인계 duel/notes/HANDOFF-bugfix-wiring.md) — 대결 스토어 8종(`attach(host: self)`)이
// 모드와 순위 스위치를 공용 층 한 곳에서 읽게 한다. 이 연결이 없으면 대결 화면은 켜는 날에도 legacy(자유 글 · 지금 판돈 · 순위 범위 없음)로 남는다.
//  · 모드 = `groupGates`(app_bootstrap → 첫 답 전엔 지난번 문). 로그아웃이면 legacy — 다음 사람에게 앞사람 모드가 새지 않는다.
//  · 순위 스위치 = 설정 · 순위 화면이 읽어 둔 `my_account.rank`(`groupRank.visibility`). 아직 안 읽었으면 nil(서버 `need_opt_in` 만 본다).
//  · 판 안 자유 글은 legacy 에서 지금 그대로, group 모드에서만 빠른 문구(세 기기 같은 규칙 — 게임 추가 · check 개발 확인 11-26).
extension WorkTimerStore: DuelGroupGatesSource {
    var duelGroupGates: GroupGates { isSignedIn ? groupGates : .legacy }
    var duelAccountRank: RankVisibility? { isSignedIn ? groupRank.visibility : nil }
}
