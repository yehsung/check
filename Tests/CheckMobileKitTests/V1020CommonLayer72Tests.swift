import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 공용 층 72fecd73 넘김 · wp22-ios-plan.md〕 서버 더함 셋(① 미리보기 id · is_member ② 코드 바꾼 답의 invite ③ 보드 suspended)과
/// 신고 거절 한 줄 · 1:1 읽기만 · 탈퇴한 상대.
@MainActor
@Suite("공용 층 72fecd73 맞추기(1.0.20)", .serialized)
struct V1020CommonLayer72Tests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static let me = V1020GroupsSyncTests.me

    /// 정지된 다른 그룹원(근무 중이라고 와도)과 정지된 나.
    static let suspendedBoard = """
    {"status":"ok","team":{"team_id":"g-w","name":"주말 스터디","member_count":4,"week_seconds_total":72000},
     "now":"2026-09-17T05:00:00Z",
     "members":[
      {"user_id":"\(me)","display_name":"지우","role":"owner","suspended":true,"work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":3600}},
      {"user_id":"u-dana","display_name":"다나","role":"member","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":5000}},
      {"user_id":"u-bad","display_name":"정지된사람","role":"deputy","suspended":true,"work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:00:00Z","today_seconds":9000}},
      {"user_id":"u-harin","display_name":"하린","role":"member","work":{"visible":true,"is_working":false,"today_seconds":1200}}]}
    """

    // MARK: ① 미리보기

    @Test("미리보기: is_member 면 서버가 준 id 로 '이미 든 그룹'(이름 찾기 없음) · 이름이 같은 남의 그룹은 그냥 찾음 · id 가 없으면 빈 id(추측 안 함)")
    func previewUsesIDNotName() {
        let mine = [Self.decode(GroupSummary.self, #"{"team_id":"g-mine","name":"새벽 커피단"}"#)]
        let member = Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"id":"G-OTHER-ID","name":"다른 이름","is_member":true}}"#)
        #expect(GroupsServerMapping.preview(member, code: "C1", summaries: mine) == .alreadyMember(groupID: "g-other-id"))

        let sameName = Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"id":"g-x","name":"새벽 커피단","member_count":3,"is_member":false}}"#)
        guard case .found(let row) = GroupsServerMapping.preview(sameName, code: "C2", summaries: mine) else {
            Issue.record("같은 이름의 남의 그룹을 내 그룹으로 열었다"); return
        }
        #expect(row.name == "새벽 커피단")

        let noID = Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"새벽 커피단","is_member":true}}"#)
        #expect(GroupsServerMapping.preview(noID, code: "C3", summaries: mine) == .alreadyMember(groupID: ""))
    }

    // MARK: ③ 정지된 그룹원

    @Test("정지된 다른 그룹원: 근무 중 이름 · 평균 나눔 수 · 둘째 줄 · 그룹원 줄 꼬리표 — 정지된 내 줄은 그대로")
    func suspendedMembersNotCounted() {
        let summary = Self.decode(GroupSummary.self, #"{"team_id":"g-w","name":"주말 스터디","role":"owner"}"#)
        let board = Self.decode(GroupBoard.self, Self.suspendedBoard)
        let card = GroupsServerMapping.card(summary, board: board, myUserID: Self.me)
        #expect(card.workingNames == ["다나", "나"], "정지된 사람을 근무 중으로 셌거나 정지된 나를 뺐다: \(card.workingNames)")
        #expect(card.averageSeconds == 24_000, "평균은 72000 ÷ 정지된 남을 뺀 보이게 한 3명")

        let bad = board.members!.first { $0.userId == "u-bad" }!
        let mine = board.members!.first { $0.userId == Self.me }!
        let now = Date(timeIntervalSince1970: 1_789_621_200)
        #expect(GroupsServerMapping.status(bad, now: now) == nil, "정지된 사람에게 근무 중 둘째 줄이 섰다")
        if case .working? = GroupsServerMapping.status(mine, now: now, isMe: true) {} else {
            Issue.record("정지된 내 줄의 근무를 지웠다")
        }
        #expect(GroupsServerMapping.member(bad, myUserID: Self.me).isSuspended)
        #expect(!GroupsServerMapping.member(mine, myUserID: Self.me).isSuspended, "정지된 내 줄에 꼬리표를 달았다")
    }

    @Test("그룹 모드: 고른 그룹 현황이 지금 탭 명단이 된다 — 메시지 근무 판 · 근무 중 사람에서 정지된 그룹원이 빠진다 · legacy 서버면 넘기지 않는다")
    func nowStoreAdoptsSelectedBoard() async throws {
        let harness = PushHarness(label: "c72-now")
        defer { harness.tearDown() }
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(#"{"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true},"release":{"terms_version":"2026-12-01"},"me":{"age_confirmed":true,"terms_version":"2026-12-01"}}"#)
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_status_board"] = .json(Self.suspendedBoard)
        }
        await harness.launchSignedIn()
        await harness.model.session.pendingBootstrap?.value
        #expect(harness.model.session.serverMode.isGroup, "전제: 그룹 모드 부트")
        let sync = try #require(harness.model.groupsSync)
        sync.applyDetail("g-w", board: Self.decode(GroupBoard.self, Self.suspendedBoard), ranking: nil, requests: nil)
        let groups = harness.model.groups
        if groups.selectedID != "g-w" {
            groups.select("g-w")
            sync.applyDetail("g-w", board: Self.decode(GroupBoard.self, Self.suspendedBoard), ranking: nil, requests: nil)
        }
        let now = harness.model.now
        #expect(await baseWaitUntil { now.teamMembers.contains { $0.id == "u-bad" } }, "고른 그룹 현황을 지금 탭 명단으로 넘기지 않았다")
        let bad = try #require(now.teamMembers.first { $0.id == "u-bad" })
        #expect(bad.status != .working && bad.suspended, "정지된 그룹원이 근무 중으로 남았다")
        let working = now.workingPeople(now: harness.model.context.clock.now()).map(\.id)
        #expect(working.contains("u-dana") && !working.contains("u-bad"), "근무 중 사람: \(working)")
    }

    // MARK: ② 코드 바꾸기

    @Test("코드 바꾸기: 답에 invite 가 오면 그대로 쓰고 team_mine 을 다시 읽지 않는다")
    func rotateUsesInviteFromResponse() async throws {
        let harness = PushHarness(label: "c72-rotate")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)   // 로그인 때 떠난 소속 읽기가 끝난 뒤에 응답을 바꾼다(V1020GroupsSyncTests.launched 와 같음)
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["team_rotate_code"] = .json(#"{"status":"ok","invite_code":"NEW12345","invite":{"code":"NEW12345","link":"https://aing-check.vercel.app/g/NEW12345","max_uses":10,"uses":0}}"#)
        }
        sync.apply(Self.decode(AppBootstrap.self, V1020GroupsSyncTests.groupBoot))
        #expect(await baseWaitUntil { harness.model.groups.items.count == 2 })
        let before = baseRequests(host: harness.host).filter { $0.rpcName == "team_mine" }.count
        let result = await sync.write(.rotateCode(groupID: "g-w", expiresInDays: nil, maxUses: 10))
        guard case .invite(let invite) = result else { Issue.record("새 초대를 돌려주지 않았다: \(result)"); return }
        #expect(invite.code == "NEW12345" && invite.link == "https://aing-check.vercel.app/g/NEW12345" && invite.maxUses == 10)
        await baseYield(turns: 10)
        // 순서로 잰다: 코드 바꾸기 요청 뒤에 team_mine 이 나가면 다시 읽기다(그 앞의 것은 문을 연 뒤의 목록 읽기 꼬리).
        let names = baseRequests(host: harness.host).compactMap(\.rpcName)
        let rotateAt = try #require(names.lastIndex(of: "team_rotate_code"))
        #expect(!names[(rotateAt + 1)...].contains("team_mine"), "답에 초대가 있는데 team_mine 을 다시 읽었다: \(names[(rotateAt + 1)...])")
        _ = before
    }

    // MARK: 신고 거절

    @Test("1:1 신고: 서버가 하루 상한(rate_limit)으로 받지 않으면 '접수했어요'가 아니라 이유 한 줄 · 시트는 열린 채(false)")
    func reportRefusalIsNotSuccess() async throws {
        let h = await MessagesHarness.make { server in
            server.override("report_content") { _ in .json(#"{"status":"rate_limit"}"#) }
        }
        defer { h.tearDown() }
        let block = h.store
        let sent = await block.submitReport(peerID: "peer-a", reason: .spam, detail: "", messageID: nil, alsoBlock: false)
        #expect(!sent, "받지 않은 신고를 보냄으로 쳤다")
        #expect(block.reportNotice == BlockReportText.reportRateLimited)
        #expect(block.blockNotice != BlockReportText.reportSentNotice)
    }

    // MARK: 1:1 읽기만 · 탈퇴

    @Test("1:1 읽기만: 서버가 칸을 실어 준 가장 최근 줄이 정한다 — can_send false 면 읽기만 · peer_deleted 면 탈퇴 · 칸 없는 줄뿐이면 보낼 수 있음")
    func readOnlyAndDeletedPeer() async throws {
        let base = MessagesHarness.base
        func row(_ id: String, _ peer: String, _ epoch: Int, extra: String) -> String {
            #"{"id":"\#(id)","from_user":"\#(peer)","to_user":"user-me","body":"안녕","created_at":null,"is_mine":false,"peer_user_id":"\#(peer)","peer_display_name":"상대","peer_avatar_url":null,"created_epoch":\#(epoch),"read_by_peer":null,"unread":false\#(extra)}"#
        }
        let rows = [
            row("m1", "peer-ro", base - 300, extra: #","can_send":true"#),
            row("m2", "peer-ro", base - 200, extra: #","can_send":false"#),
            row("m3", "peer-gone", base - 100, extra: #","can_send":false,"peer_deleted":true"#),
            row("m4", "peer-old", base - 50, extra: ""),
        ]
        let h = await MessagesHarness.make { server in
            server.override("message_history_with_reads") { _ in .json("[" + rows.joined(separator: ",") + "]") }
        }
        defer { h.tearDown() }
        await h.store.refreshNow()
        #expect(h.store.history.count == 4, "전제: 이력 넷")
        #expect(h.store.focusBlock(for: "peer-ro") == .readOnly)
        #expect(h.store.focusBlock(for: "peer-gone") == .peerDeleted)
        #expect(h.store.focusBlock(for: "peer-old") == nil, "칸이 없는 옛 줄뿐인데 막았다")
        h.store.setDraft("안녕", for: "peer-ro")
        #expect(!h.store.canSend(to: "peer-ro"), "읽기만인 대화에서 보낼 수 있다")
        #expect(MessagesFocusBlock.readOnly.notice == MessageNoticeText.readOnlyNotice)
        #expect(MessagesFocusBlock.peerDeleted.notice == MessageNoticeText.deletedPeerNotice)
        #expect(h.store.history.first { $0.id == "m3" }?.peerName == MessageNoticeText.deletedPeerName, "탈퇴한 상대 이름이 '탈퇴한 사용자'가 아니다")
    }

    // MARK: 0966faf9 — 대화방 사진 거절 사유 · 내 글 미리보기 · 방 종

    @Test("대화방 사진 거절(G10): 한도는 공용 'N분 뒤에' · 올리기 거절 뒤 파일 없음은 '잠시 뒤에' · 이름 문제는 새 이름 · 사유 없는 옛 서버 · 사진 거절이 아니면 nil")
    func photoRefusalReasons() {
        func reply(_ json: String) -> GroupChatSendResponse { Self.decode(GroupChatSendResponse.self, json) }
        let limited = GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo","reason":"rate_limited","retry_after_seconds":125}"#), uploadRefused: true)
        #expect(limited == .photoRefused(notice: "한 시간에 보낼 수 있는 사진을 다 보냈어요 · 3분 뒤에 다시 보내 주세요", renewID: false))
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo","reason":"missing"}"#), uploadRefused: true)
                == .photoRefused(notice: GroupsText.photoUploadRefused, renewID: false))
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo","reason":"missing"}"#), uploadRefused: false)
                == .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: false))
        for reason in ["bad_path", "bad_size", "used", "something_new"] {
            #expect(GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo","reason":"\#(reason)"}"#), uploadRefused: false)
                    == .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: true), "\(reason)")
        }
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo"}"#), uploadRefused: true)
                == .photoRefused(notice: GroupsText.photoUploadRefused, renewID: false), "사유 칸 없는 옛 서버 · 올리기 거절")
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"invalid_photo"}"#), uploadRefused: false)
                == .photoRefused(notice: MessagePhotoText.invalidPhotoNotice, renewID: true))
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"ok","message_id":3}"#), uploadRefused: false) == nil)
        #expect(GroupsSync.photoRefusal(reply(#"{"status":"suspended"}"#), uploadRefused: true) == nil, "정지는 사진 거절이 아니다")
    }

    @Test("대화방 묶음 줄 · 칩: 내 글이면 '나: …' · 방 종은 안 읽은 목록의 muted 가 team_mine 설정보다 먼저(없으면 설정)")
    func chatRowMineAndMuted() {
        let list = Self.decode(GroupList.self, V1020GroupsSyncTests.teamMine)
        let unread = Self.decode(GroupChatUnreadList.self, #"{"status":"ok","quiet_hours":false,"items":[{"team_id":"g-w","unread":2,"muted":false,"last":{"message_id":9,"from_display_name":"지우","from_user_id":"x","mine":true,"preview":"사진"}},{"team_id":"g-soma","unread":1,"muted":true}]}"#)
        let rows = GroupsServerMapping.chatRows(unread, summaries: list.groups)
        #expect(rows.first { $0.id == "g-w" }?.lastLine == "나: 사진", "내 글인데 별명을 붙였다")
        #expect(rows.first { $0.id == "g-w" }?.muted == false, "서버 muted(false)가 team_mine 설정(chat_muted true)보다 먼저여야 한다")
        #expect(rows.first { $0.id == "g-soma" }?.muted == true)
        #expect(GroupsServerMapping.chip(list.groups[1], unread: 2, muted: false).chatMuted == false)
        #expect(GroupsServerMapping.chip(list.groups[1], unread: 2).chatMuted == true, "칸이 없으면 team_mine 설정")
    }
}
