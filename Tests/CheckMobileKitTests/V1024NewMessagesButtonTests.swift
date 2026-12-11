import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · '새 글 N개 ↓'〕 안드로이드 판 13(85ba2c81 · `.claude/chat-asks-1206/android-new-messages-done.md`)과 같은 동작 · 같은 글자.
/// 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게". 1:1 과 그룹 대화방이 같은 `MessagesScrollFollow` 를 쓴다.
@MainActor
@Suite("1.0.24 — 새 글 N개 ↓")
struct V1024NewMessagesButtonTests {
    typealias Follow = MessagesScrollFollow
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("글자: 0 → '새 글 ↓' · 1~99 → '새 글 N개 ↓' · 100 넘음 → 99+ · 읽어 주기 '…로 이동' (안드로이드 표 그대로)")
    func wording() {
        #expect(Follow.newMessageButtonTitle(0) == "새 글 ↓" && Follow.newMessageButtonAccessibility(0) == "새 글로 이동")
        #expect(Follow.newMessageButtonTitle(1) == "새 글 1개 ↓" && Follow.newMessageButtonAccessibility(1) == "새 글 1개로 이동")
        #expect(Follow.newMessageButtonTitle(99) == "새 글 99개 ↓")
        #expect(Follow.newMessageButtonTitle(100) == "새 글 99+개 ↓" && Follow.newMessageButtonAccessibility(250) == "새 글 99+개로 이동")
    }

    @Test("맨 밑에서 새 글이 셋 한꺼번에 와도 따라간다 — 측정이 먼저 오든(내용이 자람) 끝 바뀜이 먼저 오든")
    func followsManyAtOnceAtBottom() {
        var measureFirst = Follow()
        measureFirst.measured(contentHeight: 1000, distanceToBottom: 0)
        measureFirst.measured(contentHeight: 1300, distanceToBottom: 300)
        let followedAfterMeasure = measureFirst.lastItemChanged(isMine: false, arrived: 3)
        #expect(followedAfterMeasure, "맨 밑에서 보던 중인데 셋이 한꺼번에 오자 못 따라갔다")
        #expect(!measureFirst.showsNewMessageButton && measureFirst.unseenCount == 0)

        var changeFirst = Follow()
        changeFirst.measured(contentHeight: 1000, distanceToBottom: 0)
        let followedFirst = changeFirst.lastItemChanged(isMine: false, arrived: 3)
        #expect(followedFirst)
        changeFirst.measured(contentHeight: 1300, distanceToBottom: 300)
        #expect(changeFirst.isNearBottom, "자라서 멀어진 측정을 '올림'으로 읽었다")
    }

    @Test("올려 읽는 중: 자리 그대로 · 단추 · 2개 → 3개 · 바닥에 닿거나 누르면 단추가 사라지고 0 · 내 글이 섞이면 맨 밑")
    func readingUpKeepsPlace() {
        var follow = Follow()
        follow.measured(contentHeight: 2000, distanceToBottom: 0)
        follow.measured(contentHeight: 2000, distanceToBottom: 900)
        #expect(!follow.isNearBottom)
        let pulledDown = follow.lastItemChanged(isMine: false, arrived: 2)
        #expect(!pulledDown, "읽는 중인데 끌려 내려갔다")
        #expect(follow.showsNewMessageButton && follow.unseenCount == 2)
        let pulledAgain = follow.lastItemChanged(isMine: false, arrived: 1)
        #expect(!pulledAgain)
        #expect(follow.unseenCount == 3)
        follow.jumpedToBottom()
        #expect(!follow.showsNewMessageButton && follow.unseenCount == 0)

        follow.measured(contentHeight: 2100, distanceToBottom: 900)
        follow.measured(contentHeight: 2100, distanceToBottom: 950)
        _ = follow.lastItemChanged(isMine: false, arrived: 1)
        follow.measured(contentHeight: 2100, distanceToBottom: 10)
        #expect(!follow.showsNewMessageButton && follow.unseenCount == 0, "스스로 바닥에 닿았는데 단추가 남았다")

        follow.measured(contentHeight: 2100, distanceToBottom: 900)
        let followedMine = follow.lastItemChanged(isMine: true, arrived: 1)
        #expect(followedMine, "내 글이 섞였는데 맨 밑으로 안 갔다")
    }

    // MARK: 1:1 — 직전 마지막 줄 뒤

    private static func bubble(_ id: String, mine: Bool) -> MessagesConversationItem {
        .bubble(MessagesBubbleLine(entry: MessageHistoryEntry(id: id, peerUserID: "p", peerName: "P", peerAvatarURL: nil, body: id,
                                                              createdAt: now, isMine: mine, readByPeer: nil, isUnread: nil),
                                   clockText: "", showsTime: true, startsGroup: false, showsUnreadOne: false))
    }

