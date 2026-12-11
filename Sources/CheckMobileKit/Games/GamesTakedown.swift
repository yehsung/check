import CheckCore

// 내린 게임 목록 — **한 곳**(아이폰 1.0.25). 안드로이드 판 14 `core/rules/.../groupgames/GamesTakedown.kt`(d74696c9)와 같은 이름 · 같은 둘.
// 근거: 대표 12-09 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." → 12-11 #d_C5un7dW45ppb "세 판은 두 게임을 숨긴 채 먼저 내고,
// 다음 판에서 새 모습으로 다시 열기"(아이폰 1.0.25 에도 안드로이드처럼 숨김 · 새 윷놀이 · 줄다리기는 1.0.26 에서 다시 연다).
// 숨김 자리 목록(안드로이드와 맞춤): .claude/mobile-design-1207/handoff/android-yut-tug-hidden-1211.md
//
// 여기 든 게임은 아이폰 앱 어디에도 보이지 않는다:
//   게임 고르기 칸 · '새 게임' 딱지 · 무리 머리 개수 · 진행 중 띠 · 탭 배지 · 받은 신청 · 방(스토어에 로비를 읽히지 않는다 — 초인종도 잇지 않는다) ·
//   알림 · 링크로 판 화면에 닿기 · 일일 미션 줄 · 그룹 '막은 게임' 체크 줄 · 읽기만 보는 요약 · 가입 전 '…는 이 그룹 사람끼리 할 수 없어요' 한 줄 · 칸 그림 받기.
// 게임 코드 · 코어 스토어 · 서버 · 저장 값은 그대로 둔다(지우지 않는다). 다시 열 때는 이 목록에서 그 키를 빼면 된다(대표 결재 뒤).
// `#if os(iOS)` 밖이다 — 맥 `swift test` 가 잰다(`V1025YutTugTakedownTests`).

package enum GamesTakedown {
    /// 내린 게임 키(그룹 게임 잠그기 키 · 미션 game 값 · 칸 `blockKey` 와 같은 글자). 비우면 모두 다시 열린다.
    package static let hidden: Set<String> = [GameBlockKey.yut, GameBlockKey.tug]

    /// 이 게임(키 · 판 이름 · 미션 이름 — `daily_` · `_duel` 을 떼고 본다)을 숨기는가.
    package static func hides(_ game: String) -> Bool { hidden.contains(GameBlockKey.keyOf(game)) }

    /// 그룹 '막은 게임' 체크 줄에 보일 게임(§2 차례 그대로 · 내린 게임 뺌).
    package static var shownBlockKeys: [(key: String, name: String)] { GameBlockKey.ordered.filter { !hides($0.key) } }

    /// 이름을 말할 막은 게임 키 — 내린 게임을 뺀다(`all` 은 그대로 — '모두 막기'는 그대로 '모든 게임'이다).
    /// 이 값은 **보이는 글에만** 쓴다. 저장할 값에는 쓰지 않는다(이미 막아 둔 윷놀이 · 줄다리기는 서버에 그대로 남는다).
    package static func namedBlockKeys(_ keys: [String]?) -> [String]? {
        keys.map { $0.filter { !hides($0) } }
    }

    /// 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 · 로그인 전 코드) — 내린 게임은 이름을 말하지 않는다. 그것만 막은 그룹이면 nil(줄 없음).
    /// 안드로이드 판 14 `GameBlockText.preJoinLine` 의 내림 거르기와 같은 결과다(코어 글자 함수는 맥과 같이 쓰므로 여기서 거른다).
    package static func preJoinLine(_ keys: [String]?) -> String? {
        GameBlockText.preJoinLine(namedBlockKeys(keys))
    }
}
