import CheckCore
import Foundation

// MARK: - 그룹 대화방 새 글 말풍선 (결정 MS-06 '맥은 말풍선' · NT-02 '그룹 알림 끄기', 계약 판 1 §3-6 · §5-1 · §13-7 `last`)
//
// 폰은 새 글마다 푸시(서버 G07)를 받고, 맥은 **캐릭터 말풍선** 한 장을 띄운다. 새 말풍선 장치는 없다 — 1:1 메시지 · 찌르기 ·
// 대결 신청과 **같은 채널**(`.poked(bubbleText:)` 리액션, 캐릭터가 숨어 있으면 peek)에 문구만 태운다(`CheckOverlayController`
// 의 그룹 대화방 갈래). 스토어는 큐(`groupChat.bubbles`)를 세우고, 띄우는 쪽이 맨 앞부터 띄우고 뺀다(1:1 메시지 큐와 같은 권한 나눔).
//
// 언제 한 장인가(전부 이 파일의 판정):
//  ① 실시간 `team_chat` 신호(페이로드는 믿지 않는다) → 묶어서 `team_chat_unread` 한 번 → **셈한 자리 뒤에 새 글이 있는 방**만.
//     기준은 방마다 따로 둔다(`groupChat.bubbleBase` — 셈한 마지막 글 id · 그때의 안 읽은 수). 배지 숫자(`groupChat.unread`)를 기준으로
//     쓰지 않는다(검토 chat#1 · #2): 배지는 보고 있는 방을 0 으로 접고, 보통 읽기(팝오버 열기 · 60초)도 옮긴다 — 그 숫자로 재면
//     열어 둔 방이 '마지막 읽음 뒤 전체 수'로 부풀고, 보통 읽기가 먼저 담은 새 글은 신호 몫 읽기에서 '증가 없음'이 된다.
//     · 새 글 = `last.message_id` 가 기준 id 보다 크다(안 읽은 수가 0 이면 다른 기기에서 다 읽었다 — 알리지 않는다).
//     · 몇 개 = 안 읽은 수가 기준보다 늘었으면 그 차이. 안 늘었으면(폰에서 읽어 커서가 옮겨졌다 · 가린 글이 빠졌다) 몇 개인지
//       모른다 — 마지막 글이 남의 글이면 1(수를 띄우지 않는다), 내 글이면 남의 새 글이 있다고 말할 수 없어 알리지 않는다.
//     · 보통 읽기는 새 글을 보아도 기준을 옮기지 않는다(곧 올 신호 몫 읽기가 셈한다). 새 글이 없으면 숫자만 맞춘다(폰에서 읽음).
//     · 이 맥에서 읽으면(방 첫 쪽 · 읽음 커서) 기준이 그 글 · 0 이 된다.
//     안 읽은 수는 서버가 '내 커서 뒤의 남이 쓴 글'로 센다 — 내가 쓴 글(이 맥 · 다른 기기)은 늘리지 않는다.
//  ② 끄는 조건: 그 방 알림 끄기(내 그룹 설정 `chat_muted`) · 그룹 알림 끄기(`notify_muted`, NT-02 — 대화방 알림도 함께 꺼진다) ·
//     **집중 모드**(SF-05 · MS-06 '집중 동안에는 대화방 알림을 보내지 않고 안 읽은 수만 쌓는다' — 서버 푸시 거르기 §5-2 3번과 같다.
//     맥 말풍선은 그 푸시 자리다) · 그 방이 지금 열려 있음(팝오버가 떠 있고 그 방 화면) · 문 닫힘(legacy · groups_ui · team_chat · not_enabled).
//     **조용한 시간**(RG-03)과 폰에서 끈 방 알림은 `team_chat_unread` 의 G10 칸으로 안다(봉투 `quiet_hours` · 줄 `muted` — 계약 §13-7).
//     서버가 `team_chat` 신호를 그대로 보내므로 맥이 그 칸을 보고 말풍선만 막는다. 이 둘은 **읽기를 막지 않는다**(`wantsGroupChatBubbleFetch`
//     는 보지 않는다) — 막으면 조용한 시간이 끝났다 · 폰에서 알림을 다시 켰다는 것을 다음 읽기로 알 길이 없다. 칸이 없는 옛 서버(G10 전)는
//     거짓 · 빈 집합이라 지금과 같다(조용한 시간에도 뜬다).
//  ③ 같은 방에 연달아 온 글은 **한 장으로 묶는다**: 아직 안 뜬 그 방 말풍선이 있으면 수를 더하고, 막 띄운 방은 `roomQuiet` 동안
//     다음 장을 미뤄 그 사이 글을 한 장에 담는다(79명 방에서 말풍선이 줄줄이 뜨지 않게).
//  ④ 보낸 사람 이름은 서버의 `last.from_display_name` 이다. 마지막 글이 내 글이면(그 사이 남의 글이 있었다) 이름 없이 '새 글' —
//     내 글은 서버의 `last.mine`(G10 — 다른 기기에서 쓴 내 글도)이다. 칸이 없는 옛 서버면 이 맥이 보낸 글 id, 또는 보낸 사람 이름이
//     내 별명과 같은 글로 가른다(임시 길 — G10 이 들어오면 쓰이지 않는다).
//  ⑤ 신선도는 1:1 메시지 말풍선과 같은 5분 — 기다리다 지나면 버린다(늦게 화면을 덮는 것보다 낫다). 대화방에는 글이 남는다.
//
// 팝오버를 열었든 닫았든 뜬다 — 1:1 새 글 말풍선 규칙과 같다(그쪽도 팝오버 상태를 보지 않고, 보고 있는 대화의 글만 거른다).
// 그래서 팝오버가 닫혀 있어도 말풍선을 띄울 수 있는 방이 하나라도 있으면 신호를 묶어서 `team_chat_unread` 를 읽는다 —
// 모든 방을 꺼 두었으면(집중 모드 포함) 예전처럼 요청 0(표시만 해 두고 팝오버를 열 때 한 번).
// **닫힌 팝오버의 읽기는 30초에 한 번까지**(검토 chat#4): 79명 방이 5초에 한 글이면 맥을 켠 그룹원 전원이 5초마다 한 번씩 읽어
// 서버(그룹마다 내 커서부터 세는 `team_chat_unread`)에 초당 16건쯤이 된다. 첫 신호는 5초 묶기 뒤 읽고, 그 뒤로는 지난 읽기에서
// 30초(`closedFetchMinInterval` = 같은 방 말풍선 간격 `roomQuiet`)가 지나야 다시 읽는다 — 같은 방 말풍선은 어차피 30초에 한 장이라
// 더 자주 읽어도 더 뜨지 않는다. 팝오버를 열면 기다리던 읽기를 열린 팝오버의 짧은 묶기로 다시 건다(`noteGroupChatMenuPresented`).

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
    /// 나를 부른 글이 들었다(⑥ — '○○님이 나를 불렀어요'). 방 알림을 꺼 둔 방에도 뜬다.
    var callsMe: Bool = false
    /// 나를 부른 사람(마지막 글이 나를 부른 글일 때만 안다 — 모르면 nil, '나를 부른 글이 있어요').
    var calledBy: String? = nil
}

