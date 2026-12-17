import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 대표 12-11 "근무시작 버튼을 눌러도 근무시작 상태로 표시가 바로 안바뀌어"〕 #82D48453
///
/// 1.0.24 까지 group 모드 그룹원은 [근무 시작]을 눌러도 아래 안내만 '근무를 시작했어요'로 바뀌고 카드는 '근무 안 함' · 단추는 [근무 시작]
/// 그대로였다. 까닭: 시작 뒤 새로고침이 **그룹 연결이 앞서 꽂아 둔 그룹 현황(누르기 전 것)** 을 다시 썼다(`groupBoardMembers` — 새로 읽지
/// 않는다). 그 현황은 앱을 다시 열거나 · 당겨서 새로고침하거나 · 그룹 사실이 바뀐 신호가 와야 새로 받았다.
///
/// 고친 뒤 규칙
///  ① 누르는 즉시 카드 '근무 중' · 단추 [근무 끝내기](종료는 거꾸로) — 서버 답을 기다리지 않는다.
///  ② 서버가 실패 · 거절하면 누르기 전으로 되돌리고 안내 한 줄.
///  ③ 서버가 받았으면 그룹 현황을 **새로** 읽는다(받아 둔 현황을 다시 쓰지 않는다) — 그 뒤 60초 새로고침도 새 값을 쓴다.
///  ④ 답을 기다리는 동안 낡은 현황이 꽂혀도(그룹 연결) 누른 상태가 뒤집히지 않는다.
///  ⑤ 누른 즉시의 글은 서버 값이 와서 그릴 글과 같다 — 그룹원은 '근무 중'(그룹 현황 줄에 세션 id 가 없어 출처를 모른다 · 1.0.24 와 같은 글),
///     legacy · 개인은 '폰에서 근무 중'. 글이 두 번 바뀌지 않는다.
@MainActor
@Suite("1.0.25 — 근무 시작 · 종료를 누르면 카드와 단추가 바로 바뀐다", .serialized)
struct V1025WorkStartStateTests {
    static let groupID = "g-now"
    static let groupBoot = MobileStubResponse.json(
        #"{"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true},"release":{"terms_version":"2026-12-01"},"me":{"age_confirmed":true,"terms_version":"2026-12-01"}}"#)
    static let teamMine = MobileStubResponse.json(#"""
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-now","name":"지금 그룹","role":"owner","visibility":"private","join_policy":"open","admin_managed":false,
      "member_count":2,"weekly_goal_hours":30,"prefs":{"show_work":true}}],"requests_out":[]}
    """#)

    /// 고른 그룹 현황. 나: 오늘 10분 · 이번 주 2시간(쉬는 중) 또는 05:05 에 막 시작(근무 중) · 민트는 늘 근무 중. 기준 시각 2026-09-17 05:05Z.
    static func boardJSON(meWorking: Bool) -> String {
        let me = meWorking
            ? #"{"user_id":"u-me","display_name":"나","role":"owner","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T05:05:00Z","today_seconds":600,"week_seconds":7200}}"#
            : #"{"user_id":"u-me","display_name":"나","role":"owner","work":{"visible":true,"is_working":false,"today_seconds":600,"week_seconds":7200}}"#
        return #"""
        {"status":"ok","now":"2026-09-17T05:05:00Z",
         "team":{"team_id":"g-now","name":"지금 그룹","weekly_goal_hours":30,"member_count":2,"my_role":"owner"},
         "members":[\#(me),
          {"user_id":"u-mint","display_name":"민트","role":"member","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":3600}}]}
        """#
    }

    static let started = MobileStubResponse.json(#"""
    {"status":"ok","session":{"id":"s9","started_at":"2026-09-17T05:05:00+00:00","ended_at":null,"origin":"phone"},
     "server_now":"2026-09-17T05:05:00+00:00","check_after_seconds":9000,"grace_seconds":600}
    """#)
    static let stopped = MobileStubResponse.json(#"""
    {"status":"ok","session":{"id":"s9","started_at":"2026-09-17T05:05:00+00:00","ended_at":"2026-09-17T05:20:00+00:00","origin":"phone"},
     "server_now":"2026-09-17T05:20:00+00:00"}
    """#)

    /// 그룹 연결(`GroupsSync.applyDetail`)이 지금 탭에 꽂는 것과 같은 변환.
    static func members(meWorking: Bool) -> [TeamMemberStatus] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let board = try! decoder.decode(GroupBoard.self, from: Data(boardJSON(meWorking: meWorking).utf8))
        let boardNow = board.now?.date
        return (board.members ?? []).map { TeamMemberStatus(groupBoardMember: $0, boardNow: boardNow, isMe: $0.userId == NowStubServer.me) }
    }

    /// group 모드 그룹원 · 지금 탭을 한 번 읽고 · 그룹 연결이 고른 그룹 현황을 꽂아 둔 상태(대표 화면 그대로).
    private func groupMember(meWorking: Bool) async -> NowHarness {
        let h = NowHarness()
        h.server.override("rpc.app_bootstrap", Self.groupBoot)
        h.server.override("rpc.team_mine", Self.teamMine)
        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: meWorking)))
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        h.store.refresh()
        await h.settle()
        h.store.adoptGroupBoard(groupID: Self.groupID, members: Self.members(meWorking: meWorking), at: h.clock.now)
        return h
    }

    private func boardReads(_ h: NowHarness) -> Int { h.requests("rpc.team_status_board").count }

    // MARK: - ③ 서버가 받았으면 현황을 새로 읽는다

    @Test("그룹원 시작: 받아 둔 현황(근무 안 함)을 다시 쓰지 않고 새로 읽어 카드 '근무 중' · 단추 [근무 끝내기] — 60초 새로고침 뒤에도 그대로")
    func startRefetchesGroupBoard() async throws {
        let h = await groupMember(meWorking: false)
        defer { h.tearDown() }
        #expect(h.store.showsWorkControl && !h.store.isMyWorkOpen, "시작 전 모양이 아니다")
        #expect(h.store.myCard(now: h.clock.now)?.isWorking == false)

        let readsBefore = boardReads(h)
        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: true)))
        h.server.override("rpc.work_phone_start", Self.started)
        await h.store.clockIn()
        await h.settle()

        #expect(h.store.workNotice == NowText.workStarted, "\(h.store.workNotice ?? "nil")")
        #expect(boardReads(h) > readsBefore, "근무 시작 뒤 그룹 현황을 새로 읽지 않았다 — 누르기 전 현황을 다시 썼다")
        #expect(h.store.myStatus?.status == .working, "서버 값(현황의 내 줄)이 근무 중으로 바뀌지 않았다")
        #expect(h.store.isMyWorkOpen, "단추가 [근무 시작] 그대로다")
        #expect(h.store.myCard(now: h.clock.now)?.stateText == NowText.working,
                "카드가 '\(h.store.myCard(now: h.clock.now)?.stateText ?? "nil")'")
        #expect(h.store.pendingWork == nil, "새로 받은 서버 값이 있는데 누른 기록이 남았다")

        // 다음 60초 새로고침(그룹 연결이 새 현황을 아직 안 꽂았다) — 옛 현황으로 되돌아가면 안 된다.
        h.store.refresh()
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == true, "다음 새로고침이 누르기 전 현황으로 되돌렸다")
    }

    @Test("그룹원 종료: 받아 둔 현황(근무 중)을 다시 쓰지 않고 새로 읽어 카드 '근무 안 함' · 단추 [근무 시작]")
    func stopRefetchesGroupBoard() async throws {
        let h = await groupMember(meWorking: true)
        defer { h.tearDown() }
        #expect(h.store.isMyWorkOpen, "종료 전 모양이 아니다")

        let readsBefore = boardReads(h)
        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: false)))
        h.server.override("rpc.work_phone_stop", Self.stopped)
        await h.store.clockOut()
        await h.settle()

        #expect(h.store.workNotice == NowText.workStopped, "\(h.store.workNotice ?? "nil")")
        #expect(boardReads(h) > readsBefore, "근무 종료 뒤 그룹 현황을 새로 읽지 않았다")
        #expect(!h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == false, "종료했는데 카드가 근무 중 그대로다")
        h.store.refresh()
        await h.settle()
        #expect(!h.store.isMyWorkOpen, "다음 새로고침이 누르기 전 현황으로 되돌렸다")
    }

    // MARK: - ① 누르는 즉시

    @Test("시작을 누르면 서버 답 전에 '근무 중' · [근무 끝내기](스피너) — 오늘 누적이 이어서 센다 · 낡은 현황이 꽂혀도 안 뒤집힌다 · 답 뒤에도 같은 글")
    func startFlipsBeforeServerAnswers() async throws {
        let h = await groupMember(meWorking: false)
        defer { h.tearDown() }
        let before = try #require(h.store.myCard(now: h.clock.now))
        #expect(before.todaySeconds == 600 && !before.isWorking)

        h.server.override("rpc.work_phone_start", Self.started)
        let hold = BaseHold.rpc("work_phone_start", host: h.host)
        let pressed = h.clock.now
        let task = Task { await h.store.clockIn() }
        #expect(await hold.waitHeld())

        #expect(h.store.isWorkBusy)
        #expect(h.store.isMyWorkOpen, "누른 즉시 단추가 [근무 끝내기]로 바뀌지 않았다")
        let card = try #require(h.store.myCard(now: h.clock.now))
        #expect(card.isWorking && card.stateText == NowText.working, "누른 즉시 카드가 '\(card.stateText)'")
        #expect(card.sessionStartedAt == pressed)
        h.clock.advance(5)
        #expect(h.store.myCard(now: h.clock.now)?.todaySeconds == 605, "오늘 누적이 누른 때부터 이어 세지 않는다")
        #expect(h.store.myCard(now: h.clock.now)?.weekSeconds == 7205)

        // 답을 기다리는 동안 그룹 연결이 누르기 전 현황을 다시 꽂았다 — 뒤집히면 안 된다.
        h.store.adoptGroupBoard(groupID: Self.groupID, members: Self.members(meWorking: false), at: h.clock.now)
        #expect(h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == true, "낡은 현황이 누른 상태를 뒤집었다")

        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: true)))
        hold.release()
        await task.value
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.workNotice == NowText.workStarted)
        #expect(h.store.myStatus?.status == .working, "답 뒤 서버 값으로 넘어가지 않았다")
        #expect(h.store.pendingWork == nil)
        #expect(h.store.myCard(now: h.clock.now)?.stateText == NowText.working, "누른 즉시의 글과 서버 값의 글이 다르다")
    }

    @Test("종료를 누르면(확인 뒤) 서버 답 전에 '근무 안 함' · [근무 시작] — 오늘 누적은 누른 때에서 멈춘다")
    func stopFlipsBeforeServerAnswers() async throws {
        let h = await groupMember(meWorking: true)
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_stop", Self.stopped)
        let hold = BaseHold.rpc("work_phone_stop", host: h.host)
        let task = Task { await h.store.clockOut() }
        #expect(await hold.waitHeld())

        #expect(!h.store.isMyWorkOpen, "누른 즉시 단추가 [근무 시작]으로 바뀌지 않았다")
        let card = try #require(h.store.myCard(now: h.clock.now))
        #expect(!card.isWorking && card.stateText == NowText.notWorking)
        let frozen = card.todaySeconds
        h.clock.advance(30)
        #expect(h.store.myCard(now: h.clock.now)?.todaySeconds == frozen, "끝냈는데 오늘 누적이 계속 센다")

        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: false)))
        hold.release()
        await task.value
        await h.settle()
        #expect(!h.store.isMyWorkOpen && h.store.workNotice == NowText.workStopped)
    }

    // MARK: - ② 실패하면 되돌린다

    @Test("시작이 망 끊김으로 실패: 누른 동안 '근무 중'이었다가 되돌아가고 안내 한 줄")
    func startNetworkFailureReverts() async throws {
        let h = await groupMember(meWorking: false)
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_start", .networkFailure())
        let hold = BaseHold.rpc("work_phone_start", host: h.host)
        let task = Task { await h.store.clockIn() }
        #expect(await hold.waitHeld())
        #expect(h.store.isMyWorkOpen, "누른 즉시 바뀌지 않았다")
        hold.release()
        await task.value
        await h.settle()

        #expect(!h.store.isMyWorkOpen, "실패했는데 [근무 끝내기]가 남았다")
        #expect(h.store.myCard(now: h.clock.now)?.isWorking == false, "실패했는데 카드가 근무 중이다")
        #expect(h.store.workNotice == MobileSessionText.network, "\(h.store.workNotice ?? "nil")")
        #expect(!h.store.isWorkBusy)
    }

    @Test("시작을 서버가 거절(그룹 없음 · 모르는 답): 되돌리고 그 안내")
    func startRefusalReverts() async throws {
        let h = await groupMember(meWorking: false)
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_start", .json(#"{"status":"no_team"}"#))
        await h.store.clockIn()
        await h.settle()
        #expect(!h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == false)
        #expect(h.store.workNotice == NowText.workNeedsTeam, "\(h.store.workNotice ?? "nil")")

        h.server.override("rpc.work_phone_start", .json(#"{"status":"weird"}"#))
        await h.store.clockIn()
        await h.settle()
        #expect(!h.store.isMyWorkOpen)
        #expect(h.store.workNotice == NowText.startFailed, "\(h.store.workNotice ?? "nil")")
    }

    @Test("종료가 실패: 누른 동안 '근무 안 함'이었다가 근무 중으로 되돌아가고 안내 한 줄 · 세션이 바뀐(mismatch) 답도 되돌린다")
    func stopFailureReverts() async throws {
        let h = await groupMember(meWorking: true)
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_stop", .networkFailure())
        let hold = BaseHold.rpc("work_phone_stop", host: h.host)
        let task = Task { await h.store.clockOut() }
        #expect(await hold.waitHeld())
        #expect(!h.store.isMyWorkOpen, "누른 즉시 바뀌지 않았다")
        hold.release()
        await task.value
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == true, "실패했는데 근무 안 함으로 남았다")
        #expect(h.store.workNotice == MobileSessionText.network, "\(h.store.workNotice ?? "nil")")

        h.server.override("rpc.work_phone_stop", .json(#"{"status":"mismatch","session":{"id":"s5"}}"#))
        await h.store.clockOut()
        await h.settle()
        #expect(h.store.isMyWorkOpen, "mismatch(다른 기기가 바꿈)인데 근무 안 함으로 남았다")
        #expect(h.store.workNotice == NowText.workChanged)
    }

    // MARK: - 옛 서버(legacy)도 같은 즉시 반응

    @Test("legacy 팀원 시작: 서버 답 전에 '근무 중' · 답 뒤 팀 상태를 다시 읽어 서버 값으로")
    func legacyStartFlipsImmediately() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("work_statuses", .json(NowHarness.idleStatuses))
        h.server.override("work_sessions.active", .json("[]"))
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null}"#))
        await h.launch()
        h.store.refresh()
        await h.settle()
        #expect(h.store.showsWorkControl && !h.store.isMyWorkOpen)

        h.server.override("rpc.work_phone_start", Self.started)
        let hold = BaseHold.rpc("work_phone_start", host: h.host)
        let task = Task { await h.store.clockIn() }
        #expect(await hold.waitHeld())
        #expect(h.store.isMyWorkOpen && h.store.myCard(now: h.clock.now)?.isWorking == true, "legacy 도 누른 즉시 바뀌어야 한다")
        #expect(h.store.myCard(now: h.clock.now)?.stateText == NowText.workingOnPhone)

        h.server.override("work_statuses", .json(NowHarness.statuses(meSeen: "2026-09-17T05:05:00Z")))
        h.server.override("work_sessions.active", .json(#"[{"id":"s9","user_id":"u-me","started_at":"2026-09-17T05:05:00Z","ended_at":null}]"#))
        hold.release()
        await task.value
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.myStatus?.status == .working)
        #expect(h.store.pendingWork == nil)
        #expect(h.store.myCard(now: h.clock.now)?.stateText == NowText.workingOnPhone, "답 뒤 글이 바뀌었다")
    }

    // MARK: - 앱을 열 때 신호가 카드와 다른 근무를 알려 줌

    @Test("그룹원: 앱을 열 때 생존 신호가 '맥에서 근무 중'을 알려 주면 받아 둔 현황(근무 안 함)을 버리고 새로 읽는다")
    func touchRevealingWorkRefetchesBoard() async throws {
        let h = await groupMember(meWorking: false)
        defer { h.tearDown() }
        #expect(!h.store.isMyWorkOpen)
        h.server.override("rpc.team_status_board", .json(Self.boardJSON(meWorking: true)))
        h.server.override("rpc.work_phone_touch", .json(#"""
        {"status":"ok","session":{"id":"s1","started_at":"2026-09-17T05:00:00+00:00","ended_at":null,"origin":"mac"},
         "server_now":"2026-09-17T05:05:00+00:00"}
        """#))
        let readsBefore = boardReads(h)
        h.store.touchPhoneWorkIfNeeded(minimumInterval: 0)
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(boardReads(h) > readsBefore, "신호가 근무를 알려 줬는데 받아 둔 현황을 다시 썼다")
        #expect(h.store.isMyWorkOpen, "맥에서 연 근무가 카드에 안 섰다")
    }
}
