import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 — 그룹 화면을 공용 층(restructure/mac-int 07977584)에 잇기: 서버 JSON → 화면 상태 바꾸기(순수)와
/// `GroupsSync` 의 부트 · 목록 · 현황 · 쓰기 · 읽기 · 신호(로그인된 앱 모델 + RPC 이름별 가짜 응답).
@MainActor
@Suite struct V1020GroupsSyncTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static let me = "a1111111-2222-4333-8444-000000000001"  // PushHarness.userID

    static let teamMine = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-soma","name":"소마 15기","role":"member","visibility":"private","join_policy":"open","admin_managed":true,
      "member_count":79,"weekly_goal_hours":30,"prefs":{"show_work":true,"notify_muted":true,"chat_muted":false,"celebrate":true},
      "pending_requests":0,"chat_unread":5},
     {"team_id":"g-w","name":"주말 스터디","role":"owner","visibility":"public","join_policy":"approval","admin_managed":false,
      "member_count":6,"member_cap":50,"weekly_goal_hours":20,"prefs":{"show_work":false,"notify_muted":false,"chat_muted":true},
      "invite_by_members":true,
      "invite":{"code":"K7Q2M9XA","expires_at":"2026-09-24T05:05:00Z","max_uses":20,"uses":3,"link":"https://aing-check.vercel.app/g/K7Q2M9XA"},
      "pending_requests":2,"chat_unread":3}],
     "requests_out":[{"request_id":"r-out","team_id":"g-algo","name":"알고리즘 모각코","created_at":"2026-09-17T04:00:00Z"},
                     {"request_id":"r-bad"}]}
    """

    static let board = """
    {"status":"ok","team":{"team_id":"g-w","name":"주말 스터디","weekly_goal_hours":20,"member_count":6,"my_role":"owner","week_seconds_total":72000},
     "members":[
      {"user_id":"\(me)","display_name":"지우","role":"owner","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":3600,"week_seconds":36000}},
      {"user_id":"u-dana","display_name":"다나","role":"member","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":5000}},
      {"user_id":"u-minjun","display_name":"민준","role":"deputy","center":"서울","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:00:00Z","stale":true}},
      {"user_id":"u-harin","display_name":"하린","role":"member","work":{"visible":true,"is_working":false,"today_seconds":1200}},
      {"user_id":"u-seo","display_name":"서연","role":"member","focus_mode":true,"work":{"visible":false}}]}
    """

    static let ranking = """
    {"status":"ok","rows":[{"person":{"user_id":"u-dana","display_name":"다나"},"week_seconds":30000,"rank":1},
                           {"user_id":"\(me)","display_name":"지우","week_seconds":36000}]}
    """

    static let unread = """
    {"status":"ok","items":[{"team_id":"g-w","unread":4,"last":{"message_id":9,"from_display_name":"민준","preview":"사진","created_at":"2026-09-17T05:00:00Z"}},
                            {"team_id":"g-soma","unread":12}]}
    """

    static let groupBoot = """
    {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true},
     "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":false,"age_confirmed":false,"terms_version":"2026-09-18"},
     "limits":{"teams_max":4}}
    """

    // MARK: 바꾸기(순수)

    @Test("내 그룹 · 현황 → 칩 · 카드 · 그룹 화면: 근무 중은 보이게 한 사람 중 끊김 빼고 '나'는 맨 뒤 · 평균은 합 ÷ 보이게 한 사람 · 초대 · 설정 · 보낸 요청")
    func mapGroups() {
        let list = Self.decode(GroupList.self, Self.teamMine)
        let board = Self.decode(GroupBoard.self, Self.board)
        let soma = list.groups[0], weekend = list.groups[1]

        let chip = GroupsServerMapping.chip(weekend, unread: 4)
        #expect(chip == GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6, chatUnread: 4, pendingRequests: 2, chatMuted: true))
        #expect(GroupsServerMapping.chip(soma, unread: nil).chatUnread == 5, "안 읽은 목록이 없으면 team_mine 값")

        let card = GroupsServerMapping.card(weekend, board: board, myUserID: Self.me)
        #expect(card.role == .owner && card.isPublic && !card.adminManaged)
        #expect(card.workingNames == ["다나", "나"], "끊긴 사람(민준)을 근무 중에 넣었거나 '나'가 앞에 왔다")
        #expect(card.averageSeconds == 18_000, "72000 ÷ 보이게 한 4명")
        let somaCard = GroupsServerMapping.card(soma, board: nil, myUserID: Self.me)
        #expect(somaCard.adminManaged && !somaCard.isPublic && somaCard.averageSeconds == nil)

        let home = GroupsServerMapping.home(weekend, board: board, requests: nil, previous: nil, myUserID: Self.me)
        #expect(home.memberLimit == 50 && home.weeklyGoalHours == 20)
        #expect(home.prefs == GroupMyPrefs(showWork: false, notifyMuted: false, celebrate: true), "없는 키는 켜짐(celebrate)")
        #expect(home.joinNeedsApproval && home.inviteByMembers)
        #expect(home.invite?.code == "K7Q2M9XA" && home.invite?.link == "https://aing-check.vercel.app/g/K7Q2M9XA")
        #expect(home.invite?.maxUses == 20 && home.invite?.usedCount == 3 && home.invite?.expiresAt != nil)
        #expect(home.members.count == 5)
        #expect(home.members.first { $0.id == "u-minjun" }?.role == .deputy)
        #expect(home.members.first { $0.id == "u-minjun" }?.center == "서울")
        #expect(home.members.first { $0.isMe }?.id == Self.me)
        #expect(GroupsServerMapping.home(soma, board: nil, requests: nil, previous: home, myUserID: Self.me).invite == nil,
                "소마는 초대가 없다 — 입구가 서면 안 된다")
        let kept = GroupsServerMapping.home(weekend, board: nil, requests: nil, previous: home, myUserID: Self.me)
        #expect(kept.members == home.members, "보드를 못 받았는데 멤버 줄을 비웠다")

        let outgoing = GroupsServerMapping.outgoing(list.outgoingRequests)
        #expect(outgoing.map(\.id) == ["r-out"], "그룹 id 가 없는 줄은 버린다")
    }

    @Test("사람별 순위: 중첩 · 펼친 줄 둘 다 · 역할 · 둘째 줄(근무 중 분 · 끊김 · 집중 · 쉬는 중) · 지난 주는 둘째 줄 없음")
    func mapPeople() {
        let board = Self.decode(GroupBoard.self, Self.board)
        let page = Self.decode(PersonRankPage.self, Self.ranking)
        let now = ServerInstant.parse("2026-09-17T05:05:00Z")!
        let rows = GroupsServerMapping.personRows(page, board: board, myUserID: Self.me, now: now, live: true)
        #expect(rows.map(\.id) == ["u-dana", Self.me])
        #expect(rows[0].status == .working(seconds: 80 * 60))
        #expect(rows[1].isMe && rows[1].role == .owner && rows[1].seconds == 36_000)
        let members = board.members!
        #expect(GroupsServerMapping.status(members[2], now: now) == .disconnected)
        #expect(GroupsServerMapping.status(members[3], now: now) == .resting)
        #expect(GroupsServerMapping.status(members[4], now: now) == .focus)
        #expect(GroupsServerMapping.personRows(page, board: board, myUserID: Self.me, now: now, live: false).allSatisfy { $0.status == nil })
    }

    @Test("대화방: 묶음 줄(마지막 글 '보낸 사람: 미리보기' · 안 읽음 · 방 종) · 글(내 글 · 탈퇴자 · 가린 글 · 사진)")
    func mapChat() {
        let list = Self.decode(GroupList.self, Self.teamMine)
        let rows = GroupsServerMapping.chatRows(Self.decode(GroupChatUnreadList.self, Self.unread), summaries: list.groups)
        #expect(rows.first { $0.id == "g-w" }?.lastLine == "민준: 사진")
        #expect(rows.first { $0.id == "g-w" }?.unread == 4 && rows.first { $0.id == "g-w" }?.muted == true)
        #expect(rows.first { $0.id == "g-soma" }?.lastLine == nil && rows.first { $0.id == "g-soma" }?.unread == 12)

        let page = Self.decode(GroupChatPage.self, """
        {"status":"ok","items":[
         {"message_id":1,"from":{"user_id":"\(Self.me)","display_name":"지우"},"body":"안녕","created_at":"2026-09-17T04:00:00Z"},
         {"message_id":2,"from":null,"from_deleted":true,"body":"옛 글","created_epoch_ms":1789000000000},
         {"message_id":3,"from":{"user_id":"u-dana","display_name":"다나"},"hidden":true,"body":"가린 글"},
         {"message_id":4,"from":{"user_id":"u-dana","display_name":"다나"},"photo":{"path":"p/1.jpg","width":10,"height":10}}]}
        """)
        let messages = (page.items ?? []).map { GroupsServerMapping.message($0, myUserID: Self.me) }
        #expect(messages[0].isMine && messages[0].kind == .text("안녕"))
        #expect(messages[1].senderName == nil && !messages[1].isMine && messages[1].sentAt == Date(timeIntervalSince1970: 1_789_000_000))
        #expect(messages[2].kind == .hiddenByOperator, "운영자가 가린 글의 본문을 보였다")
        #expect(messages[3].kind == .photo(nil, caption: nil), "서버 모양이 아닌 사진 경로를 그리려 했다")
    }

    @Test("리그: 내 그룹 자물쇠(비공개 · 보이게 한 사람이 정족수 미만) · 남의 그룹은 자물쇠 없음")
    func mapLeague() {
        let list = Self.decode(GroupList.self, Self.teamMine)
        let page = Self.decode(LeaguePage.self, """
        {"status":"ok","min_visible":3,"rows":[
         {"team_id":"g-dawn","name":"새벽 커피단","visible_members":12,"avg_seconds":90420,"working_count":4},
         {"team_id":"g-w","visible_members":2,"avg_seconds":56400,"is_mine":true},
         {"team_id":"g-soma","visible_members":64,"avg_seconds":76200}]}
        """)
        let rows = GroupsServerMapping.league(page, summaries: list.groups)
        #expect(rows[0].lock == nil && !rows[0].isMine && rows[0].workingCount == 4)
        #expect(rows[1].lock == .tooFew && rows[1].name == "주말 스터디", "이름이 없으면 내 그룹 이름")
        #expect(rows[2].isMine && rows[2].lock == .privateGroup)
    }

    @Test("서버 status → 화면 갈래: 들어가기 · 만들기 · 요청 처리 · 신고(ok · rate_limit · invalid) · 만들기 가능 · 커서 · 링크 미리보기")
    func mapOutcomes() {
        #expect(GroupsServerMapping.joinOutcome(GroupJoinResponse(status: "ok", teamId: "g"), name: "새") == .joined(groupID: "g", name: "새"))
        #expect(GroupsServerMapping.joinOutcome(GroupJoinResponse(status: "requested"), name: nil) == .requested(requestID: nil))
        #expect(GroupsServerMapping.joinOutcome(GroupJoinResponse(status: "used_up"), name: nil) == .usedUp)
        #expect(GroupsServerMapping.joinOutcome(GroupJoinResponse(status: "forbidden"), name: nil) == .failed)
        #expect(GroupsServerMapping.joinOutcome(nil, name: nil) == .failed, "함수 없음(nil)을 성공으로 쳤다")
        #expect(GroupsServerMapping.createOutcome(Self.decode(GroupCreateResponse.self, #"{"status":"limit_daily"}"#), name: "x") == .limitDaily)
        #expect(GroupsServerMapping.createOutcome(Self.decode(GroupCreateResponse.self, #"{"status":"ok","team_id":"g-n"}"#), name: "새")
                == .created(groupID: "g-n", name: "새", invite: nil))
        #expect(GroupsServerMapping.decision("full") == .full)
        #expect(GroupsServerMapping.plain("rate_limit") == .limited)
        #expect(GroupsServerMapping.plain("invalid") == .invalid)
        #expect(GroupsServerMapping.plain("invalid_reason") == .failed)
        #expect(GroupsServerMapping.createAbility(Self.decode(AppBootstrap.Me.self, #"{"can_create_team":false}"#)) == .needsSocialAccount)
        #expect(GroupsServerMapping.createAbility(Self.decode(AppBootstrap.Me.self, #"{"can_create_team":true,"suspended":{"reason":"x"}}"#)) == .suspended)
        #expect(GroupsServerMapping.createAbility(Self.decode(AppBootstrap.Me.self, #"{"can_create_team":true}"#)) == .allowed)
        #expect(GroupsServerMapping.cursor(GroupsServerMapping.cursorText(.number(42))) == .number(42))
        #expect(GroupsServerMapping.cursor(GroupsServerMapping.cursorText(.text("abc"))) == .text("abc"))
        let preview = Self.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"새벽 커피단","member_count":12,"join_policy":"approval"}}"#)
        guard case .found(let row) = GroupsServerMapping.preview(preview, code: "DAWN", summaries: []) else { Issue.record("찾아야 한다"); return }
        #expect(row.needsApproval && row.memberCount == 12)
        #expect(GroupsServerMapping.preview(Self.decode(GroupPreviewResponse.self, #"{"status":"expired"}"#), code: "X", summaries: []) == .expired)
    }

    // MARK: GroupsSync — 로그인된 앱 모델 + 가짜 RPC

    /// 실행 → 로그인 → active 뒤 부트 박자를 끊는다(시험 실행에선 판 번호가 없어 부트가 legacy 로 접힌다 — 그 뒤 직접 놓는다).
    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "gsync")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func requests(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    @Test("부트: group · groups_ui 면 문이 열리고 나이 확인 · 상한 · 만들기 불가 · 신고가 선다 · 되돌리기(legacy)면 숨기고 목록을 비운다")
    func bootstrapGates() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate { $0["team_mine"] = .json(Self.teamMine) }
        sync.apply(Self.decode(AppBootstrap.self, Self.groupBoot))
        #expect(groups.isVisible && sync.gates.isGroupMode)
        #expect(groups.consent?.termsVersion == "2026-12-01", "나이 미확인인데 확인 화면 상태가 없다")
        #expect(groups.teamsMax == 4 && groups.createAbility == .needsSocialAccount && groups.canReport)
        #expect(await baseWaitUntil { groups.items.count == 2 }, "문이 열렸는데 내 그룹을 읽지 않았다")

        sync.apply(.legacyFallback)
        #expect(!groups.isVisible && groups.items.isEmpty && !groups.canReport)
        #expect(groups.consent == nil, "legacy 인데 나이 확인을 띄웠다")
    }

    @Test("목록 · 현황: team_mine + 안 읽음 → 칩 · 카드 · 대화방 · 보낸 요청, 고른 그룹 현황 · 이번 주 순위 · (그룹장이면) 가입 요청")
    func refreshGroupsAndDetail() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_chat_unread"] = .json(Self.unread)
            $0["team_status_board"] = .json(Self.board)
            $0["team_person_ranking"] = .json(Self.ranking)
            $0["team_requests"] = .json(#"{"status":"ok","items":[{"request_id":"q1","user":{"user_id":"u-yuna","display_name":"유나"},"created_at":"2026-09-17T04:55:00Z"}]}"#)
        }
        sync.apply(Self.decode(AppBootstrap.self, Self.groupBoot))
        #expect(await baseWaitUntil { groups.items.count == 2 })
        groups.select("g-w")
        #expect(await baseWaitUntil { groups.home("g-w")?.members.count == 5 }, "고른 그룹의 현황을 읽지 않았다")
        #expect(await baseWaitUntil { groups.home("g-w")?.requests.map(\.id) == ["q1"] }, "그룹장인데 가입 요청을 읽지 않았다")
        #expect(groups.items.map(\.id) == ["g-soma", "g-w"])
        #expect(groups.items.first { $0.id == "g-w" }?.chatUnread == 4)
        #expect(groups.chatRow("g-w")?.lastLine == "민준: 사진")
        #expect(groups.outgoingRequests.map(\.id) == ["r-out"])
        #expect(groups.cards["g-w"]?.workingNames == ["다나", "나"])
        #expect(groups.cards["g-w"]?.pendingRequests == 1)
        #expect(groups.personRows("g-w", weeksAgo: 0).map(\.id) == [Self.me, "u-dana"], "이번 주 순위가 서지 않았다(근무 큰 순)")
        #expect(Self.requests(harness, "team_requests").allSatisfy { $0.bodyText.contains("g-w") }, "소마(그룹원)의 가입 요청을 읽었다")
    }

    @Test("쓰기: 스위치는 team_set_my_prefs 키 하나 · 실패면 되돌림 · 그룹 설정은 team_update · 사람 신고는 kind profile + p_target_user")
    func writes() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_set_my_prefs"] = .json(#"{"status":"ok","prefs":{"notify_muted":true}}"#)
            $0["team_update"] = .json(#"{"status":"forbidden"}"#)
            $0["report_target"] = .json(#"{"status":"ok","report_id":"rep-1"}"#)
        }
        sync.apply(Self.decode(AppBootstrap.self, Self.groupBoot))
        #expect(await baseWaitUntil { groups.home("g-w") != nil })

        #expect(await groups.setSwitch("g-w", .notifyMuted, true))
        let prefs = try #require(Self.requests(harness, "team_set_my_prefs").last)
        #expect(prefs.bodyText.contains("\"notify_muted\":true") && !prefs.bodyText.contains("show_work"),
                "바꾸지 않은 키까지 보냈다(nil 칸은 빠져야 서버 값이 지켜진다)")

        #expect(!(await groups.setSwitch("g-w", .joinNeedsApproval, false)))
        #expect(groups.home("g-w")?.joinNeedsApproval == true, "forbidden 인데 스위치가 꺼진 채 남았다")
        #expect(Self.requests(harness, "team_update").last?.bodyText.contains("\"join_policy\":\"open\"") == true)

        #expect(await groups.report(.profile(userID: "u-dana"), reason: .harassment, detail: nil))
        let report = try #require(Self.requests(harness, "report_target").last?.bodyText)
        #expect(report.contains("\"p_kind\":\"profile\"") && report.contains("\"p_target_user\":\"u-dana\"") && report.contains("\"p_reason\":\"harassment\""))
        #expect(!report.contains("p_team_id"), "사람 신고에 그룹을 실었다")

        // 〔1.0.20 · 가이드라인 1.2〕 대화방 글 신고(길게 누르기 → [이 글 신고하기]): kind team_chat · p_ref 글 id · p_team_id 그 방.
        #expect(await groups.report(.chatMessage(groupID: "g-w", messageID: 4242), reason: .inappropriate, detail: nil))
        let chat = try #require(Self.requests(harness, "report_target").last?.bodyText)
        #expect(chat.contains("\"p_kind\":\"team_chat\"") && chat.contains("\"p_ref\":\"4242\"") && chat.contains("\"p_team_id\":\"g-w\""), "\(chat)")
    }

    @Test("대화방 [이 글 신고하기]: 남의 · 서버에 닿은 글에만 — 내 글 · 보내는 중(임시 음수 id) · 운영자가 가린 글 · 신고 문 닫힘은 없음 · 뷰가 그 규칙과 신고 시트를 쓴다")
    func chatReportEntry() throws {
        let other = GroupChatMessageState(id: 7, isMine: false, senderName: "다나", kind: .text("안녕"), sentAt: Date())
        #expect(GroupsRules.canReportMessage(other, canReport: true))
        #expect(!GroupsRules.canReportMessage(other, canReport: false))
        var mine = other; mine.isMine = true
        #expect(!GroupsRules.canReportMessage(mine, canReport: true))
        let pending = GroupChatMessageState(id: -3, isMine: false, senderName: "다나", kind: .text("x"), sentAt: Date(), isPending: true)
        #expect(!GroupsRules.canReportMessage(pending, canReport: true))
        var hidden = other; hidden.kind = .hiddenByOperator
        #expect(!GroupsRules.canReportMessage(hidden, canReport: true))
        var photo = other; photo.kind = .photo(nil, caption: nil)
        #expect(GroupsRules.canReportMessage(photo, canReport: true), "받은 사진을 신고할 수 없다")
        #expect(GroupsText.reportMessageAction == "이 글 신고하기")

        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        // 1.0.24: 문 판정은 `reportAction(_:)` 하나(iOS 컴파일러가 한 식을 못 잰다) · 글 말풍선 [신고]는 편집 메뉴(`reportTitle`) + 보이스오버 동작.
        #expect(view.contains("GroupsRules.canReportMessage(message,canReport:groups.canReport)?{reportMessageID=message.id}:nil"))
        #expect(view.contains("onReport:reportAction(message),"))
        #expect(view.contains("GroupReportSheet(groups:groups,target:.chatMessage(groupID:groupID,messageID:id))"))
        // 〔1.0.24 · A46〕 뒤에 `onHide:` 가 붙었다(그룹장 · 부그룹장 [가리기] — V1024ChatHideTests).
        // 〔1.0.25 · '@이름'〕 그 뒤에 부른 자리 · 이름 누름 · 테두리가 붙었다(V1025GroupChatMentionTests).
        // 〔1.0.27 · A06〕 신고는 덮개 카드 줄 · 보이스오버 동작이 같은 그룹 글자('이 글 신고하기' — `ChatPressRow.title(group: true)`).
        #expect(view.contains("$0.title(group:true)") && view.contains("Button(row.title(group:true),action:action(for:row))"), "그룹 신고 글자가 아니다")
        #expect(view.contains("case.report:returnonReport??{}"))
    }

    @Test("대화방: 열면 최근 쪽을 읽고 마지막 id 까지 읽음 · 보내면 서버 id 로 바뀜 · 실패면 느낌표 → 다시 보내기는 같은 uuid")
    func chatRoom() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_chat_unread"] = .json(Self.unread)
            $0["team_chat_page"] = .json("""
            {"status":"ok","items":[{"message_id":8,"from":{"user_id":"u-dana","display_name":"다나"},"body":"안녕","created_at":"2026-09-17T04:00:00Z"},
                                    {"message_id":9,"from":{"user_id":"u-minjun","display_name":"민준"},"photo":{"path":"p"},"created_at":"2026-09-17T05:00:00Z"}]}
            """)
            $0["team_chat_mark_read"] = .json(#"{"status":"ok"}"#)
            $0["team_chat_send"] = .json(#"{"status":"flood"}"#)
        }
        sync.apply(Self.decode(AppBootstrap.self, Self.groupBoot))
        #expect(await baseWaitUntil { groups.chatRow("g-w") != nil })

        await groups.loadRoom("g-w", markRead: true)
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 9])
        #expect(groups.chatRow("g-w")?.unread == 0)
        #expect(await baseWaitUntil { Self.requests(harness, "team_chat_mark_read").last?.bodyText.contains("\"p_up_to\":9") == true })

        #expect(await groups.send("g-w", text: " 금요일 3시! ", now: Date()))
        let failed = try #require(groups.roomMessages["g-w"]?.last)
        #expect(failed.sendFailed && !failed.isPending && failed.id < 0)
        let firstUUID = try #require(Self.requests(harness, "team_chat_send").last?.bodyText)

        harness.rpc.mutate { $0["team_chat_send"] = .json(#"{"status":"ok","message_id":10,"created_at":"2026-09-17T05:06:00Z"}"#) }
        await groups.resend("g-w", localID: failed.id)
        #expect(groups.roomMessages["g-w"]?.map(\.id) == [8, 9, 10])
        #expect(groups.roomMessages["g-w"]?.last?.isPending == false && groups.roomMessages["g-w"]?.last?.sendFailed == false)
        let second = try #require(Self.requests(harness, "team_chat_send").last?.bodyText)
        #expect(Self.clientID(firstUUID) == Self.clientID(second) && Self.clientID(second) != nil, "다시 보내기가 새 uuid 를 써 서버에 글이 두 번 들어갈 수 있다")

        // 최근 쪽을 다시 읽어도 아직 안 닿은 내 글(실패한 글)은 뒤에 남는다.
        harness.rpc.mutate { $0["team_chat_send"] = .json(#"{"status":"flood"}"#) }
        _ = await groups.send("g-w", text: "하나 더", now: Date())
        await groups.loadRoom("g-w", markRead: false)
        #expect(groups.roomMessages["g-w"]?.map(\.id).prefix(2) == [8, 9])
        #expect(groups.roomMessages["g-w"]?.last?.sendFailed == true, "다시 읽기가 보내지 못한 내 글을 지웠다")
    }

    @Test("신호: team_chat → 안 읽은 수 다시 읽기 · app_config → 부트 · team → 내 그룹(문이 닫혀 있으면 아무것도 안 읽음)")
    func signals() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(Self.teamMine)
            $0["team_chat_unread"] = .json(Self.unread)
        }
        let loginReads = Self.requests(harness, "team_mine").count
        sync.handle(.team)
        await baseYield(turns: 20)
        #expect(Self.requests(harness, "team_mine").count == loginReads, "문이 닫혀 있는데 그룹을 읽었다(legacy 서버에 헛조회)")

        sync.apply(Self.decode(AppBootstrap.self, Self.groupBoot))
        #expect(await baseWaitUntil { groups.items.count == 2 })
        harness.rpc.mutate { $0["team_chat_unread"] = .json(#"{"status":"ok","items":[{"team_id":"g-w","unread":7}]}"#) }
        sync.handle(.teamChat)
        #expect(await baseWaitUntil { groups.items.first { $0.id == "g-w" }?.chatUnread == 7 })
        #expect(groups.cards["g-w"]?.chatUnread == 7)
    }

    @Test("데모 앱 모델에는 서버 연결이 없다(데모는 화면 상태를 바로 넣는다) · 데모 아닌 모델엔 있다")
    func demoHasNoSync() async throws {
        try await baseWithDemoHost {
            let environment = try #require(MobileDemo.environment(arguments: ["-AingCheckDemo", "YES", "-AingCheckDemoRoute", "now"]))
            let model = MobileAppModel(environment: environment)
            #expect(model.groupsSync == nil)
        }
        let harness = PushHarness(label: "gsync-real")
        defer { harness.tearDown() }
        #expect(harness.model.groupsSync != nil)
    }

    private static func clientID(_ body: String) -> String? {
        guard let range = body.range(of: #""p_client_message_id":"([^"]+)""#, options: .regularExpression) else { return nil }
        return String(body[range])
    }
}