/// 방 하나의 말풍선 기준 — 셈한(알렸거나 알리지 않기로 한) 마지막 글과 그때의 안 읽은 수(①).
struct GroupChatBubbleBase: Equatable, Sendable {
    /// nil = 모른다(`team_mine.chat_unread` 숫자로만 세운 첫 기준 — 그때는 숫자가 늘어야만 새 글로 본다).
    var lastMessageID: Int64?
    var unread: Int
    /// 그때의 나를 부른 안 읽은 글 수(`mentions_unread` — ⑥).
    var mentionsUnread: Int = 0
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
    /// 팝오버가 닫혀 있을 때 안 읽은 수 읽기 사이 최소 간격(초) — 같은 방 말풍선 간격과 같다(그보다 자주 읽어도 같은 방 말풍선은 더 뜨지 않는다).
    static let closedFetchMinInterval: TimeInterval = roomQuiet

    /// 팝오버가 닫혀 있을 때 신호 뒤 읽기까지 기다릴 시간 — 묶기와, 지난 읽기에서 최소 간격까지 남은 시간 가운데 긴 쪽.
    static func closedSignalDelay(coalesce: TimeInterval, minInterval: TimeInterval, lastFetchAt: Date?, now: Date) -> TimeInterval {
        guard let lastFetchAt else { return coalesce }
        return max(coalesce, lastFetchAt.addingTimeInterval(minInterval).timeIntervalSince(now))
    }
}

