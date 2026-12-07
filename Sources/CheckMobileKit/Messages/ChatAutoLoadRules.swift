import CheckCore
import Foundation

// MARK: - 대화 화면 지난 글 저절로 불러오기(폰 1.0.23 — 1:1 · 그룹 대화방 한 벌)
//
// 대표(12-05 원문): "애초에 지난 대화 더보기 버튼을 없애고 자동으로 최근 일정 대화 수 까지만 처음 불러오고 위로 올려볼려하면
// 그때 또 과거 대화수 몇개까지만 추가로딩 하고 이런식으로 방식좀 바꾸자".
//
// 지키는 것(총괄 지시):
//  ① 단추를 없앤다. 방에 들어가면 최근 글을 한 쪽(`pageSize`)만큼 먼저 — 1:1 은 24시간 머리가 그보다 적을 때 첫 쪽을 한 번 받고,
//     그룹 대화방은 지금처럼 최근 쪽(`team_chat_page` before nil) 한 번이다.
//  ② 사람이 위로 끌어 올려 맨 위에서 한 화면 안에 **멈추면** 그 위 한 쪽을 저절로 더 받는다(멈출 때만 본다 — 쪽이 붙은 순간의 옛 거리에
//     속아 잇달아 부르지 않게). 서버가 "더 없다"고 하면(30일 보관 끝) 멈춘다. 받는 동안은 맨 위에 떠 있는 표시(`ChatOlderLoadingBadge`).
//  ③ 읽던 자리가 튀지 않게 — 부를 때 화면 맨 위에 있던 말(`onScrollTargetVisibilityChange` + 말 줄만 `scrollTargetLayout`)을 쥐었다가,
//     붙은 뒤 그 말을 다시 맨 위에 둔다(어긋나도 말풍선 하나 안). 12-05 UI 시험: `defaultScrollAnchor(.bottom, for: .sizeChanges)` ·
//     늘어난 높이만큼 내리기 · `ScrollPosition` id 추적만으로는 모두 20줄 넘게 튀었다(헤드리스 화면 녹화로 확인).
//  ④ 같은 구간을 두 번 부르지 않는다 — 받는 중이면 안 부르고(스토어 문 하나), 커서는 뒤로만 가며, 붙일 때 겹친 id 는 버린다.
//  ⑤ 실패하면 저절로 다시 부르지 않는다 — 맨 위 줄의 [다시 시도]를 사람이 누를 때만(실패가 끝없는 호출이 되지 않게).
//  ⑥ 처음 그림의 위치(0)에 속지 않는다 — 사람이 한 번이라도 끌어 본 뒤에만 위치로 부른다(`userScrolled`).
//  ⑦ 한 쪽 수는 서버를 바꾸지 않고 되는 값: 1:1 `message_page` · 그룹 `team_chat_page` 모두 50(두 함수 상한 100). 안드로이드도 같은 수.
package enum ChatAutoLoadRules {
    /// 한 번에 불러오는 글 수(⑦). 1:1 은 코어 `MessageNoticeText.olderPageLimit` 과 같아야 한다(시험이 잰다).
    package static let pageSize = 50
    /// 맨 위에서 이만큼 안이면 더 부른다(점). 화면 높이가 이보다 작으면 이 값.
    package static let minimumTriggerDistance: Double = 320

    /// 위치로 더 부를 때인가(② · ⑤ · ⑥).
    /// - `canLoad`: 스토어가 지금 부를 수 있다고 한다(받는 중 · 실패 · 끝 · 함수 없음이 아님).
    /// - `distanceToTop`: 보이는 칸 위 끝이 내용 맨 위에서 떨어진 거리(점).
    /// - `scrollIdle`: 스크롤이 멈춰 있다(끄는 중 · 미끄러지는 중에 붙이면 자리 맞추기가 먹히지 않았다 — 12-05 UI 시험).
    package static func shouldLoad(canLoad: Bool, userScrolled: Bool, scrollIdle: Bool, distanceToTop: Double, containerHeight: Double) -> Bool {
        guard canLoad, userScrolled, scrollIdle else { return false }
        return distanceToTop <= max(containerHeight, minimumTriggerDistance)
    }

    /// 대화 맨 위 줄로 세울 상태인가 — 실패([다시 시도]) · 끝(30일 끝)만. 쉬는 중은 아무것도 안 그리고, 받는 중은 떠 있는 표시다
    /// (`ChatOlderLoadingBadge`) — 줄로 끼우면 그 높이만큼 보던 글이 밀렸다가 돌아왔다.
    package static func showsInlineRow(_ state: MessagesOlderRowState?) -> Bool {
        state == .failed || state == .end
    }

    /// 붙은 뒤 돌아갈 말(③) — 보이는 줄(위→아래) 가운데 첫 **말**. 날짜 줄은 안 된다: 같은 날의 더 옛 말이 붙으면 날짜 줄이 그 위로
    /// 옮겨 가 엉뚱한 곳으로 돌아갔다(12-05 진단 기록). 보내는 중 줄은 맨 아래라 쓸 일이 없지만 같이 거른다.
    package static func pinCandidate(_ visibleIDs: [String]) -> String? {
        visibleIDs.first { !$0.hasPrefix(MessagesConversationItem.dayIDPrefix) && !$0.hasPrefix(MessagesConversationItem.pendingIDPrefix) }
    }

    /// 1:1 대화를 열 때 첫 쪽을 받을까 — 24시간 머리에 이 상대 말이 한 쪽보다 적고, 이 대화의 지난 쪽을 아직 안 받았다(①).
    package static func loadsFirstPageOnOpen(headCount: Int, alreadyPaged: Bool) -> Bool {
        !alreadyPaged && headCount < pageSize
    }
}
