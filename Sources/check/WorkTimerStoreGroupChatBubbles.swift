import CheckCore
import Foundation

// MARK: - 그룹 대화방 새 글 말풍선 (결정 MS-06 '맥은 말풍선' · NT-02 '그룹 알림 끄기', 계약 판 1 §3-6 · §5-1 · §13-7 `last`)
//
// 폰은 새 글마다 푸시(서버 G07)를 받고, 맥은 **캐릭터 말풍선** 한 장을 띄운다. 새 말풍선 장치는 없다 — 1:1 메시지 · 찌르기 ·
// 대결 신청과 **같은 채널**(`.poked(bubbleText:)` 리액션, 캐릭터가 숨어 있으면 peek)에 문구만 태운다(`CheckOverlayController`
// 의 그룹 대화방 갈래). 스토어는 큐(`groupChat.bubbles`)를 세우고, 띄우는 쪽이 맨 앞부터 띄우고 뺀다(1:1 메시지 큐와 같은 권한 나눔).
//
// 언제 한 장인가(전부 이 파일의 판정):
//  ① 실시간 `team_chat` 신호(페이로드는 믿지 않는다) → 묶어서 `team_chat_unread` 한 번 → **안 읽은 수가 늘어난 방**만.
//     안 읽은 수는 서버가 '내 커서 뒤의 남이 쓴 글'로 센다 — 내가 쓴 글(이 맥 · 다른 기기)은 늘리지 않는다.
//  ② 끄는 조건: 그 방 알림 끄기(내 그룹 설정 `chat_muted`) · 그룹 알림 끄기(`notify_muted`, NT-02 — 대화방 알림도 함께 꺼진다) ·
//     그 방이 지금 열려 있음(팝오버가 떠 있고 그 방 화면) · 문 닫힘(legacy · groups_ui · team_chat · not_enabled).
//  ③ 같은 방에 연달아 온 글은 **한 장으로 묶는다**: 아직 안 뜬 그 방 말풍선이 있으면 수를 더하고, 막 띄운 방은 `roomQuiet` 동안
//     다음 장을 미뤄 그 사이 글을 한 장에 담는다(79명 방에서 말풍선이 줄줄이 뜨지 않게).
//  ④ 보낸 사람 이름은 서버의 `last.from_display_name` 이다. 마지막 글이 이 맥이 보낸 글이면(그 사이 남의 글이 있었다) 이름 없이 '새 글'.
//  ⑤ 신선도는 1:1 메시지 말풍선과 같은 5분 — 기다리다 지나면 버린다(늦게 화면을 덮는 것보다 낫다). 대화방에는 글이 남는다.
//
// 팝오버를 열었든 닫았든 뜬다 — 1:1 새 글 말풍선 규칙과 같다(그쪽도 팝오버 상태를 보지 않고, 보고 있는 대화의 글만 거른다).
// 그래서 팝오버가 닫혀 있어도 말풍선을 띄울 수 있는 방이 하나라도 있으면 신호마다(묶어서) `team_chat_unread` 를 한 번 읽는다 —
// 모든 방을 꺼 두었으면 예전처럼 요청 0(표시만 해 두고 팝오버를 열 때 한 번).

/// 띄울 말풍선 한 장(방 하나).
struct GroupChatBubble: Equatable, Sendable, Identifiable {
    let id: Int
    let teamID: String
    var groupName: String
    /// 마지막 글을 쓴 사람(서버 `last.from_display_name`). nil = 마지막 글이 내 글이었다(이름 없이 '새 글').
    var senderName: String?
    /// 묶인 새 글 수.
    var count: Int
    var lastMessageID: Int64
    /// 마지막으로 더해진 때(신선도 기준).
    var arrivedAt: Date
    /// 이때까지는 띄우지 않는다(같은 방 말풍선 사이 간격 — ③).
    var notBefore: Date
}

enum GroupChatBubbleRules {
    /// 말풍선 전달 창 — 1:1 메시지 말풍선과 같은 5분(`WorkTimerStore.messageDisplayFreshnessSeconds`).
    static let freshness: TimeInterval = WorkTimerStore.messageDisplayFreshnessSeconds
    /// 같은 방 말풍선 사이 최소 간격(초). 그 안에 온 글은 다음 한 장에 묶인다.
    static let roomQuiet: TimeInterval = 30
    /// 큐 상한(방 수만큼이면 충분하다 — 그룹은 다섯까지).
    static let queueLimit = 10
    /// 팝오버가 닫혀 있을 때 신호 묶기(초) — 말풍선은 몇 초 늦어도 뜻이 같다. 열려 있으면 `GroupChatRules.signalCoalesce`.
    static let closedSignalCoalesce: TimeInterval = 5
}