@MainActor
extension WorkTimerStore {
    /// 그 방의 새 글을 말풍선으로 알려도 되는가(②). 요청 문과 같은 술어(`showsGroupChat`) 위에 집중 모드 · 방 · 그룹 알림 끄기와
    /// '지금 보고 있음'. 집중을 켜면 모든 방이 거짓이라 닫힌 팝오버는 신호에 요청 0(표시만 해 두고 열 때 한 번)이다.
    func groupChatBubbleAllowed(teamID: String) -> Bool {
        guard showsGroupChat, !focusMode, myGroupIDs.contains(teamID) else { return false }
        if let prefs = groupPrefs(for: teamID), prefs.chatMuted == true || prefs.notifyMuted == true { return false }
        if isViewingGroupChat(teamID: teamID) { return false }
        return true
    }

    /// 나를 부른 글 말풍선을 띄워도 되는가(⑥ · 멘션 계약 §3 · 대표 #d_KTgASmLvh9MM '방 알림을 꺼 둬도 불린 사람에게는 알림').
    /// 방 알림 끔(`chat_muted` · 폰에서 끈 방 알림)은 보지 않는다. 그룹 알림 전부 끔(`notify_muted`) · 집중 모드 · 조용한 시간 · 그 방을 보고 있음은 막는다.
    func groupChatMentionBubbleAllowed(teamID: String) -> Bool {
        guard showsGroupChat, !focusMode, myGroupIDs.contains(teamID) else { return false }
        if let prefs = groupPrefs(for: teamID), prefs.notifyMuted == true { return false }
        if isViewingGroupChat(teamID: teamID) { return false }
        return !groupChat.serverQuietHours
    }

    /// 서버가 지난 읽기에서 이 방 말풍선을 막으라고 했다(G10 — 조용한 시간 · 폰에서 끈 방 알림). 말풍선을 세울 때와 띄울 때만 본다(②).
    func groupChatBubbleServerSilenced(teamID: String) -> Bool {
        groupChat.serverQuietHours || groupChat.serverMutedTeamIDs.contains(teamID)
    }

    /// 말풍선을 띄울 수 있는 방이 하나라도 있는가 — 팝오버가 닫혀 있을 때 신호를 읽을 까닭. 서버 칸(조용한 시간 · 방 끔)은 보지 않는다(②).
    var wantsGroupChatBubbleFetch: Bool {
        myGroups.contains { groupChatBubbleAllowed(teamID: $0.teamId) || groupChatMentionBubbleAllowed(teamID: $0.teamId) }
    }

