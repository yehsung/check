import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔A46 · 맥 0.4.6 · 12-08〕 그룹장 · 부그룹장 대화방 글 가리기 — 아이폰 1.0.24(인계 HANDOFF-A46-ios-1206.md)와 같은 글자 · 규칙.
//  · 문: 이번 실행이 받은 부트의 `team_chat_hide` ∧ 그룹 모드. 저장해 둔 부트만으로는 안 선다. 404 · not_enabled 면 이번 로그인 동안 닫힌다.
//  · 사람: 그룹장 · 부그룹장 ∧ 운영자 관리 그룹 아님. 부그룹장은 그룹장 글을 못 가린다(현황으로 아는 때만). 서버에 닿은 · 안 가린 글만.
//  · [다시 보이기]: 그룹장이 가린 자리표(`hidden_kind:'leader'`)에만.
//  · 실시간 `team_chat_update`: drain(take_pokes)으로 새지 않고, 0.5초 묶어 안 읽은 수 + 열린 방 받아 둔 글 `team_chat_items` 한 번.
// 창은 띄우지 않는다(스토어 · 순수 판정 · 창 없는 NSTextView 메뉴만).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum A46 {
    static func boot(hide: Bool = true, mode: String = "group") -> AppBootstrap {
        F.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"release":null,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"team_chat_hide":\#(hide)},"me":{},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    /// 글 하나(가린 글이면 본문 없이 · 가린 이 칸).
    static func message(_ id: Int, from: String, name: String, body: String? = "안녕", hidden: Bool = false, kind: String? = nil) -> String {
        var json = G2.message(id, from: from, name: name, body: hidden ? nil : body, hidden: hidden)
        if let kind { json = String(json.dropLast()) + #","hidden_kind":"\#(kind)"}"# }
        return json
    }

    static func decoded(_ json: String) -> GroupChatMessage { F.decode(GroupChatMessage.self, json) }

    static func board(myRole: String, minjiRole: String) -> String {
        F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: myRole, now: Date(), members: [
            F.boardMember(F.me, "예성", role: myRole),
            F.boardMember(F.minji, "민지", role: minjiRole),
            F.boardMember(F.junho, "준호", role: "member"),
        ])
    }

    static func hideReply(_ status: String, hidden: Bool? = nil, kind: String? = nil) -> Reply {
        var fields = [#""status":"\#(status)""#]
        if let hidden { fields.append(#""hidden":\#(hidden)"#) }
        if let kind { fields.append(#""hidden_kind":"\#(kind)""#) }
        return Reply(body: "{\(fields.joined(separator: ","))}")
    }

    static func items(_ items: [String]) -> Reply { Reply(body: #"{"status":"ok","items":[\#(items.joined(separator: ","))],"max_ids":100}"#) }
}

/// 대화방이 열린 그룹 스토어(팝오버 열림 · 방 화면). 방 글은 바로 넣는다(요청 없음).
@MainActor
private func hideStore(_ host: String, role: String = "owner", minjiRole: String = "member", admin: Bool = false,
                       bootstrap: AppBootstrap? = A46.boot(), messages: [String] = [], function: String = #function,
                       handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
    groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: role, admin: admin)]),
                    board: A46.board(myRole: role, minjiRole: minjiRole))
    store.isMenuPresented = true
    store.isGroupPanelVisible = true
    store.groupState.panelPage = .chat
    store.groupChat.teamID = F.teamA
    store.groupChat.messages = messages.map(A46.decoded).sorted { $0.messageId < $1.messageId }
    store.groupChat.loaded = true
    store.groupChat.updateCoalesceSeconds = 0.05
    store.groupChat.signalCoalesceSeconds = 0.03
    return store
}

@MainActor
private func message(_ store: WorkTimerStore, _ id: Int64) -> GroupChatMessage? {
    store.groupChat.messages.first { $0.messageId == id }
}

private func rpcCount(_ host: String, _ name: String) -> Int {
    GroupStoreStubProtocol.rpcs(host: host).filter { $0 == name }.count
}

private func rpcBodies(_ host: String, _ name: String) -> [String] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == name }.map(\.body)
}

@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

private func a46Subscribed() -> RealtimeLink {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var link = RealtimeLink(transportAvailable: true)
    _ = link.apply(.signedIn(accessToken: "tok"), now: t0, jitter: { $0 })
    _ = link.apply(.transport(.joined), now: t0, jitter: { $0 })
    return link
}

@Suite("A46 맥 — 그룹장 글 가리기", .serialized)
@MainActor
struct A46GroupChatHideMacTests {

    // MARK: 순수 판정

    @Test("글자 — 세 기기 같은 글(아이폰 1.0.24 인계 2절)")
    func copyMatchesPhone() {
        #expect(GroupChatHideCopy.hiddenByLeader == "그룹장이 가린 글이에요")
        #expect(GroupChatHideCopy.hideAction == "가리기" && GroupChatHideCopy.unhideAction == "다시 보이기")
        #expect(GroupChatHideCopy.hideConfirmTitle == "이 글을 가릴까요?")
        #expect(GroupChatHideCopy.hideConfirmBody
                == "그룹원 모두에게 ‘그룹장이 가린 글이에요’로 보여요. 그룹장 · 부그룹장은 다시 보이게 할 수 있어요.")
        #expect(GroupChatHideCopy.unhideConfirmTitle == "이 글을 다시 보이게 할까요?")
        #expect(GroupChatHideCopy.unhideConfirmBody == "그룹원 모두에게 원래 글이 다시 보여요.")
        #expect(GroupChatHideCopy.hidden == "글을 가렸어요" && GroupChatHideCopy.unhidden == "글을 다시 보이게 했어요")
        #expect(GroupChatHideCopy.suspended == "이용이 정지된 계정이라 할 수 없어요")
        #expect(GroupChatHideCopy.unavailable == "지금은 글을 가릴 수 없어요")
    }

    @Test("자리표 — 그룹장 가림만 '그룹장이 가린 글', 운영자 · 칸 없음 · 모르는 값은 '운영자가 가린 글'")
    func placeholderWording() {
        let leader = A46.decoded(A46.message(1, from: F.minji, name: "민지", hidden: true, kind: "leader"))
        let admin = A46.decoded(A46.message(2, from: F.minji, name: "민지", hidden: true, kind: "admin"))
        let none = A46.decoded(A46.message(3, from: F.minji, name: "민지", hidden: true))
        let odd = A46.decoded(A46.message(4, from: F.minji, name: "민지", hidden: true, kind: "robot"))
        #expect(GroupChatHideRules.placeholder(leader) == "그룹장이 가린 글이에요")
        for item in [admin, none, odd] { #expect(GroupChatHideRules.placeholder(item) == "운영자가 가린 글이에요") }
    }

    @Test("판정 — 문 · 사람 · 글 상태 · 부그룹장 대 그룹장")
    func ruleMatrix() {
        let plain = A46.decoded(A46.message(10, from: F.minji, name: "민지"))
        let pending = A46.decoded(A46.message(-3, from: F.me, name: "예성"))
        let leaderHidden = A46.decoded(A46.message(11, from: F.minji, name: "민지", hidden: true, kind: "leader"))
        let adminHidden = A46.decoded(A46.message(12, from: F.minji, name: "민지", hidden: true, kind: "admin"))
        func hide(_ m: GroupChatMessage, open: Bool = true, role: GroupRole? = .owner, admin: Bool = false,
                  mine: Bool = false, sender: GroupRole? = .member) -> Bool {
            GroupChatHideRules.canHide(m, hideOpen: open, role: role, adminManaged: admin, isMine: mine, senderRole: sender)
        }
        func unhide(_ m: GroupChatMessage, role: GroupRole? = .owner, mine: Bool = false, sender: GroupRole? = .member) -> Bool {
            GroupChatHideRules.canUnhide(m, hideOpen: true, role: role, adminManaged: false, isMine: mine, senderRole: sender)
        }
        #expect(hide(plain))
        #expect(hide(plain, role: .deputy))
        #expect(!hide(plain, open: false), "문이 닫혔는데 섰다")
        #expect(!hide(plain, role: .member), "그룹원에게 섰다")
        #expect(!hide(plain, role: nil))
        #expect(!hide(plain, admin: true), "운영자 관리 그룹에 섰다")
        #expect(!hide(pending), "서버에 닿지 않은 글에 섰다")
        #expect(!hide(leaderHidden) && !hide(adminHidden), "이미 가린 글에 [가리기]")
        #expect(!hide(plain, role: .deputy, sender: .owner), "부그룹장이 그룹장 글을 가린다")
        #expect(hide(plain, role: .deputy, mine: true, sender: .owner), "내 글은 가릴 수 있다")
        #expect(hide(plain, role: .owner, sender: .deputy), "그룹장은 부그룹장 글을 가린다")
        #expect(hide(plain, role: .deputy, sender: nil), "현황에 없으면 세우고 서버가 거른다")
        #expect(unhide(leaderHidden))
        #expect(!unhide(adminHidden), "운영자 가림에 [다시 보이기]")
        #expect(!unhide(plain))
        #expect(!unhide(leaderHidden, role: .member))
        #expect(!unhide(leaderHidden, role: .deputy, sender: .owner))
    }

    @Test("답 → 갈래 · 안내 — 못 닿음 · 함수 없음 · 상태값 하나하나")
    func outcomeMapping() {
        func response(_ json: String) -> GroupChatHideResponse { F.decode(GroupChatHideResponse.self, json) }
        #expect(GroupChatHideRules.outcome(nil, hiding: true) == .failed)
        #expect(GroupChatHideRules.outcome(.some(nil), hiding: true) == .unavailable)
        #expect(GroupChatHideRules.outcome(.some(response(#"{"status":"ok","hidden":true,"hidden_kind":"leader"}"#)), hiding: true)
                == .done(hidden: true, kind: .leader))
        #expect(GroupChatHideRules.outcome(.some(response(#"{"status":"ok"}"#)), hiding: false) == .done(hidden: false, kind: nil),
                "hidden 칸이 없으면 보낸 쪽 값")
        let table: [(String, GroupChatHideOutcome)] = [
            ("forbidden", .forbidden), ("admin_decided", .adminDecided), ("admin_hidden", .adminHidden),
            ("not_found", .notFound), ("suspended", .suspended), ("not_enabled", .unavailable), ("unauthorized", .failed),
            ("something_new", .failed),
        ]
        for (status, expected) in table {
            #expect(GroupChatHideRules.outcome(.some(response(#"{"status":"\#(status)"}"#)), hiding: true) == expected, "\(status)")
        }
        #expect(GroupChatHideRules.text(.forbidden, hiding: true) == "이 글은 가릴 수 없어요")
        #expect(GroupChatHideRules.text(.forbidden, hiding: false) == "이 글은 다시 보이게 할 수 없어요")
        #expect(GroupChatHideRules.text(.adminDecided, hiding: true) == "운영자가 확인한 글이라 가릴 수 없어요")
        #expect(GroupChatHideRules.text(.adminHidden, hiding: false) == "운영자가 가린 글이라 다시 보이게 할 수 없어요")
        #expect(GroupChatHideRules.text(.notFound, hiding: true) == "찾을 수 없는 글이에요")
        #expect(GroupChatHideRules.text(.failed, hiding: true) == "가리지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(GroupChatHideRules.text(.failed, hiding: false) == "다시 보이게 하지 못했어요 · 잠시 뒤 다시 해 주세요")
        #expect(GroupChatHideRules.text(.done(hidden: true, kind: .leader), hiding: true) == "글을 가렸어요")
        #expect(GroupChatHideRules.text(.done(hidden: false, kind: nil), hiding: false) == "글을 다시 보이게 했어요")
    }

    @Test("다시 읽을 id — 서버 글만 · 겹침 없이 · 새 것부터 100개 · 돌려주지 않은 글은 빼고 내 미전송 글은 남김")
    func itemIDsAndApply() {
        let ids: [Int64] = [5, -1, 5, 3] + (100...220).map(Int64.init)
        let asked = GroupChatHideRules.itemIDs(ids)
        #expect(asked.count == 100)
        #expect(asked.first == 220 && asked.last == 121)
        #expect(GroupChatHideRules.itemIDs([5, -1, 5, 3]) == [5, 3])

        let list = [A46.decoded(A46.message(1, from: F.minji, name: "민지", body: "하나")),
                    A46.decoded(A46.message(2, from: F.minji, name: "민지", body: "둘")),
                    A46.decoded(A46.message(3, from: F.minji, name: "민지", body: "셋")),
                    A46.decoded(A46.message(-7, from: F.me, name: "예성", body: "보내는 중"))]
        let fresh = [A46.decoded(A46.message(2, from: F.minji, name: "민지", hidden: true, kind: "leader"))]
        let next = GroupChatHideRules.applyingItems(list, items: fresh, requested: [3, 2])
        #expect(next.map(\.messageId) == [1, 2, -7], "물은 3 은 돌아오지 않아 빠지고, 묻지 않은 1 · 내 미전송 글은 남는다")
        #expect(next.first { $0.messageId == 2 }?.hiddenKind == .leader)
    }

    // MARK: 스토어 — 누가 메뉴를 보나

    @Test("메뉴 — 그룹장은 남의 글 · 내 글, 그룹원 · 운영자 관리 · 문 꺼짐 · 저장 부트만이면 없음")
    func whoSeesTheMenu() {
        let items = [A46.message(20, from: F.junho, name: "준호"), A46.message(21, from: F.me, name: "예성"),
                     A46.message(22, from: F.junho, name: "준호", hidden: true, kind: "leader"),
                     A46.message(23, from: F.junho, name: "준호", hidden: true, kind: "admin")]
        let owner = hideStore("a46-who-owner", messages: items)
        defer { groupScreenStopLoops(owner) }
        #expect(owner.canHideGroupChatMessage(message(owner, 20)!))
        #expect(owner.canHideGroupChatMessage(message(owner, 21)!))
        #expect(!owner.canHideGroupChatMessage(message(owner, 22)!))
        #expect(owner.canUnhideGroupChatMessage(message(owner, 22)!))
        #expect(!owner.canUnhideGroupChatMessage(message(owner, 23)!))

        let member = hideStore("a46-who-member", role: "member", messages: items)
        defer { groupScreenStopLoops(member) }
        #expect(!member.canHideGroupChatMessage(message(member, 20)!) && !member.canUnhideGroupChatMessage(message(member, 22)!))

        let managed = hideStore("a46-who-admin", admin: true, messages: items)
        defer { groupScreenStopLoops(managed) }
        #expect(!managed.canHideGroupChatMessage(message(managed, 20)!))

        let off = hideStore("a46-who-off", bootstrap: A46.boot(hide: false), messages: items)
        defer { groupScreenStopLoops(off) }
        #expect(!off.canHideGroupChatMessage(message(off, 20)!))

        let legacy = hideStore("a46-who-legacy", bootstrap: A46.boot(mode: "legacy"), messages: items)
        defer { groupScreenStopLoops(legacy) }
        #expect(!legacy.canHideGroupChatMessage(message(legacy, 20)!))
    }

    @Test("부그룹장 — 그룹장(민지) 글에는 없고, 그룹원 글 · 내 글에는 있다")
    func deputyAgainstOwner() {
        let store = hideStore("a46-deputy", role: "deputy", minjiRole: "owner",
                              messages: [A46.message(30, from: F.minji, name: "민지"), A46.message(31, from: F.junho, name: "준호"),
                                         A46.message(32, from: F.me, name: "예성"),
                                         A46.message(33, from: F.minji, name: "민지", hidden: true, kind: "leader")])
        defer { groupScreenStopLoops(store) }
        #expect(!store.canHideGroupChatMessage(message(store, 30)!))
        #expect(store.canHideGroupChatMessage(message(store, 31)!))
        #expect(store.canHideGroupChatMessage(message(store, 32)!))
        #expect(!store.canUnhideGroupChatMessage(message(store, 33)!))
    }

    // MARK: 스토어 — 가리기 · 다시 보이기

    @Test("가리기 — 확인 카드 → team_chat_hide(p_hidden true) → 그 자리 '그룹장이 가린 글' · 안내 한 줄")
    func hideFlow() async {
        let host = "a46-hide-flow"
        let store = hideStore(host, messages: [A46.message(40, from: F.junho, name: "준호", body: "광고 글")]) { call, _ in
            call.rpc == "team_chat_hide" ? A46.hideReply("ok", hidden: true, kind: "leader") : nil
        }
        defer { groupScreenStopLoops(store) }
        store.askGroupChatHide(message(store, 40)!, hiding: true)
        #expect(store.groupChat.hideConfirm == GroupChatHideConfirm(teamID: F.teamA, messageID: 40, hiding: true))
        #expect(rpcCount(host, "team_chat_hide") == 0, "확인 전에 보냈다")
        await store.confirmGroupChatHide()?.value
        #expect(store.groupChat.hideConfirm == nil)
        let body = rpcBodies(host, "team_chat_hide").first ?? ""
        #expect(body.contains(#""p_team_id":"\#(F.teamA)""#) && body.contains(#""p_message_id":40"#) && body.contains(#""p_hidden":true"#))
        #expect(message(store, 40)?.hidden == true && message(store, 40)?.hiddenKind == .leader)
        #expect(GroupChatHideRules.placeholder(message(store, 40)!) == "그룹장이 가린 글이에요")
        #expect(store.groupReport.notice == GroupReportNotice(text: "글을 가렸어요", isError: false))
        #expect(!store.canHideGroupChatMessage(message(store, 40)!) && store.canUnhideGroupChatMessage(message(store, 40)!))
    }

    @Test("가린 이를 말하지 않은 답(옛 서버) — 운영자 가림 자리표로 둔다(그룹장이 풀 수 있다고 내세우지 않는다)")
    func doneWithoutKindIsAdmin() async {
        let host = "a46-nokind"
        let store = hideStore(host, messages: [A46.message(42, from: F.junho, name: "준호")]) { call, _ in
            call.rpc == "team_chat_hide" ? A46.hideReply("ok", hidden: true) : nil
        }
        defer { groupScreenStopLoops(store) }
        #expect(await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 42, hidden: true))
        #expect(message(store, 42)?.hidden == true && message(store, 42)?.hiddenKind == .admin)
        #expect(GroupChatHideRules.placeholder(message(store, 42)!) == "운영자가 가린 글이에요")
        #expect(!store.canUnhideGroupChatMessage(message(store, 42)!))
    }

    @Test("겹쳐 누름 — 날아가는 동안 같은 글은 한 번만 보내고 메뉴 · 확인 카드도 안 선다")
    func noDoubleSend() async {
        let host = "a46-double"
        let store = hideStore(host, messages: [A46.message(43, from: F.junho, name: "준호")]) { call, _ in
            call.rpc == "team_chat_hide" ? A46.hideReply("ok", hidden: true, kind: "leader") : nil
        }
        defer { groupScreenStopLoops(store) }
        let first = Task { @MainActor in await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 43, hidden: true) }
        await Task.yield()
        #expect(store.groupChat.hidingIDs.contains(43))
        #expect(!store.canHideGroupChatMessage(message(store, 43)!), "날아가는 글에 메뉴가 섰다")
        #expect(await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 43, hidden: true) == false)
        #expect(await first.value)
        #expect(rpcCount(host, "team_chat_hide") == 1, "같은 글을 두 번 보냈다")
        #expect(store.groupChat.hidingIDs.isEmpty)
    }

    @Test("확인 카드 — 판정이 막은 글(그룹원 · 운영자 가림 자리표)에는 서지 않는다")
    func confirmNeedsPermission() {
        let member = hideStore("a46-ask-member", role: "member", messages: [A46.message(44, from: F.junho, name: "준호")])
        defer { groupScreenStopLoops(member) }
        member.askGroupChatHide(message(member, 44)!, hiding: true)
        #expect(member.groupChat.hideConfirm == nil)
        let owner = hideStore("a46-ask-admin", messages: [A46.message(45, from: F.junho, name: "준호", hidden: true, kind: "admin")])
        defer { groupScreenStopLoops(owner) }
        owner.askGroupChatHide(message(owner, 45)!, hiding: false)
        owner.askGroupChatHide(message(owner, 45)!, hiding: true)
        #expect(owner.groupChat.hideConfirm == nil)
    }

    @Test("취소 — 카드만 내리고 아무것도 안 보낸다 · 방을 닫으면 카드도 내린다")
    func cancelAndClose() {
        let host = "a46-cancel"
        let store = hideStore(host, messages: [A46.message(41, from: F.junho, name: "준호")])
        defer { groupScreenStopLoops(store) }
        store.askGroupChatHide(message(store, 41)!, hiding: true)
        store.cancelGroupChatHide()
        #expect(store.groupChat.hideConfirm == nil && rpcCount(host, "team_chat_hide") == 0)
        store.askGroupChatHide(message(store, 41)!, hiding: true)
        store.groupChat.closeRoom()
        #expect(store.groupChat.hideConfirm == nil)
        #expect(store.confirmGroupChatHide() == nil)
    }

    @Test("다시 보이기 — team_chat_hide(p_hidden false) → team_chat_items 로 그 글만 다시 받아 원래 글로")
    func unhideFlow() async {
        let host = "a46-unhide"
        let store = hideStore(host, messages: [A46.message(50, from: F.junho, name: "준호", hidden: true, kind: "leader"),
                                               A46.message(51, from: F.minji, name: "민지", body: "그대로")]) { call, _ in
            switch call.rpc {
            case "team_chat_hide": return A46.hideReply("ok", hidden: false)
            case "team_chat_items": return A46.items([A46.message(50, from: F.junho, name: "준호", body: "원래 글")])
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.askGroupChatHide(message(store, 50)!, hiding: false)
        #expect(store.groupChat.hideConfirm?.hiding == false)
        await store.confirmGroupChatHide()?.value
        #expect(rpcBodies(host, "team_chat_hide").first?.contains(#""p_hidden":false"#) == true)
        #expect(rpcBodies(host, "team_chat_items").first?.contains(#""p_ids":[50]"#) == true)
        #expect(message(store, 50)?.hidden == false && message(store, 50)?.body == "원래 글")
        #expect(message(store, 51)?.body == "그대로", "묻지 않은 글을 건드렸다")
        #expect(store.groupReport.notice?.text == "글을 다시 보이게 했어요")
    }

    @Test("서버에 함수가 없다(404) — 안내 한 줄 · 이번 로그인 동안 메뉴가 닫힌다 · 로그아웃이면 다시 열린다")
    func missingFunctionClosesMenu() async {
        let host = "a46-404"
        let store = hideStore(host, messages: [A46.message(60, from: F.junho, name: "준호")]) { call, _ in
            call.rpc == "team_chat_hide" ? Reply(status: 404, body: #"{"code":"PGRST202"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 60, hidden: true)
        #expect(store.groupReport.notice == GroupReportNotice(text: "지금은 글을 가릴 수 없어요", isError: true))
        #expect(store.groupChat.hideClosed && !store.canHideGroupChatMessage(message(store, 60)!))
        #expect(message(store, 60)?.hidden == false)
        store.groupChat.reset()
        #expect(!store.groupChat.hideClosed)
    }

    @Test("거절 — forbidden · admin_decided 는 글을 그대로 두고, admin_hidden 은 운영자 가림 자리표로")
    func refusals() async {
        let host = "a46-refuse"
        let store = hideStore(host, messages: [A46.message(70, from: F.junho, name: "준호"), A46.message(71, from: F.junho, name: "준호"),
                                               A46.message(72, from: F.junho, name: "준호", hidden: true, kind: "leader")]) { call, _ in
            guard call.rpc == "team_chat_hide" else { return nil }
            if call.body.contains(#""p_message_id":70"#) { return A46.hideReply("forbidden") }
            if call.body.contains(#""p_message_id":71"#) { return A46.hideReply("admin_decided") }
            return A46.hideReply("admin_hidden")
        }
        defer { groupScreenStopLoops(store) }
        #expect(await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 70, hidden: true) == false)
        #expect(store.groupReport.notice == GroupReportNotice(text: "이 글은 가릴 수 없어요", isError: true))
        #expect(message(store, 70)?.hidden == false)
        await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 71, hidden: true)
        #expect(store.groupReport.notice?.text == "운영자가 확인한 글이라 가릴 수 없어요" && message(store, 71)?.hidden == false)
        await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 72, hidden: false)
        #expect(store.groupReport.notice?.text == "운영자가 가린 글이라 다시 보이게 할 수 없어요")
        #expect(message(store, 72)?.hiddenKind == .admin && !store.canUnhideGroupChatMessage(message(store, 72)!))
        #expect(!store.groupChat.hideClosed)
    }

    @Test("팝오버를 닫은 사이 답이 오면 안내는 열 때 띄운다")
    func noticeHeldWhileClosed() async {
        let host = "a46-held"
        let store = hideStore(host, messages: [A46.message(75, from: F.junho, name: "준호")]) { call, _ in
            call.rpc == "team_chat_hide" ? A46.hideReply("ok", hidden: true, kind: "leader") : nil
        }
        defer { groupScreenStopLoops(store) }
        store.isMenuPresented = false
        await store.setGroupChatMessageHidden(teamID: F.teamA, messageID: 75, hidden: true)
        #expect(store.groupReport.notice == nil && store.groupReport.heldNotice?.text == "글을 가렸어요")
    }

    // MARK: 실시간 team_chat_update

    @Test("실시간 — team_chat_update 는 take_pokes 로 새지 않고, 묶어서 안 읽은 수 + 받아 둔 글 한 번")
    func realtimeUpdateReloadsHeldItems() async {
        let host = "a46-rt"
        let store = hideStore(host, messages: [A46.message(80, from: F.junho, name: "준호", body: "광고"),
                                               A46.message(81, from: F.minji, name: "민지", body: "안녕")]) { call, _ in
            switch call.rpc {
            case "team_chat_items":
                return A46.items([A46.message(80, from: F.junho, name: "준호", hidden: true, kind: "leader"),
                                  A46.message(81, from: F.minji, name: "민지", body: "안녕")])
            case "team_chat_unread": return Reply(body: #"{"status":"ok","items":[]}"#)
            case "take_pokes": return Reply(body: "[]")
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        store.realtime.link = a46Subscribed()
        for _ in 0..<3 { store.realtimeApply(.transport(.broadcast(event: "team_chat_update"))) }
        await waitUntil { message(store, 80)?.hidden == true && store.groupChat.updateSignalTask == nil }
        #expect(rpcCount(host, "team_chat_items") == 1, "세 신호를 한 번으로 묶지 못했다")
        #expect(rpcBodies(host, "team_chat_items").first?.contains(#""p_ids":[81,80]"#) == true)
        #expect(rpcCount(host, "team_chat_unread") == 1)
        #expect(rpcCount(host, "take_pokes") == 0, "team_chat_update 가 drain 으로 샜다")
        #expect(message(store, 80)?.hiddenKind == .leader)
    }

    @Test("실시간 — 팝오버가 닫혀 있으면 요청 0 · 열 때 다시 읽을 표시만 · 그룹 문이 닫혀 있으면 아무것도 안 함")
    func realtimeUpdateWhileClosed() async {
        let host = "a46-rt-closed"
        let store = hideStore(host, messages: [A46.message(90, from: F.junho, name: "준호")])
        defer { groupScreenStopLoops(store) }
        store.realtime.link = a46Subscribed()
        store.isMenuPresented = false
        store.realtimeApply(.transport(.broadcast(event: "team_chat_update")))
        try? await Task.sleep(for: .milliseconds(120))
        #expect(GroupStoreStubProtocol.rpcs(host: host).filter { ["team_chat_items", "team_chat_unread", "take_pokes"].contains($0) }.isEmpty)
        #expect(store.groupChat.roomStaleWhileClosed && store.groupChat.unreadDirty)

        let legacyHost = "a46-rt-legacy"
        let legacy = hideStore(legacyHost, bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false),
                               messages: [A46.message(91, from: F.junho, name: "준호")])
        defer { groupScreenStopLoops(legacy) }
        legacy.realtime.link = a46Subscribed()
        legacy.realtimeApply(.transport(.broadcast(event: "team_chat_update")))
        try? await Task.sleep(for: .milliseconds(120))
        #expect(GroupStoreStubProtocol.rpcs(host: legacyHost).filter { ["team_chat_items", "team_chat_unread"].contains($0) }.isEmpty)
    }

    @Test("실시간 — 서버에 team_chat_items 가 없으면(404) 첫 쪽을 다시 받는다")
    func realtimeFallsBackToFirstPage() async {
        let host = "a46-rt-404"
        let store = hideStore(host, messages: [A46.message(95, from: F.junho, name: "준호")]) { call, _ in
            switch call.rpc {
            case "team_chat_items": return Reply(status: 404, body: #"{"code":"PGRST202"}"#)
            case "team_chat_page": return Reply(body: G2.page([A46.message(95, from: F.junho, name: "준호", hidden: true, kind: "leader")]))
            case "team_chat_unread": return Reply(body: #"{"status":"ok","items":[]}"#)
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { groupScreenStopLoops(store) }
        await store.reloadLoadedGroupChatItems()
        #expect(rpcCount(host, "team_chat_page") == 1)
        #expect(message(store, 95)?.hiddenKind == .leader)
    }

    // MARK: 말풍선 메뉴 · 소스 계약

    @Test("말풍선 우클릭 메뉴 — [가리기]를 주면 신고 뒤에 서고 누르면 부른다 · 안 주면 지금 메뉴 그대로")
    func bubbleMenuAddsHide() {
        let view = ChatBubbleTextView.make()
        view.onReportReason = { _ in }
        view.reportReasonTitle = GroupReportCopy.chatAction
        #expect(view.bubbleMenu().items.map(\.title) == [ChatBubbleMenuText.copy, GroupReportCopy.chatAction])
        var picked = 0
        view.trailingActions = [ChatBubbleMenuAction(title: GroupChatHideCopy.hideAction, symbol: GroupChatRowContextMenu.hideSymbol,
                                                     perform: { picked += 1 })]
        let menu = view.bubbleMenu()
        #expect(menu.items.map(\.title) == [ChatBubbleMenuText.copy, GroupReportCopy.chatAction, "가리기"])
        guard let hide = menu.items.first(where: { $0.title == "가리기" }) else { return }
        _ = hide.target?.perform(hide.action, with: hide)
        #expect(picked == 1)
    }

    @Test("소스 — 자리표 · 행 메뉴 · 확인 카드 · 실시간 가로채기가 한 곳씩")
    func sourceContracts() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func stripped(_ path: String) throws -> String {
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
                guard let range = line.range(of: "//") else { return line }
                return line[line.startIndex..<range.lowerBound]
            }
            return lines.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }
        let view = try stripped("Sources/check/CheckGroupChatView.swift")
        #expect(view.contains("Text(GroupChatHideRules.placeholder(message))"), "가린 자리표가 가린 이를 안 가른다")
        #expect(!view.contains("Text(GroupChatCopy.hidden)"), "옛 자리표 글이 남았다")
        #expect(view.contains("onHide: store.canHideGroupChatMessage(message) ? { store.askGroupChatHide(message, hiding: true) } : nil"))
        #expect(view.contains("onUnhide: store.canUnhideGroupChatMessage(message) ? { store.askGroupChatHide(message, hiding: false) } : nil"))
        #expect(view.contains("GroupChatHideConfirmCard(confirm: confirm"))
        #expect(view.contains("trailingActions: bubbleTrailingActions"))
        let realtime = try stripped("Sources/check/WorkTimerStoreRealtime.swift")
        #expect(realtime.contains("let chatUpdate = Self.isTeamChatUpdate(event) && effects.contains(.drain)"))
        #expect(realtime.contains("if chatUpdate || messageReaction { effects.removeAll { $0 == .drain } }"))
        #expect(realtime.contains("run(effects, now: now) if chatUpdate { handleTeamChatUpdateSignal() }"))
        let hide = try stripped("Sources/check/WorkTimerStoreGroupChatHide.swift")
        #expect(hide.contains("GroupGates(bootstrap: appBootstrap).teamChatHide"), "저장해 둔 부트로 문을 연다")
    }
}