@MainActor
extension WorkTimerStore {
    /// 그 방의 새 글을 말풍선으로 알려도 되는가(②). 요청 문과 같은 술어(`showsGroupChat`) 위에 방 · 그룹 알림 끄기와 '지금 보고 있음'.
    func groupChatBubbleAllowed(teamID: String) -> Bool {
        guard showsGroupChat, myGroupIDs.contains(teamID) else { return false }
        if let prefs = groupPrefs(for: teamID), prefs.chatMuted == true || prefs.notifyMuted == true { return false }
        if isMenuPresented, isGroupChatOpen, groupChat.teamID == teamID { return false }
        return true
    }

    /// 말풍선을 띄울 수 있는 방이 하나라도 있는가 — 팝오버가 닫혀 있을 때 신호를 읽을 까닭.
    var wantsGroupChatBubbleFetch: Bool {
        myGroups.contains { groupChatBubbleAllowed(teamID: $0.teamId) }
    }

    /// 안 읽은 수를 새로 받았다(실시간 신호가 부른 읽기만) — 늘어난 방마다 말풍선을 세우거나 묶는다(①~⑤).
    /// `previous` 는 받기 **전** 숫자다(없으면 `team_mine.chat_unread`, 그것도 없으면 처음 본 방이라 기준만 세운다).
    func noteGroupChatUnreadForBubbles(_ items: [GroupChatUnreadItem], previous: [String: Int], now: Date) {
        for item in items {
            let teamID = item.teamId
            let fresh = max(0, item.unread ?? 0)
            guard let old = previous[teamID] ?? myGroups.first(where: { $0.teamId == teamID })?.chatUnread,
                  fresh > old,
                  let last = item.last, let lastID = last.messageId else { continue }
            if let shown = groupChat.bubbledUpTo[teamID], lastID <= shown { continue }
            groupChat.bubbledUpTo[teamID] = lastID
            guard groupChatBubbleAllowed(teamID: teamID) else { continue }
            if let at = last.createdAt?.date, now.timeIntervalSince(at) > GroupChatBubbleRules.freshness { continue }
            let sender = groupChat.sentMessageIDs.contains(lastID)
                ? nil
                : last.fromDisplayName.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            enqueueGroupChatBubble(teamID: teamID, sender: sender, added: fresh - old, lastID: lastID, now: now)
        }
    }

    /// 큐에 넣는다 — 아직 안 뜬 같은 방 말풍선이 있으면 그 장에 묶는다(③).
    func enqueueGroupChatBubble(teamID: String, sender: String?, added: Int, lastID: Int64, now: Date) {
        let name = myGroups.first { $0.teamId == teamID }?.name ?? ""
        var queue = groupChat.bubbles
        if let index = queue.firstIndex(where: { $0.teamID == teamID }) {
            queue[index].count += max(1, added)
            queue[index].senderName = sender
            queue[index].lastMessageID = max(queue[index].lastMessageID, lastID)
            queue[index].arrivedAt = now
            queue[index].groupName = name
        } else {
            groupChat.bubbleSerial += 1
            let quietUntil = groupChat.bubbleShownAt[teamID].map { $0.addingTimeInterval(GroupChatBubbleRules.roomQuiet) } ?? now
            queue.append(GroupChatBubble(
                id: groupChat.bubbleSerial, teamID: teamID, groupName: name, senderName: sender, count: max(1, added),
                lastMessageID: lastID, arrivedAt: now, notBefore: max(now, quietUntil)
            ))
            if queue.count > GroupChatBubbleRules.queueLimit { queue.removeFirst(queue.count - GroupChatBubbleRules.queueLimit) }
        }
        groupChat.bubbles = queue
    }

    /// 지금 띄울 말풍선(없으면 nil). 기다리는 사이 끈 방 · 연 방 · 문 닫힘 · 5분 지난 것은 여기서 버린다(알리지 않는다).
    func nextGroupChatBubble(now: Date = Date()) -> GroupChatBubble? {
        let kept = groupChat.bubbles.filter {
            now.timeIntervalSince($0.arrivedAt) <= GroupChatBubbleRules.freshness && groupChatBubbleAllowed(teamID: $0.teamID)
        }
        if kept != groupChat.bubbles { groupChat.bubbles = kept }
        return kept.first { $0.notBefore <= now }
    }

    /// 띄웠다 — 큐에서 빼고 그 방의 간격을 잰다(③). 못 띄웠으면 부르지 않는다(1:1 메시지 큐와 같은 규약 — 늦게 뜨는 것은 손실이 아니다).
    func consumeGroupChatBubble(_ bubble: GroupChatBubble, now: Date = Date()) {
        groupChat.bubbles.removeAll { $0.id == bubble.id }
        groupChat.bubbleShownAt[bubble.teamID] = now
    }

    var hasPendingGroupChatBubbles: Bool { !groupChat.bubbles.isEmpty }
}