    /// 안 읽은 수를 새로 받았다(모든 읽기 — `fromSignal` 은 실시간 신호가 부른 읽기). 셈한 자리 뒤에 새 글이 있는 방마다
    /// 말풍선을 세우거나 묶는다(①~⑤). 신호 몫이 아닌 읽기(팝오버 열기 · 60초)는 기준만 맞추고 새 글은 남겨 둔다(①).
    func noteGroupChatUnreadForBubbles(_ items: [GroupChatUnreadItem], fromSignal: Bool, now: Date) {
        for item in items {
            let teamID = item.teamId
            let fresh = max(0, item.unread ?? 0)
            let mentions = max(0, item.mentionsUnread ?? 0)
            let lastID = item.last?.messageId
            // 처음 보는 방 — 신호 몫이면 `team_mine.chat_unread` 를 첫 기준으로(앱을 켠 뒤 첫 글도 알린다), 아니면 기준만 세운다.
            let teamMineBase = myGroups.first { $0.teamId == teamID }?.chatUnread.map { GroupChatBubbleBase(lastMessageID: nil, unread: max(0, $0)) }
            guard let base = groupChat.bubbleBase[teamID] ?? (fromSignal ? teamMineBase : nil) else {
                groupChat.bubbleBase[teamID] = GroupChatBubbleBase(lastMessageID: lastID, unread: fresh, mentionsUnread: mentions)
                continue
            }
            // 셈한 자리 뒤에 새 글이 없다 — 숫자만 맞춘다(다른 기기에서 읽음 · 가린 글 · 차단으로 빠진 글).
            guard let last = item.last, let lastID, base.lastMessageID.map({ lastID > $0 }) ?? true else {
                groupChat.bubbleBase[teamID] = GroupChatBubbleBase(lastMessageID: [base.lastMessageID, lastID].compactMap { $0 }.max(),
                                                                   unread: fresh, mentionsUnread: mentions)
                continue
            }
            // 새 글이 있다. 보통 읽기는 기준을 옮기지 않는다 — 곧 올 신호 몫 읽기가 셈한다(먼저 담으면 그 읽기가 '증가 없음'을 본다).
            guard fromSignal else { continue }
            groupChat.bubbleBase[teamID] = GroupChatBubbleBase(lastMessageID: lastID, unread: fresh, mentionsUnread: mentions)
            let mine = isMyGroupChatLast(last)
            let added = Self.groupChatBubbleAdded(fresh: fresh, base: base, lastIsMine: mine)
            let calledMe = Self.groupChatMentionAdded(mentions: mentions, base: base, lastCallsMe: last.mentionsMe?.value == true)
            // 나를 부른 글은 방 알림을 꺼 둔 방에도 뜬다(⑥). 보통 새 글은 지금 규칙 그대로(②).
            let allowed = calledMe ? groupChatMentionBubbleAllowed(teamID: teamID)
                : (added != nil && groupChatBubbleAllowed(teamID: teamID) && !groupChatBubbleServerSilenced(teamID: teamID))
            guard allowed else { continue }
            if let at = last.createdAt?.date, now.timeIntervalSince(at) > GroupChatBubbleRules.freshness { continue }
            let sender = mine ? nil : last.fromDisplayName.flatMap { GroupChatRules.trimmed($0).isEmpty ? nil : $0 }
            enqueueGroupChatBubble(teamID: teamID, sender: sender, added: added ?? 1, lastID: lastID, now: now,
                                   calledMe: calledMe, calledBy: last.mentionsMe?.value == true ? sender : nil)
        }
    }

    /// 새 글이 있는 방의 '늘어난 글 수'(①). nil = 알릴 것이 없다.
    nonisolated static func groupChatBubbleAdded(fresh: Int, base: GroupChatBubbleBase, lastIsMine: Bool) -> Int? {
        // 다 읽었다(다른 기기) — 남은 새 글이 없다.
        guard fresh > 0 else { return nil }
        // 커서가 그대로면 늘어난 만큼이 새 글이다(커서가 다른 곳에서 함께 옮겨졌으면 덜 센다 — 부풀리지 않는다).
        if fresh > base.unread { return fresh - base.unread }
        // 숫자는 안 늘었는데 마지막 글이 바뀌었다(폰에서 읽어 커서가 옮겨졌다 · 가린 글이 빠졌다). 기준 글을 모르거나 마지막 글이
        // 내 글이면 남의 새 글이 있다고 말할 수 없다. 남의 글이면 그 글은 셈한 자리 뒤 · 커서 뒤(안 읽은 수가 0 이 아니다)라 새 글이다 —
        // 몇 개인지는 모르니 1(수를 띄우지 않는다).
        guard base.lastMessageID != nil, !lastIsMine else { return nil }
        return 1
    }

