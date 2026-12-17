import Foundation

// MARK: - 눈사람 아잉이 잠긴 칸 — '1월 공개 예정' (12-18 대표 결정 · 세 기기 같은 글)
//
// 대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자" — 눈사람 아잉이를 상점 · 고르기에 **잠긴 칸으로 지금 보이게** 하되
// 얻는 길(루비 · 뽑기 · 조각 교환 · 선물 · 미션)은 하나도 열지 않는다. 인계 `.claude/reward-plan-1218/HANDOFF-snowman-showcase-1218.md` '세 기기'.
// 서버는 이 글을 아는 판(능력 번호 14 — `ShopWire.snowmanShowcaseProtocol`)에만 칸을 싣는다(가격표 `min_protocol 14` · `gacha_only true`).
// 칸은 '판매 아님' 갈래(`CharacterCatalog.isMissionRewardBuiltIn`)를 타서 '뽑기 전용' · '뽑기 또는 조각 N개' · [구매하기]가 서지 않는다.
// 날짜는 앱에 박지 않는다 — 1월 행사가 근무 미션으로 정해지면 서버 `event_missions` 의 눈사람 줄이 글을 바꾼다(앱 업데이트 없이).

/// 눈사람 아잉이 잠긴 칸의 글자(순수 — 맥 · 아이폰이 같이 쓴다 · 안드로이드 `SnowmanAingShowcase.kt` 와 같은 글).
package nonisolated enum SnowmanAingShowcase {
    /// 잠긴 칸 아래 줄(자물쇠 옆) — 행사 줄이 없을 때.
    package static let lockedCaption = "1월 공개 예정"
    /// 누를 때 · 말풍선 · 읽기 이름 — 행사 줄이 없거나 그 줄의 부제가 비었을 때.
    package static let lockedHint = "얻는 방법은 1월에 공개돼요"
    /// 행사 줄(`event_missions` 에 `character_id = aing_snowman`)이 왔을 때의 아래 줄.
    package static let eventCaption = "겨울 이벤트"

    /// 눈사람 행사 줄(서버 순서의 첫 줄). 없으면 nil.
    package static func event(in events: [EventMission]) -> EventMission? {
        events.first { $0.characterID == RemoteArtCharacters.snowman.id }
    }

    /// 아래 줄 — 행사 줄이 있으면 '겨울 이벤트', 없으면 '1월 공개 예정'.
    package static func caption(events: [EventMission]) -> String {
        event(in: events) == nil ? lockedCaption : eventCaption
    }

    /// 얻는 길 — 행사 줄의 부제(서버 글) · 부제가 비면 그 줄의 제목(안드로이드 판 16 이 정한 빈 경우 — 세 기기 같게) ·
    /// 줄이 없거나 둘 다 비면 '얻는 방법은 1월에 공개돼요'.
    package static func hint(events: [EventMission]) -> String {
        guard let row = event(in: events) else { return lockedHint }
        if !row.subtitle.isEmpty { return row.subtitle }
        let title = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? lockedHint : title
    }
}
