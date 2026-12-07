import CoreGraphics

// MARK: - 위로 올리면 지난 대화를 저절로 더 불러오기 (2026-12-05)
//
// 대표 "그리고 애초에 지난 대화 더보기 버튼을 없애고 자동으로 최근 일정 대화 수 까지만 처음 불러오고 위로 올려볼려하면 그때 또
// 과거 대화수 몇개까지만 추가로딩 하고 이런식으로 방식좀 바꾸자"(12-05) · 맥 몫 결재 #d_omR2QnNVqnc0 "맥도 폰처럼 위로 올리면 저절로 불러오게 바꾸기".
// 1:1 대화(`MessageConversationView`)와 그룹 대화방(`GroupChatContent`)이 **같은 판정**을 쓴다 — 단추는 없고, 맨 위에 닿으면 한 쪽(50개)을 받는다.
// 처음 불러오는 양은 그대로다(1:1 = 24시간 머리 · 대화방 = 첫 쪽 50개).
//
// ── 부르는 때는 둘뿐이다 ──
//  ① **위로 올려 맨 위에 닿았다**(`scrolled`). 맨 위에서 `rearmDistance` 보다 멀어진 적이 있어야 "닿음"이다(`armed`).
//     닿음(40pt)과 다시 켜짐(120pt)의 폭을 일부러 벌린다 — 실측(12-05 화면 밖 창): 맨 위에 닿으면 게으른 더미가 윗줄을 재며
//     화면이 58pt 남짓 저절로 밀린다. 같은 폭이면 그 밀림이 다시 켜고, 살짝 올리기만 해도 또 받는다.
//     - 처음 열면 바닥에 붙지만, 바닥으로 보내기 전 첫 측정이 맨 위(0)로 올 수 있다 — 그 측정으로 부르면 열자마자 지난 쪽을 받고
//       읽던 자리(바닥)가 지난 쪽 경계로 끌려간다. 그래서 처음은 **꺼진 채**로 시작한다.
//     - 한 번 부르면 다시 끈다. 붙은 줄이 있으면 화면이 붙기 전 맨 위 글로 맞춰져(맨 위에서 멀어짐) 저절로 다시 켜진다.
//       붙은 줄이 없으면 맨 위에 그대로 있어도 다시 부르지 않는다(헛조회 고리 없음) — 사람이 내렸다 다시 올리면 그때 부른다.
//  ② **내용이 틀에 다 들어가 올릴 수가 없다**(`fits`). 스크롤이 없으니 ①이 영영 안 온다 — 단추도 없으니 이때는 저절로 받는다.
//     같은 열쇠(상대 · 방 + 줄 수)로는 한 번만 부른다 — 받아도 줄이 안 늘면 멈추고, 늘었는데 아직 다 들어가면 한 쪽 더 받는다.
// 실패는 저절로 다시 부르지 않는다(①의 끄기 · ②의 열쇠) — [다시 시도] 줄을 누르거나, 내렸다 다시 올리면 그때 다시 받는다.

struct ChatOlderAutoLoad: Equatable, Sendable {
    /// 맨 위에서 이만큼(pt) 안이면 "맨 위에 닿았다". 맨 위 상태 줄(22pt) 남짓 — 그 줄이 보이기 시작하면 받는다.
    static let nearTopThreshold: CGFloat = 40
    /// 맨 위에서 이만큼(pt)보다 멀어져야 다음 닿음을 받는다(말풍선 서너 줄 — 닿은 뒤의 저절로 밀림 · 살짝 내린 것은 치지 않는다).
    static let rearmDistance: CGFloat = 120

    /// 맨 위에서 멀어진 적이 있다 — 다음에 맨 위에 닿으면 부른다.
    private(set) var armed = false
    /// ②로 마지막에 부른 열쇠(같은 열쇠로는 다시 부르지 않는다).
    private(set) var firedFitKey: String?

    /// 스크롤 측정 한 번. `distanceFromTop` = 내용 맨 위가 틀 맨 위보다 얼마나 위에 있나(= 스크롤 위치, 맨 위면 0 이하).
    /// `canLoad` = 지금 받을 수 있는 상태(더 있음 · 받는 중 아님). **불러야 하면 true** 를 돌려준다(부른 것으로 친다).
    mutating func scrolled(distanceFromTop: CGFloat, canLoad: Bool) -> Bool {
        if distanceFromTop > Self.rearmDistance {
            armed = true
            return false
        }
        guard distanceFromTop <= Self.nearTopThreshold, armed, canLoad else { return false }
        armed = false
        return true
    }

    /// 내용이 틀에 다 들어가 올릴 수가 없을 때(부르는 쪽이 그렇다고 판정한 때만 부른다). `key` 는 상대 · 방과 줄 수를 묶은 값이다.
    /// **불러야 하면 true** 를 돌려준다.
    mutating func fits(key: String, canLoad: Bool) -> Bool {
        guard canLoad, firedFitKey != key else { return false }
        firedFitKey = key
        return true
    }
}
