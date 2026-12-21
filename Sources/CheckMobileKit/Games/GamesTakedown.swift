import CheckCore

// 내린 게임 목록 — **한 곳**(아이폰 1.0.25). 안드로이드 판 14 `core/rules/.../groupgames/GamesTakedown.kt`(d74696c9)와 같은 이름 · 같은 둘.
// 근거: 대표 12-09 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." → 12-11 #d_C5un7dW45ppb "세 판은 두 게임을 숨긴 채 먼저 내고,
// 다음 판에서 새 모습으로 다시 열기"(아이폰 1.0.25 에도 안드로이드처럼 숨김 · 새 윷놀이 · 줄다리기는 1.0.26 에서 다시 연다).
// 숨김 자리 목록(안드로이드와 맞춤): .claude/mobile-design-1207/handoff/android-yut-tug-hidden-1211.md
//
// 〔12-12 새 게임 셋 내림〕 대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기" — 두 폰(아이폰 1.0.25 · 안드로이드 판 14)에는
// 언덕 드라이브(혼자 `hill` · 1:1 `hill_duel` → 같은 키 `hill`) · 박치기 축구(`bump_soccer` — 1:1 + 컴퓨터와 연습) · 아잉 탱크(`tank` — 혼자)가
// 보이지 않는다. 고친 뒤 다음 판에서 함께 연다(출시는 기다리지 않는다). 윷 · 줄다리기와 같은 자리에 더해 혼자 게임 자리
// (순위 탭 게임 칩 · 허브 오늘 순위 · 게임 탭 당기기 · `games/hill|tank` 링크)와 1:1 자리(문 · 로비 · 깨어남 조회)도 이 한 곳을 따른다.
// 인계: .claude/games-fb-1212/phone-hide/HANDOFF-ios-1212.md
//
// 여기 든 게임은 아이폰 앱 어디에도 보이지 않는다:
//   게임 고르기 칸 · '새 게임' 딱지 · 무리 머리 개수 · 진행 중 띠 · 탭 배지 · 받은 신청 · 방(스토어에 로비를 읽히지 않는다 — 초인종도 잇지 않는다) ·
//   알림 · 링크로 판 화면에 닿기 · 일일 미션 줄 · 그룹 '막은 게임' 체크 줄 · 읽기만 보는 요약 · 가입 전 '…는 이 그룹 사람끼리 할 수 없어요' 한 줄 · 칸 그림 받기 ·
//   (혼자 게임) 순위 탭 게임 칩 · 허브 오늘 순위 조회 · `games/<게임>` 링크.
// 게임 코드 · 코어 스토어 · 서버 · 저장 값은 그대로 둔다(지우지 않는다). 다시 열 때는 이 목록에서 그 키를 빼면 된다(대표 결재 뒤).
// `#if os(iOS)` 밖이다 — 맥 `swift test` 가 잰다(`V1025YutTugTakedownTests` · `V1025NewThreeTakedownTests`).

