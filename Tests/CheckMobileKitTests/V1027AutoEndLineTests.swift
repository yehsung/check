import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 기능 조사 12-18 13번 · 대표 #d_MUNlmJyt8KUW '지금 하기'〕 근무가 저절로 끝나면 지금 탭 근무 단추 아래 한 줄로 언제 · 왜.
/// 서버 계약 `.claude/server-13-autoend-1218/CONTRACT-last-auto-end.md`(`my_work_state.last_auto_end`) · 안드로이드 판 16 과 같은 글 · 규칙.
@MainActor
@Suite("1.0.27 — 근무 자동 종료 한 줄(last_auto_end) · 옛 응답 안전 · 근무 중 안 그림 · 자리비움 안내와 한 줄", .serialized)
struct V1027AutoEndLineTests {
    static func end(_ reason: String?, at raw: String = "2026-12-18T04:20:00+00:00") -> MyLastAutoEnd {
        MyLastAutoEnd(endedAt: ServerInstant(raw: raw), reason: reason)
    }

    private static func decode(_ json: String) throws -> MyWorkState {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(MyWorkState.self, from: Data(json.utf8))
    }

    /// 그룹원 현황 — 나는 `meWorking`.
    static func board(meWorking: Bool) -> MobileStubResponse {
        .json(#"""
        {"status":"ok","now":"2026-09-17T05:05:00Z",
         "team":{"team_id":"g-now","name":"지금 그룹","weekly_goal_hours":30,"member_count":2,"my_role":"member"},
         "members":[
          {"user_id":"u-me","display_name":"나","role":"member","work":{"visible":true,"is_working":\#(meWorking),"working_since":\#(meWorking ? "\"2026-09-17T04:20:00Z\"" : "null"),"today_seconds":600,"week_seconds":7200}},
          {"user_id":"u-mint","display_name":"민트","role":"member","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":3600}}]}
        """#)
    }

    static func myWork(lastAutoEnd: String?, working: Bool = false) -> MobileStubResponse {
        let tail = lastAutoEnd.map { #","last_auto_end":\#($0)"# } ?? ""
        let open = working ? #"{"id":"S-OPEN","started_at":"2026-09-17T04:00:00+00:00","source":"mac"}"# : "null"
        return .json(#"{"status":"ok","open_session":\#(open),"today_seconds":600,"week_seconds":7200,"presence":"\#(working ? "working" : "off_work")","stale":false\#(tail)}"#)
    }

    static let abandonedJSON = #"{"ended_at":"2026-09-17T04:20:00+00:00","reason":"abandoned"}"#

    private func groupServer(_ h: NowHarness, mine: MobileStubResponse, board: MobileStubResponse, myWork: MobileStubResponse) {
        h.server.override("rpc.app_bootstrap", V1021GroupNowTests.groupBoot)
        h.server.override("memberships", V1021GroupNowTests.denied)
        h.server.override("rpc.team_mine", mine)
        h.server.override("rpc.team_status_board", board)
        h.server.override("rpc.my_work_state", myWork)
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
    }

    private func launchGroup(_ h: NowHarness) async {
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
    }

    private func refreshed(_ h: NowHarness) async {
        h.store.refresh()
        await h.settle()
    }

    // MARK: - 순수

    @Test("글: 낱말 다섯(맥 0.4.8 과 같은 꼴) · 모르는 낱말 · 빈 낱말은 '저절로 끝났어요' · 칸 없음 · 시각 못 읽음은 안 그림")
    func lineText() {
        #expect(NowAutoEndText.line(Self.end("sleep")) == "잠자기로 13:20에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("away")) == "자리 비움으로 13:20에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("long_session")) == "장시간 미확인으로 13:20에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("abandoned")) == "연결이 끊겨 13:20에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("phone_no_reply")) == "확인 알림에 답이 없어 13:20에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("elsewhere")) == "13:20에 근무가 저절로 끝났어요")
        #expect(NowAutoEndText.line(Self.end(nil)) == "13:20에 근무가 저절로 끝났어요")
        #expect(NowAutoEndText.line(nil) == nil)
        #expect(NowAutoEndText.line(MyLastAutoEnd(endedAt: nil, reason: "sleep")) == nil)
        #expect(NowAutoEndText.line(Self.end("sleep", at: "어제")) == nil)
    }

    @Test("시각: KST 24시간 H:mm(앞 0 없음 — 안드로이드 · 앱의 다른 시각 줄과 같게) · 소수초 있는 꼴 · 다른 오프셋도 KST 로")
    func clockFormat() {
        #expect(NowAutoEndText.line(Self.end("sleep", at: "2026-12-18T00:05:00+00:00")) == "잠자기로 9:05에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("sleep", at: "2026-12-18T14:59:30.123456+00:00")) == "잠자기로 23:59에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("sleep", at: "2026-12-18T15:01:00+00:00")) == "잠자기로 0:01에 자동 종료됐어요")
        #expect(NowAutoEndText.line(Self.end("sleep", at: "2026-12-18T13:20:00+09:00")) == "잠자기로 13:20에 자동 종료됐어요")
    }

    @Test("디코드: 옛 응답(칸 없음) · null → nil · 객체 → 값 · 모양이 틀려도 my_work_state 는 산다(그 칸만 비움)")
    func decodeIsSafe() throws {
        let old = try Self.decode(#"{"status":"ok","open_session":null,"today_seconds":600,"week_seconds":7200,"presence":"off_work","stale":false}"#)
        #expect(old.lastAutoEnd == nil && old.todaySeconds == 600)
        let null = try Self.decode(#"{"status":"ok","presence":"off_work","last_auto_end":null}"#)
        #expect(null.lastAutoEnd == nil)
        let full = try Self.decode(#"{"status":"ok","presence":"off_work","last_auto_end":{"ended_at":"2026-12-18T04:20:00+00:00","reason":"sleep"}}"#)
        #expect(full.lastAutoEnd == Self.end("sleep"))
        let odd = try Self.decode(#"{"status":"ok","presence":"off_work","today_seconds":5,"last_auto_end":"sleep"}"#)
        #expect(odd.todaySeconds == 5 && NowAutoEndText.line(odd.lastAutoEnd) == nil)
        let oddFields = try Self.decode(#"{"status":"ok","presence":"off_work","last_auto_end":{"ended_at":12,"reason":["x"]}}"#)
        #expect(NowAutoEndText.line(oddFields.lastAutoEnd) == nil)
    }

    @Test("한 줄 차례: 근무 중이면 자동 종료 줄 없음 · 방금 누른 결과가 먼저 · 근무 안 함이면 자동 종료 · 무소속보다 앞")
    func noticeOrder() {
        let auto = "연결이 끊겨 13:20에 자동 종료됐어요"
        #expect(NowWorkLines.notice(hasNoTeam: false, working: true, origin: .mac, pushDenied: false, result: nil, autoEnd: auto) == nil)
        #expect(NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false, result: nil, autoEnd: auto)?.text == auto)
        #expect(NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false, result: NowText.workStopped, autoEnd: auto)?.text == NowText.workStopped)
        #expect(NowWorkLines.notice(hasNoTeam: true, working: false, origin: .unknown, pushDenied: false, result: nil, autoEnd: auto)?.text == auto)
        #expect(NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false, result: nil) == nil)
    }

    // MARK: - 스토어

    @Test("그룹원 · 근무 안 함: my_work_state 를 한 번 읽어 한 줄 · 60초 새로고침마다 다시 읽지 않는다 · 앞으로 오면 다시")
    func groupMemberOffWorkShowsLine() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: false), myWork: Self.myWork(lastAutoEnd: Self.abandonedJSON))
        await launchGroup(h)
        await refreshed(h)
        #expect(!h.store.isMyWorkOpen && h.store.showsWorkControl)
        #expect(h.store.autoEndLine == "연결이 끊겨 13:20에 자동 종료됐어요", "\(h.store.autoEndLine ?? "nil")")
        #expect(h.store.notice == nil, "자동 종료 읽기가 안내 줄을 세웠다")
        let first = h.requests("rpc.my_work_state").count
        #expect(first == 1, "그룹원 자동 종료 읽기 \(first)회")
        await refreshed(h)
        #expect(h.requests("rpc.my_work_state").count == first, "새로고침마다 my_work_state 를 다시 읽었다")
        await h.activate()
        #expect(h.requests("rpc.my_work_state").count == first + 1, "앞으로 와도 다시 읽지 않았다")
    }

    @Test("그룹원 · 근무 중: my_work_state 를 안 읽고 줄 없음 · 근무가 끝난 것을 보면 그때 읽어 줄이 선다")
    func groupMemberWorkingNoLineThenEnds() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: true), myWork: Self.myWork(lastAutoEnd: Self.abandonedJSON))
        await launchGroup(h)
        await refreshed(h)
        #expect(h.store.isMyWorkOpen)
        #expect(h.store.autoEndLine == nil)
        #expect(h.requests("rpc.my_work_state").isEmpty, "근무 중인데 자동 종료를 읽었다")

        h.server.override("rpc.team_status_board", Self.board(meWorking: false))
        h.store.groupBoardNeedsFetchForTests()
        await refreshed(h)
        #expect(!h.store.isMyWorkOpen)
        #expect(h.requests("rpc.my_work_state").count == 1, "근무가 끝난 것을 보고도 읽지 않았다")
        #expect(h.store.autoEndLine?.hasPrefix("연결이 끊겨 ") == true, "\(h.store.autoEndLine ?? "nil")")
    }

    @Test("옛 서버(칸 없음) · null: 아무것도 안 그림 · 근무 단추 아래 줄은 지금 그대로(없음)")
    func oldServerDrawsNothing() async throws {
        for body in [Self.myWork(lastAutoEnd: nil), Self.myWork(lastAutoEnd: "null")] {
            let h = NowHarness()
            groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: false), myWork: body)
            await launchGroup(h)
            await refreshed(h)
            #expect(h.store.lastAutoEnd == nil && h.store.autoEndLine == nil)
            #expect(NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false,
                                        result: h.store.visibleWorkNotice, autoEnd: h.store.autoEndLine) == nil)
            h.tearDown()
        }
    }

    @Test("그룹 없는 개인: 본 읽기(my_work_state)의 칸을 그대로 쓴다 · 근무 중 응답이면 줄 없음")
    func personalUsesSameRead() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: V1021GroupNowTests.noGroups, board: Self.board(meWorking: false), myWork: Self.myWork(lastAutoEnd: Self.abandonedJSON))
        await launchGroup(h)
        await refreshed(h)
        #expect(h.store.isPersonalInGroupMode)
        #expect(h.store.autoEndLine?.hasPrefix("연결이 끊겨 ") == true)

        h.server.override("rpc.my_work_state", Self.myWork(lastAutoEnd: Self.abandonedJSON, working: true))
        await refreshed(h)
        #expect(h.store.isMyWorkOpen && h.store.autoEndLine == nil, "근무 중인데 자동 종료 줄이 섰다")
    }

    @Test("폰이 짐작한 자리비움 마감 안내와 한 줄: 서버 줄이 있으면 서버 줄만 · 서버가 칸을 안 주면 지금 안내 그대로")
    func idleNoticeFoldsUnderServerLine() async throws {
        let touchIdle = MobileStubResponse.json(#"""
        {"status":"not_working","last":{"id":"S-IDLE","ended_at":"2026-09-17T04:20:00+00:00","reason":"idle"},"server_now":"2026-09-17T05:05:00+00:00"}
        """#)
        let phoneNoReply = #"{"ended_at":"2026-09-17T04:20:00+00:00","reason":"phone_no_reply"}"#
        for (server, expectsServerLine) in [(Self.myWork(lastAutoEnd: phoneNoReply), true), (Self.myWork(lastAutoEnd: nil), false)] {
            let h = NowHarness()
            groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: false), myWork: server)
            h.server.override("rpc.work_phone_touch", touchIdle)
            await launchGroup(h)
            await h.activate()
            await h.store.phoneTouchTask?.value
            await h.settle()
            let idle = try #require(h.store.workNotice, "전제: 자리비움 마감 안내가 섰다")
            #expect(idle.hasPrefix("앱을 오래 열지 않아"))
            let shown = NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false,
                                            result: h.store.visibleWorkNotice, autoEnd: h.store.autoEndLine)?.text
            if expectsServerLine {
                #expect(h.store.visibleWorkNotice == nil)
                #expect(shown?.hasPrefix("확인 알림에 답이 없어 ") == true, "\(shown ?? "nil")")
            } else {
                #expect(shown == idle, "옛 서버에서 지금 안내가 사라졌다: \(shown ?? "nil")")
            }
            h.tearDown()
        }
    }

    @Test("근무를 다시 시작하면 줄이 사라진다(누른 즉시) · 서버가 null 을 주면 사라진다")
    func lineGoesAwayOnStartOrNull() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: false), myWork: Self.myWork(lastAutoEnd: Self.abandonedJSON))
        await launchGroup(h)
        await refreshed(h)
        #expect(h.store.autoEndLine != nil)
        h.server.override("rpc.work_phone_start", V1021GroupNowTests.started)
        h.server.override("rpc.team_status_board", Self.board(meWorking: true))
        await h.store.clockIn()
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.autoEndLine == nil, "근무를 시작했는데 자동 종료 줄이 남았다")
        #expect(h.store.lastAutoEnd == nil, "근무 중을 보고도 지난 값을 들고 있다")

        // 다시 근무 안 함 + 서버 null → 줄 없음.
        h.server.override("rpc.team_status_board", Self.board(meWorking: false))
        h.server.override("rpc.my_work_state", Self.myWork(lastAutoEnd: "null"))
        h.store.groupBoardNeedsFetchForTests()
        await refreshed(h)
        #expect(!h.store.isMyWorkOpen && h.store.autoEndLine == nil)
    }

    // MARK: - 알림

    @Test("알림: data state=ended · sound · category 없음도 work_check → 지금 탭 · 받으면 자동 종료를 새로 읽는다")
    func endedPushOpensNow() async throws {
        let ended: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "근무를 끝냈어요", "body": "확인 알림에 답이 없어 13:20에 자동 종료됐어요"], "thread-id": "work-check"],
            "type": "work_check", "state": "ended", "session_id": "d0000000-0000-4000-8000-00000000a001",
            "ended_at": "2026-12-18T04:20:00+00:00",
        ]
        let payload = try #require(PushPayload(userInfo: ended), "state=ended 알림을 못 읽었다")
        #expect(payload.kind == .workCheck && payload.route == .now)
        let bare = try #require(PushPayload(userInfo: ["type": "work_check", "state": "something_new"]))
        #expect(bare.route == .now)

        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: V1021GroupNowTests.teamMine(), board: Self.board(meWorking: false), myWork: Self.myWork(lastAutoEnd: nil))
        await launchGroup(h)
        await refreshed(h)
        let before = h.requests("rpc.my_work_state").count
        h.server.override("rpc.my_work_state", Self.myWork(lastAutoEnd: #"{"ended_at":"2026-09-17T04:20:00+00:00","reason":"phone_no_reply"}"#))
        h.store.didReceiveWorkCheckPush()
        await h.settle()
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(h.requests("rpc.my_work_state").count == before + 1, "근무 확인 알림을 받고도 자동 종료를 다시 읽지 않았다")
        #expect(h.store.autoEndLine?.hasPrefix("확인 알림에 답이 없어 ") == true, "\(h.store.autoEndLine ?? "nil")")
    }

    // MARK: - 화면 배선(소스 계약)

    @Test("지금 탭 배선: 근무 단추 아래 한 줄에 서버 줄 · 보이는 결과(자리비움 접기)를 넘긴다")
    func nowTabWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(code.contains("result:store.visibleWorkNotice,autoEnd:store.autoEndLine"))
        #expect(!code.contains("result:store.workNotice)"), "지난 결과 글을 그대로 넘긴다")
    }
}

extension NowStore {
    /// 시험: 그룹 연결이 꽂아 둔 현황이 낡았다고 표시(근무가 다른 기기에서 바뀐 모양).
    func groupBoardNeedsFetchForTests() { groupBoardNeedsFetch = true }
}
