import Foundation
import Testing
@testable import check
@testable import CheckCore

// 서버 G10(계약 판 1 §13-7 2026-11-26 줄 · server-drafts/notes/g10-notes.md '앱이 쓰는 법') — 맥이 새 칸을 쓰는가.
//  · `team_chat_unread`: 봉투 `quiet_hours` · 줄 `muted` → 말풍선만 막는다(읽기는 막지 않는다 — 끝난 것을 다음 읽기로 안다).
//    `last.mine` → 내 글 판정의 정본(별명 비교 임시 길은 칸이 없는 옛 서버만).
//  · `invalid_photo` + `reason`(+ `retry_after_seconds`) → 사유별 처리(한도 'N분 뒤에' · 파일 없음 같은 이름 · 나머지 새 이름).
//  · 옛 서버(G05 — 칸 없음)는 지금과 같다(디코드 nil · 거짓).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias P = GroupChatPhotoFixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum G10 {
    static func item(_ team: String, unread: Int, last: Int64, from: String = "민지", mine: Bool? = nil, muted: Bool? = nil,
                     at: Date = Date()) -> String {
        let mineJSON = mine.map { #","from_user_id":"\#($0 ? F.me : F.haneul)","mine":\#($0)"# } ?? ""
        let mutedJSON = muted.map { #","muted":\#($0)"# } ?? ""
        return #"{"team_id":"\#(team)","unread":\#(unread)\#(mutedJSON),"last":{"message_id":\#(last),"from_display_name":"\#(from)","preview":"안녕하세요","created_at":"\#(F.iso(at))"\#(mineJSON)}}"#
    }

    static func unread(_ items: [String], quiet: Bool? = nil) -> Reply {
        let quietJSON = quiet.map { #","quiet_hours":\#($0)"# } ?? ""
        return Reply(body: #"{"status":"ok","items":[\#(items.joined(separator: ","))]\#(quietJSON)}"#)
    }

    static let refused = Reply(status: 403, body: #"{"statusCode":"403","error":"Unauthorized","message":"new row violates row-level security policy"}"#)
}

@MainActor
private func g10BubbleStore(_ host: String, function: String = #function,
                            handler: @escaping GroupStoreStubProtocol.Handler) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: G2.boot(), function: function, handler: handler)
    groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
    store.isMenuPresented = false
    store.groupChat.signalCoalesceSeconds = 0.03
    store.groupChat.closedSignalCoalesceSeconds = 0.05
    store.groupChat.closedFetchMinIntervalSeconds = 0.05
    return store
}

@MainActor
private func g10Settle(_ store: WorkTimerStore) async {
    try? await Task.sleep(for: .milliseconds(120))
    for _ in 0..<100 where store.groupChat.signalTask != nil || store.groupChat.unreadFetching {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

private func g10UnreadCalls(_ host: String) -> Int {
    GroupStoreStubProtocol.rpcs(host: host).filter { $0 == "team_chat_unread" }.count
}

@Suite(.serialized)
@MainActor
struct GroupChatG10Tests {
    @Test("디코드 — G10 칸(quiet_hours · muted · last.from_user_id · last.mine · reason · retry_after_seconds)을 읽고, 옛 모양은 nil")
    func decodesNewAndOldShapes() {
        let new = F.decode(GroupChatUnreadList.self, #"{"status":"ok","quiet_hours":true,"items":[\#(G10.item(F.teamA, unread: 2, last: 9, mine: true, muted: true))]}"#)
        #expect(new.quietHours == true)
        #expect(new.items?.first?.muted == true)
        #expect(new.items?.first?.last?.mine == true && new.items?.first?.last?.fromUserId == F.me)
        let old = F.decode(GroupChatUnreadList.self, #"{"status":"ok","items":[{"team_id":"\#(F.teamA)","unread":1,"last":{"message_id":3,"from_display_name":"민지","preview":"사진","created_at":"2026-11-26T03:10:00+00:00"}}]}"#)
        #expect(old.quietHours == nil && old.items?.first?.muted == nil && old.items?.first?.last?.mine == nil && old.items?.first?.last?.fromUserId == nil)
        // 탈퇴한 사람 글 — from_user_id null.
        let gone = F.decode(GroupChatLastMessage.self, #"{"message_id":4,"from_display_name":"탈퇴한 사용자","from_user_id":null,"mine":false}"#)
        #expect(gone.fromUserId == nil && gone.mine == false)

        let limited = F.decode(GroupChatSendResponse.self, #"{"status":"invalid_photo","reason":"rate_limited","retry_after_seconds":125}"#)
        #expect(limited.status == .invalidPhoto && limited.photoRefusal == .rateLimited(retryAfterSeconds: 125))
        for (word, refusal) in [("bad_path", GroupChatPhotoRefusal.badPath), ("bad_size", .badSize), ("missing", .missing), ("used", .used),
                                ("new_thing", .other("new_thing"))] {
            #expect(F.decode(GroupChatSendResponse.self, #"{"status":"invalid_photo","reason":"\#(word)"}"#).photoRefusal == refusal, "\(word)")
        }
        #expect(F.decode(GroupChatSendResponse.self, #"{"status":"invalid_photo"}"#).photoRefusal == nil, "옛 서버(칸 없음)를 사유로 읽었다")
        // 남은 초가 없거나 0 이하면 1분(서버는 ≥ 1 을 준다 — 지키지 않아도 0분이 되지 않게).
        #expect(GroupChatPhotoRefusal(reason: "rate_limited", retryAfterSeconds: nil) == .rateLimited(retryAfterSeconds: 60))
        #expect(GroupChatPhotoRefusal(reason: "rate_limited", retryAfterSeconds: 0) == .rateLimited(retryAfterSeconds: 1))
    }

    @Test("한도 문구 — 남은 초를 분으로 올린다(1초 → 1분 · 60초 → 1분 · 61초 → 2분 · 3600초 → 60분)")
    func rateLimitedCopy() {
        #expect(GroupChatPhotoText.rateLimited(retryAfterSeconds: 1) == "한 시간에 보낼 수 있는 사진을 다 보냈어요 · 1분 뒤에 다시 보내 주세요")
        #expect(GroupChatPhotoText.rateLimited(retryAfterSeconds: 60).contains("1분 뒤에"))
        #expect(GroupChatPhotoText.rateLimited(retryAfterSeconds: 61).contains("2분 뒤에"))
        #expect(GroupChatPhotoText.rateLimited(retryAfterSeconds: 3_600).contains("60분 뒤에"))
        #expect(GroupChatPhotoText.rateLimited(retryAfterSeconds: 0).contains("1분 뒤에"))
    }

    @Test("조용한 시간(quiet_hours) — 닫힌 팝오버도 읽기는 그대로(끝난 것을 안다) · 그동안 말풍선 0 · 기다리던 장도 버림 · 끝나면 그 뒤 글만")
    func quietHoursSilenceBubblesOnly() async {
        let host = "g10-quiet"
        let store = g10BubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            switch index {
            case 0: return G10.unread([G10.item(F.teamA, unread: 1, last: 701, from: "민지")], quiet: true)
            case 1: return G10.unread([G10.item(F.teamA, unread: 3, last: 703, from: "준호")], quiet: true)
            default: return G10.unread([G10.item(F.teamA, unread: 4, last: 704, from: "하늘")], quiet: false)
            }
        }
        defer { groupScreenStopLoops(store) }
        store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 700, unread: 0)
        // 기다리던 장이 있는 채로 조용한 시간이 시작된다.
        store.enqueueGroupChatBubble(teamID: F.teamA, sender: "도윤", added: 1, lastID: 700, now: Date())
        store.handleTeamChatSignal()
        await g10Settle(store)
        #expect(g10UnreadCalls(host) == 1)
        #expect(store.groupChat.serverQuietHours)
        #expect(store.wantsGroupChatBubbleFetch, "조용한 시간이 읽기까지 막았다 — 끝난 것을 알 길이 없다")
        #expect(store.nextGroupChatBubble() == nil && store.groupChat.bubbles.isEmpty, "조용한 시간에 말풍선을 띄웠다: \(store.groupChat.bubbles)")
        store.handleTeamChatSignal()
        await g10Settle(store)
        #expect(g10UnreadCalls(host) == 2 && store.groupChat.bubbles.isEmpty)
        #expect(store.groupChat.unread[F.teamA] == 3, "조용한 시간이 배지 숫자까지 막았다")
        // 끝났다 — 그 뒤 글 하나만(조용한 시간 동안의 글을 몰아서 말하지 않는다).
        store.handleTeamChatSignal()
        await g10Settle(store)
        #expect(!store.groupChat.serverQuietHours)
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "하늘",
                "조용한 시간이 끝난 뒤 말풍선이 틀렸다: \(store.groupChat.bubbles)")
        // 로그아웃 — 앞 계정의 조용한 시간을 다음 사람에게 남기지 않는다.
        store.groupChat.serverQuietHours = true
        store.groupChat.serverMutedTeamIDs = [F.teamA]
        store.groupChat.reset()
        #expect(!store.groupChat.serverQuietHours && store.groupChat.serverMutedTeamIDs.isEmpty)
    }

    @Test("방 알림 끔(줄 muted — 폰에서 끈 것) — 내 그룹 설정이 켜져 있어도 그 방 말풍선 0 · 다른 방은 뜸 · 다시 켜면 그 뒤 글부터")
    func serverMutedRoomStaysQuiet() async {
        let host = "g10-muted"
        let store = g10BubbleStore(host) { call, index in
            guard call.rpc == "team_chat_unread" else { return nil }
            return index == 0
                ? G10.unread([G10.item(F.teamA, unread: 2, last: 802, muted: true)], quiet: false)
                : G10.unread([G10.item(F.teamA, unread: 3, last: 803, from: "준호", muted: false)], quiet: false)
        }
        defer { groupScreenStopLoops(store) }
        store.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 800, unread: 0)
        #expect(store.groupChatBubbleAllowed(teamID: F.teamA), "시험 바탕: 내 그룹 설정은 켜져 있어야 한다")
        store.handleTeamChatSignal()
        await g10Settle(store)
        #expect(store.groupChat.serverMutedTeamIDs == [F.teamA])
        #expect(store.groupChat.bubbles.isEmpty, "서버가 끈 방에 말풍선을 세웠다")
        #expect(store.wantsGroupChatBubbleFetch, "서버 끔이 읽기까지 막았다 — 다시 켠 것을 알 길이 없다")
        store.handleTeamChatSignal()
        await g10Settle(store)
        #expect(store.groupChat.serverMutedTeamIDs.isEmpty)
        #expect(store.groupChat.bubbles.map(\.count) == [1] && store.groupChat.bubbles.first?.senderName == "준호")
    }

    @Test("안 읽은 목록 — message_id 없는 last 는 '마지막 글 없음'(빠짐 · null) · 있으면 그대로 · 다른 칸은 그대로(안드로이드 판 10 과 같은 판정)")
    func unreadLastNeedsMessageID() {
        let kept = F.decode(GroupChatUnreadItem.self, #"{"team_id":"t1","unread":2,"last":{"message_id":7,"from_display_name":"민지","preview":"안녕"},"muted":true}"#)
        #expect(kept.teamId == "t1" && kept.unread == 2 && kept.muted == true)
        #expect(kept.last?.messageId == 7 && kept.last?.preview == "안녕")
        let missing = F.decode(GroupChatUnreadItem.self, #"{"team_id":"t1","unread":2,"last":{"from_display_name":"민지","preview":"안녕"}}"#)
        #expect(missing.last == nil && missing.unread == 2, "id 없는 last 를 남겼다")
        let null = F.decode(GroupChatUnreadItem.self, #"{"team_id":"t1","unread":0,"last":{"message_id":null,"preview":"사진"}}"#)
        #expect(null.last == nil)
        let none = F.decode(GroupChatUnreadItem.self, #"{"team_id":"t1","last":null}"#)
        #expect(none.last == nil && none.unread == nil && none.muted == nil)
    }

    @Test("내 글 판정 — last.mine 이 정본(이름이 내 별명이어도 mine=false 면 남의 글 · 이름이 달라도 mine=true 면 내 글) · 칸이 없으면 옛 길")
    func serverMineWins() {
        let store = groupScreenStore("g10-mine", bootstrap: G2.boot())
        defer { groupScreenStopLoops(store) }
        store.displayName = "예성"
        func last(_ json: String) -> GroupChatLastMessage { F.decode(GroupChatLastMessage.self, json) }
        // 같은 별명의 다른 사람 — 옛 길은 내 글로 잘못 봤다.
        #expect(!store.isMyGroupChatLast(last(#"{"message_id":11,"from_display_name":"예성","mine":false}"#)))
        // 폰에서 바꾼 내 새 별명(이 맥은 아직 옛 별명) — 옛 길은 남의 글로 잘못 봤다.
        #expect(store.isMyGroupChatLast(last(#"{"message_id":12,"from_display_name":"새 별명","mine":true}"#)))
        // 칸이 없는 옛 서버 — 이 맥이 보낸 id · 별명(임시 길) 그대로.
        #expect(store.isMyGroupChatLast(last(#"{"message_id":13,"from_display_name":" 예성 "}"#)))
        store.groupChat.sentMessageIDs.insert(14)
        #expect(store.isMyGroupChatLast(last(#"{"message_id":14,"from_display_name":"다른 이름"}"#)))
        #expect(!store.isMyGroupChatLast(last(#"{"message_id":15,"from_display_name":"민지"}"#)))

        // 말풍선까지: 마지막 글이 mine=true 면 이름 없이 '새 글'.
        let bubbles = groupScreenStore("g10-mine-bubble", bootstrap: G2.boot())
        defer { groupScreenStopLoops(bubbles) }
        groupScreenSeed(bubbles, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        bubbles.displayName = "예성"
        bubbles.isMenuPresented = false
        bubbles.groupChat.bubbleBase[F.teamA] = GroupChatBubbleBase(lastMessageID: 900, unread: 0)
        bubbles.noteGroupChatUnreadForBubbles([F.decode(GroupChatUnreadItem.self, G10.item(F.teamA, unread: 1, last: 902, from: "새 별명", mine: true))],
                                              fromSignal: true, now: Date())
        #expect(bubbles.groupChat.bubbles.first?.senderName == nil, "다른 기기에서 쓴 내 글에 이름을 붙였다: \(bubbles.groupChat.bubbles)")
        bubbles.groupChat.bubbles = []
        bubbles.noteGroupChatUnreadForBubbles([F.decode(GroupChatUnreadItem.self, G10.item(F.teamA, unread: 2, last: 903, from: "예성", mine: false))],
                                              fromSignal: true, now: Date())
        #expect(bubbles.groupChat.bubbles.first?.senderName == "예성", "같은 별명의 다른 사람 글을 내 글로 봤다: \(bubbles.groupChat.bubbles)")
    }

    @Test("사진 거절 사유 — 한도는 'N분 뒤에'(이름 그대로) · 올린 뒤 파일 없음은 같은 이름으로 다시 올림 · 경로 · 크기 · 이미 붙은 사진은 새 이름")
    func photoRefusalReasons() async throws {
        // ① 올리기 403 → RPC rate_limited 125초 → '3분 뒤에' · 이름 그대로 · 다음 [보내기]는 같은 이름으로 올린다.
        do {
            let host = "g10-photo-limit"
            let store = groupChatPhotoStore(host) { call, index in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return index == 0 ? G10.refused : P.uploaded }
                switch call.rpc {
                case "team_chat_send_photo":
                    return index == 0 ? Reply(body: #"{"status":"invalid_photo","reason":"rate_limited","retry_after_seconds":125}"#) : P.sent(311)
                case "team_chat_page": return Reply(body: G2.page([]))
                default: return nil
                }
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == "한 시간에 보낼 수 있는 사진을 다 보냈어요 · 3분 뒤에 다시 보내 주세요")
            #expect(store.groupChat.photoDraft?.id == draft.id && store.groupChat.photoDraft?.uploaded == false, "한도인데 이름을 바꿨다")
            #expect(await store.sendGroupChatPhotoDraft())
            #expect(GroupStoreStubProtocol.calls(host: host).filter { $0.path.hasPrefix("/storage/v1/") }.map(\.path)
                    == [P.uploadPath(draft.id), P.uploadPath(draft.id)])
        }
        // ② 올렸는데 서버가 파일 없음(missing) — 같은 이름으로 다시 올리게(올림 표시를 지운다) · '다시 보내 주세요'.
        do {
            let host = "g10-photo-missing"
            let store = groupChatPhotoStore(host) { call, index in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return P.uploaded }
                switch call.rpc {
                case "team_chat_send_photo": return index == 0 ? Reply(body: #"{"status":"invalid_photo","reason":"missing"}"#) : P.sent(312)
                case "team_chat_page": return Reply(body: G2.page([]))
                default: return nil
                }
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == MessagePhotoText.invalidPhotoNotice)
            #expect(store.groupChat.photoDraft?.id == draft.id && store.groupChat.photoDraft?.uploaded == false, "파일이 없는데 올림 표시를 남겼다")
            #expect(await store.sendGroupChatPhotoDraft())
            #expect(GroupStoreStubProtocol.calls(host: host).filter { $0.path.hasPrefix("/storage/v1/") }.map(\.path)
                    == [P.uploadPath(draft.id), P.uploadPath(draft.id)])
        }
        // ③ 올리기 403 뒤 파일 없음(한도 아님 — 까닭을 모른다) — '잠시 뒤에'(지금과 같다) · 이름 그대로.
        do {
            let host = "g10-photo-missing-refused"
            let store = groupChatPhotoStore(host) { call, _ in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return G10.refused }
                return call.rpc == "team_chat_send_photo" ? Reply(body: #"{"status":"invalid_photo","reason":"missing"}"#) : nil
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == GroupChatCopy.photoUploadRefused)
            #expect(store.groupChat.photoDraft?.id == draft.id)
        }
        // ④ 경로 · 크기 · 이미 붙은 사진 · 모르는 사유 — 같은 사진 · 새 이름.
        for reason in ["bad_path", "bad_size", "used", "new_thing"] {
            let host = "g10-photo-\(reason)"
            let store = groupChatPhotoStore(host) { call, _ in
                if call.path.hasPrefix("/storage/v1/object/team-chat-photos/") { return P.uploaded }
                return call.rpc == "team_chat_send_photo" ? Reply(body: #"{"status":"invalid_photo","reason":"\#(reason)"}"#) : nil
            }
            defer { groupScreenStopLoops(store) }
            let draft = try P.draft()
            store.groupChat.photoDraft = draft
            #expect(await store.sendGroupChatPhotoDraft() == false)
            #expect(store.groupChat.notice == MessagePhotoText.invalidPhotoNotice, "\(reason)")
            let renewed = try #require(store.groupChat.photoDraft)
            #expect(renewed.id != draft.id && renewed.encoded == draft.encoded && !renewed.uploaded, "\(reason): 새 이름으로 안 바꿨다")
        }
    }
}