package enum GamesTakedown {
    /// 내린 게임 키(그룹 게임 잠그기 키 · 미션 game 값 · 칸 `blockKey` · 미니게임 원시값과 같은 글자). 비우면 모두 다시 열린다.
    package static let hidden: Set<String> = [
        // 〔1.0.27 다시 엶〕 윷놀이 · 줄다리기는 목록에서 뺐다 — 대표 #d_uplcKyndgOiX "맥부터 먼저 열고, 두 폰은 판이 나오는 대로 열기".
        // 새 판 화면(#d_N3SndJHjKRhW · games/yut-tug-ui-ios 72a047cf5)을 이 판에 합쳤다. 서버 문(yut/tug_device_min_build ios)은
        // 이 판이 나온 날 연다. 다시 막는 것은 게임 스위치(yut · tug — 상시 규칙 #r_YBPkONiO6CrC)다.
        // 〔12-12〕 대표 #d_gyqkKyZxfxXW — 언덕 드라이브(혼자 + 1:1) · 박치기 축구.
        // 〔12-18〕 아잉 탱크는 1:1 로 다시 연다(#d_9zA8ZJo71ygK — 막는 것은 서버 스위치 tank_duel) · 혼자 판만 아래 `hiddenSolo` 로 숨는다.
        // 〔1.0.28 다시 엶〕 언덕 드라이브는 묘기 코스로 다시 연다(#d_JnAfW28zHa37 화면 · #d_I46mw2DgbD4Q 다음 판) — 막는 것은 서버 스위치
        // hill_stunt(혼자) · hill_duel(1:1)이고, 1:1 문은 hill_duel_ios_min_build. 세 판이 다 나온 날 서버에서 켠다.
        GameBlockKey.bumpSoccer,
    ]

    /// 혼자 판만 내린 게임 — 〔12-18〕 아잉 탱크는 1:1 경쟁만 남긴다(대표 #d_ykh6WskGW6Vy '한 판에서 서로 쏘는 1:1로, 경쟁만 두기').
    /// 혼자 판 자리(칸 · 순위 탭 게임 칩 · 허브 오늘 순위 · 게임 탭 당기기 · `games/tank` 링크 · 혼자 일일 미션)만 숨긴다.
    /// 키 `tank` 는 이제 1:1 의 그룹 잠그기 키라 `hidden` 에 두지 않는다 — 1:1(칸 `tank.duel` · 스위치 `tank_duel`)은 내림이 아니라 서버 스위치를 따른다.
    package static let hiddenSolo: Set<MiniGameKind> = [.tank]

    /// 이 게임(키 · 판 이름 · 미션 이름 — `daily_` · `_duel` 을 떼고 본다)을 숨기는가.
    package static func hides(_ game: String) -> Bool { hidden.contains(GameBlockKey.keyOf(game)) }

    /// 이 혼자 게임을 숨기는가(내린 게임 키 · 혼자만 내린 게임).
    package static func hidesSolo(_ kind: MiniGameKind) -> Bool { hiddenSolo.contains(kind) || hides(kind.rawValue) }

    /// 게임 칸을 숨기는가 — 혼자 칸은 `hidesSolo`, 나머지는 막힘 키(`hides`).
    package static func hidesEntry(_ entry: GamesHubEntry) -> Bool {
        if entry.group == .solo, let kind = MiniGameKind(rawValue: entry.id), hidesSolo(kind) { return true }
        return hides(entry.blockKey)
    }

    /// 일일 미션 줄을 숨기는가 — 내린 게임 + 혼자만 내린 게임의 혼자 미션(`daily_tank` → game `tank`).
    /// 1:1 미션은 game 값이 `tank_duel` 처럼 `_duel` 로 끝나 혼자 판과 갈린다.
    package static func hidesMission(_ game: String) -> Bool {
        if hides(game) { return true }
        let bare = game.hasPrefix("daily_") ? String(game.dropFirst(6)) : game
        return MiniGameKind(rawValue: bare).map(hidesSolo) ?? false
    }

    /// 그룹 '막은 게임' 체크 줄에 보일 게임(§2 차례 그대로 · 내린 게임 뺌).
    package static var shownBlockKeys: [(key: String, name: String)] { GameBlockKey.ordered.filter { !hides($0.key) } }

    /// 이름을 말할 막은 게임 키 — 내린 게임을 뺀다(`all` 은 그대로 — '모두 막기'는 그대로 '모든 게임'이다).
    /// 이 값은 **보이는 글에만** 쓴다. 저장할 값에는 쓰지 않는다(이미 막아 둔 윷놀이 · 줄다리기는 서버에 그대로 남는다).
    package static func namedBlockKeys(_ keys: [String]?) -> [String]? {
        keys.map { $0.filter { !hides($0) } }
    }

    /// 폰에 서는 혼자 게임(`MiniGameKind.phoneCases`)에서 내린 게임을 뺀 목록 — 순위 탭 게임 칩 · 허브 오늘 순위 · 게임 탭 당기기 · 상금 줄 실패 판정.
    /// 코어 목록은 맥 · 맥 시험이 같이 읽으므로 그대로 두고, 아이폰이 부르는 자리에서 거른다(목록 차례 그대로).
    package static func shown(_ kinds: [MiniGameKind]) -> [MiniGameKind] { kinds.filter { !hidesSolo($0) } }

    /// 그룹 설정 '모두 막기'를 **끌 때** 남길 값(12-12 숨김 검토) — 보이는 줄은 비우고, 저장된 값 가운데 내린 게임 키만 남긴다.
    /// 내린 게임(윷놀이 · 줄다리기 · 언덕 드라이브 · 박치기 축구)은 줄이 없어 되살릴 길이 없다 — 빈 값으로 두면 켰다 끄기만 해도
    /// [저장]이 켜지고, 누르면 맥에서 막아 둔 그 키가 서버에서 조용히 풀린다. 안드로이드 판 14 `GroupGameBlocksCard`(9cbade947)와 같은 규칙.
    package static func keptWhenAllOff(_ saved: [String]) -> [String] {
        GameBlockKey.normalized(saved.filter { hides($0) })
    }

    /// 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 · 로그인 전 코드) — 내린 게임은 이름을 말하지 않는다. 그것만 막은 그룹이면 nil(줄 없음).
    /// 안드로이드 판 14 `GameBlockText.preJoinLine` 의 내림 거르기와 같은 결과다(코어 글자 함수는 맥과 같이 쓰므로 여기서 거른다).
    package static func preJoinLine(_ keys: [String]?) -> String? {
        GameBlockText.preJoinLine(namedBlockKeys(keys))
    }
}