    /// 나를 부른 안 읽은 글이 늘었는가(⑥). 기준 글을 모르는 첫 기준(`team_mine` 숫자 — 부른 수가 없다)에서는 마지막 글이 나를
    /// 부른 글일 때만 — 앱을 켜기 전에 쌓인 옛 부름을 새 부름으로 알리지 않는다.
    nonisolated static func groupChatMentionAdded(mentions: Int, base: GroupChatBubbleBase, lastCallsMe: Bool) -> Bool {
        guard mentions > base.mentionsUnread else { return false }
        return base.lastMessageID != nil || lastCallsMe
    }

    /// 마지막 글이 내 글인가 — 서버 `last.mine`(G10)이 정본이다. 칸이 없는 옛 서버만 이 맥이 보낸 글 id, 또는 보낸 사람 이름이
    /// 내 별명인 글로 가른다(다른 기기에서 쓴 내 글 — 임시 길).
    func isMyGroupChatLast(_ last: GroupChatLastMessage) -> Bool {
        if let mine = last.mine { return mine }
        if let id = last.messageId, groupChat.sentMessageIDs.contains(id) { return true }
        let me = GroupChatRules.trimmed(displayName)
        guard !me.isEmpty, let name = last.fromDisplayName else { return false }
        return GroupChatRules.trimmed(name) == me
    }

    /// 이 맥에서 그 방을 마지막 글까지 읽었다(방 첫 쪽 · 읽음 커서) — 말풍선 기준을 그 글 · 0 으로(그 뒤 글은 정확히 센다).
    func noteGroupChatReadForBubbles(teamID: String, upTo newest: Int64) {
        let known = groupChat.bubbleBase[teamID]?.lastMessageID ?? newest
        groupChat.bubbleBase[teamID] = GroupChatBubbleBase(lastMessageID: max(known, newest), unread: 0)
    }

    /// 큐에 넣는다 — 아직 안 뜬 같은 방 말풍선이 있으면 그 장에 묶는다(③).
    func enqueueGroupChatBubble(teamID: String, sender: String?, added: Int, lastID: Int64, now: Date,
                                calledMe: Bool = false, calledBy: String? = nil) {
        let name = myGroups.first { $0.teamId == teamID }?.name ?? ""
        var queue = groupChat.bubbles
        if let index = queue.firstIndex(where: { $0.teamID == teamID }) {
            queue[index].count += max(1, added)
            queue[index].senderName = sender
            queue[index].lastMessageID = max(queue[index].lastMessageID, lastID)
            queue[index].arrivedAt = now
            queue[index].groupName = name
            // 나를 부른 글이 한 번이라도 들면 그 장은 부름 말풍선이다(뒤에 온 보통 글이 덮지 않는다).
            if calledMe {
                queue[index].callsMe = true
                queue[index].calledBy = calledBy
            }
        } else {
            groupChat.bubbleSerial += 1
            let quietUntil = groupChat.bubbleShownAt[teamID].map { $0.addingTimeInterval(GroupChatBubbleRules.roomQuiet) } ?? now
            queue.append(GroupChatBubble(
                id: groupChat.bubbleSerial, teamID: teamID, groupName: name, senderName: sender, count: max(1, added),
                lastMessageID: lastID, arrivedAt: now, notBefore: max(now, quietUntil), callsMe: calledMe, calledBy: calledBy
            ))
            if queue.count > GroupChatBubbleRules.queueLimit { queue.removeFirst(queue.count - GroupChatBubbleRules.queueLimit) }
        }
        groupChat.bubbles = queue
    }

    /// 지금 띄울 말풍선(없으면 nil). 기다리는 사이 끈 방 · 연 방 · 문 닫힘 · 조용한 시간 · 5분 지난 것은 여기서 버린다(알리지 않는다).
    func nextGroupChatBubble(now: Date = Date()) -> GroupChatBubble? {
        let kept = groupChat.bubbles.filter {
            now.timeIntervalSince($0.arrivedAt) <= GroupChatBubbleRules.freshness
                && ($0.callsMe ? groupChatMentionBubbleAllowed(teamID: $0.teamID)
                    : groupChatBubbleAllowed(teamID: $0.teamID) && !groupChatBubbleServerSilenced(teamID: $0.teamID))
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