    @Test("1:1 셈: 직전 마지막 줄 뒤의 남의 말풍선만(날짜 줄 · 보내는 중 안 셈) · 하나라도 내 것이면 anyMine · 옛 끝이 없으면 끝 줄 하나")
    func oneToOneArrival() {
        let old: [MessagesConversationItem] = [Self.bubble("a", mine: false), Self.bubble("b", mine: true)]
        let three = old + [.day(key: "d2", label: "내일"), Self.bubble("c", mine: false), Self.bubble("d", mine: false), Self.bubble("e", mine: false)]
        #expect(Follow.arrival(three, after: "b") == MessagesArrival(count: 3, anyMine: false))
        let mixed = old + [Self.bubble("c", mine: true), Self.bubble("d", mine: false)]
        #expect(Follow.arrival(mixed, after: "b") == MessagesArrival(count: 1, anyMine: true), "마지막 줄만 보면 내 글을 놓친다")
        let pending = old + [.pending(MessagesPendingOutgoing(id: "x", peerUserID: "p", body: "hi", createdAt: Self.now, state: .sending))]
        #expect(Follow.arrival(pending, after: "b") == MessagesArrival(count: 0, anyMine: true))
        #expect(Follow.arrival([Self.bubble("z", mine: false)], after: "gone") == MessagesArrival(count: 1, anyMine: false))
    }

    // MARK: 그룹 — 본 가장 큰 서버 글 id

    private static func message(_ id: Int64, mine: Bool = false, pending: Bool = false) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: mine, senderName: mine ? nil : "다나", kind: .text("\(id)"), sentAt: now, isPending: pending,
                              senderID: mine ? "me" : "u-dana")
    }

    @Test("그룹 셈: 처음 · 틈이면 맨 밑에서 다시 · 본 것보다 큰 id 의 남의 글 수 · 차단으로 끝이 걸러지거나 되살아나도 새 글 아님 · 내가 보내는 중이면 맨 밑")
    func groupArrival() {
        let base = [Self.message(10), Self.message(11, mine: true), Self.message(12)]
        #expect(GroupsRules.chatArrival(base, seenMaxID: nil, lastChanged: true).jumps)

        let three = base + [Self.message(13), Self.message(14), Self.message(15)]
        let r = GroupsRules.chatArrival(three, seenMaxID: 12, lastChanged: true)
        #expect(!r.jumps && r.arrival == MessagesArrival(count: 3, anyMine: false) && r.seenMaxID == 15)

        let filtered = Array(base.dropLast())
        let f = GroupsRules.chatArrival(filtered, seenMaxID: 12, lastChanged: true)
        #expect(!f.jumps && f.arrival == MessagesArrival(count: 0, anyMine: false) && f.seenMaxID == 12, "차단으로 걸러진 끝을 새 글로 셌다")
        #expect(GroupsRules.chatArrival(base, seenMaxID: 12, lastChanged: true).arrival == MessagesArrival(count: 0, anyMine: false),
                "되살아난 끝을 새 글로 셌다")

        let sending = base + [Self.message(-1, mine: true, pending: true)]
        #expect(GroupsRules.chatArrival(sending, seenMaxID: 12, lastChanged: true).arrival.anyMine, "내가 보낸 글에 맨 밑으로 안 간다")
        let echoed = base + [Self.message(13, mine: true), Self.message(14)]
        #expect(GroupsRules.chatArrival(echoed, seenMaxID: 12, lastChanged: true).arrival == MessagesArrival(count: 1, anyMine: true))

        let gap = [Self.message(40), Self.message(41)]
        #expect(GroupsRules.chatArrival(gap, seenMaxID: 12, lastChanged: true).jumps, "틈을 새 글 둘로 셌다")
        #expect(GroupChatTail(sending) != GroupChatTail(Array(base.prefix(2)) + [Self.message(-1, mine: true, pending: true)]),
                "보내는 중인 끝 앞에 남의 글이 붙어도 열쇠가 그대로다")
        #expect(GroupChatTail([Self.message(3), Self.message(4)] + base) == GroupChatTail(base), "앞 글이 위에 붙었는데 끝이 바뀐 것으로 읽는다")
    }

    @Test("배선: 1:1 · 그룹이 같은 단추(ChatNewMessagesButton · unseenCount)와 셈을 쓰고 그룹은 끝마다 강제로 내리지 않는다 — 주석을 걷고 본다")
    func wiring() throws {
        let one = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(one.contains("letarrival=MessagesScrollFollow.arrival(items,after:oldLast)iffollow.lastItemChanged(isMine:arrival.anyMine,arrived:arrival.count)"))
        #expect(one.contains("ChatNewMessagesButton(count:follow.unseenCount)") && !one.contains("새메시지로이동"))
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(group.contains(".onChange(of:GroupChatTail(messages)){old,newinletresult=GroupsRules.chatArrival(messages,seenMaxID:seenMaxID,lastChanged:old.lastID!=new.lastID)"))
        #expect(group.contains("follow.lastItemChanged(isMine:result.arrival.anyMine,arrived:result.arrival.count)"))
        #expect(group.contains("ChatNewMessagesButton(count:follow.unseenCount)"))
        #expect(!group.contains(".onChange(of:messages.last?.id){iflet last=messages.last{withAnimation{proxy.scrollTo(last.id,anchor:.bottom)}}}".filter { !$0.isWhitespace }),
                "그룹 방이 새 글마다 강제로 맨 밑으로 내린다")
        #expect(group.contains("follow.measured(contentHeight:new.contentHeight,distanceToBottom:new.distanceToBottom,viewportChanged:viewportChanged)"))
    }
}
