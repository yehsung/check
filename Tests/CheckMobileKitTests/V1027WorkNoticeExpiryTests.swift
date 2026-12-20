import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 기능 조사 12-18 7번 · 대표 #d_WJWEMxsoQfXr '지금 하기'〕 근무 단추 아래 안내('근무를 시작했어요' 등)가 근무가 끝난 뒤
/// (맥에서 끝낸 경우 포함)나 다음 날까지 남지 않는다. 13번 자동 종료 줄과 같은 한 줄 자리 — 지난 안내가 걷히면 그 자리에 자동 종료 줄이 선다.
@MainActor
@Suite("1.0.27 — 근무 단추 아래 지난 안내 걷기(근무 상태 바뀜 · KST 날 바뀜) · 자동 종료 줄과 한 줄", .serialized)
struct V1027WorkNoticeExpiryTests {
    private func groupServer(_ h: NowHarness, meWorking: Bool, myWork: MobileStubResponse = V1027AutoEndLineTests.myWork(lastAutoEnd: nil)) {
        h.server.override("rpc.app_bootstrap", V1021GroupNowTests.groupBoot)
        h.server.override("memberships", V1021GroupNowTests.denied)
        h.server.override("rpc.team_mine", V1021GroupNowTests.teamMine())
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: meWorking))
        h.server.override("rpc.my_work_state", myWork)
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
    }

    private func launch(_ h: NowHarness) async {
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        h.store.refresh()
        await h.settle()
    }

    private func line(_ h: NowHarness) -> String? {
        NowWorkLines.notice(hasNoTeam: false, working: h.store.isMyWorkOpen, origin: h.store.myWorkOrigin, pushDenied: false,
                            result: h.store.visibleWorkNotice, autoEnd: h.store.autoEndLine)?.text
    }

    // MARK: - 순수

    @Test("지난 글: 근무 상태가 바뀜(근무 중 ↔ 근무 안 함) · KST 날이 바뀜 — 같은 상태 · 같은 날이면 그대로")
    func staleRule() {
        let at = MobileClock.demoInstant   // 14:05 KST
        let started = NowWorkNoticeEntry(text: NowText.workStarted, at: at, working: true)
        #expect(!NowWorkNoticeRules.isStale(started, workingNow: true, now: at.addingTimeInterval(3 * 3600)))
        #expect(NowWorkNoticeRules.isStale(started, workingNow: false, now: at.addingTimeInterval(60)), "맥에서 끝났는데 '시작했어요'가 남는다")
        let stopped = NowWorkNoticeEntry(text: NowText.workStopped, at: at, working: false)
        #expect(!NowWorkNoticeRules.isStale(stopped, workingNow: false, now: at.addingTimeInterval(9 * 3600 + 54 * 60)), "같은 날(23:59 KST)")
        #expect(NowWorkNoticeRules.isStale(stopped, workingNow: false, now: at.addingTimeInterval(9 * 3600 + 56 * 60)), "다음 날(0:01 KST)인데 남는다")
        #expect(NowWorkNoticeRules.isStale(stopped, workingNow: true, now: at.addingTimeInterval(60)), "다른 기기에서 시작했는데 '끝냈어요'가 남는다")
    }

    // MARK: - 스토어

    @Test("폰에서 시작 → '근무를 시작했어요' · 맥에서 끝냄(현황이 근무 안 함) → 안내가 걷히고 그 자리에 자동 종료 줄")
    func startedNoticeClearsWhenWorkEndsElsewhere() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, meWorking: false)
        await launch(h)
        h.server.override("rpc.work_phone_start", V1021GroupNowTests.started)
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: true))
        await h.store.clockIn()
        await h.settle()
        #expect(h.store.isMyWorkOpen)
        #expect(line(h) == NowText.workStarted, "\(line(h) ?? "nil")")
        #expect(h.store.workNoticeEntry?.working == true, "시작 성공 안내는 '근무 중'의 글이다(안드로이드와 같은 갈래)")

        // 맥(또는 서버)이 근무를 끝냈다 — 다음 새로고침이 근무 안 함을 본다.
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        h.server.override("rpc.my_work_state", V1027AutoEndLineTests.myWork(lastAutoEnd: V1027AutoEndLineTests.abandonedJSON))
        h.store.groupBoardNeedsFetchForTests()
        h.store.refresh()
        await h.settle()
        #expect(!h.store.isMyWorkOpen)
        #expect(h.store.workNotice == nil, "지난 안내가 남았다: \(h.store.workNotice ?? "nil")")
        #expect(line(h) == "연결이 끊겨 13:20에 자동 종료됐어요", "\(line(h) ?? "nil")")
    }

    @Test("'근무를 끝냈어요'는 같은 날엔 남고 · KST 자정을 넘기면 화면에서 걷힌다(새로고침이 상태도 비운다)")
    func stoppedNoticeExpiresNextDay() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, meWorking: true)
        await launch(h)
        #expect(h.store.isMyWorkOpen)
        h.server.override("rpc.work_phone_stop", .json(#"""
        {"status":"ok","session":{"id":"s1","started_at":"2026-09-17T04:20:00+00:00","ended_at":"2026-09-17T05:05:00+00:00","origin":"mac"},
         "server_now":"2026-09-17T05:05:00+00:00","wallet":null}
        """#))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        await h.store.clockOut()
        await h.settle()
        #expect(!h.store.isMyWorkOpen)
        #expect(h.store.visibleWorkNotice == NowText.workStopped, "\(h.store.visibleWorkNotice ?? "nil")")
        #expect(h.store.workNoticeEntry?.working == false, "끝냄 안내는 '근무 안 함'의 글이다(안드로이드와 같은 갈래)")

        h.clock.advance(5 * 3600)   // 19:05 KST — 같은 날
        h.store.refresh()
        await h.settle()
        #expect(h.store.visibleWorkNotice == NowText.workStopped)

        h.clock.advance(5 * 3600)   // 0:05 KST — 다음 날
        #expect(h.store.visibleWorkNotice == nil, "다음 날인데 어제 안내가 보인다")
        h.store.refresh()
        await h.settle()
        #expect(h.store.workNotice == nil)
    }

    @Test("자리비움 마감 안내는 '근무 안 함'의 글 — 카드가 아직 근무 중일 때 섰어도 다음 새로고침(근무 안 함)에 걷히지 않는다")
    func idleNoticeSurvivesTheCatchUpRefresh() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, meWorking: true)
        await launch(h)
        #expect(h.store.isMyWorkOpen)
        h.server.override("rpc.work_phone_touch", .json(#"""
        {"status":"not_working","last":{"id":"S-IDLE-7","ended_at":"2026-09-17T04:20:00+00:00","reason":"idle"},"server_now":"2026-09-17T05:05:00+00:00"}
        """#))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        h.store.touchPhoneWorkIfNeeded(minimumInterval: 0)
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(!h.store.isMyWorkOpen)
        #expect(h.store.visibleWorkNotice?.hasPrefix("앱을 오래 열지 않아") == true, "\(h.store.visibleWorkNotice ?? "nil")")
    }

    @Test("소스 계약: 스토어가 새로고침 끝에 지난 안내를 걷는다 · 화면은 보이는 글만 넘긴다")
    func wiring() throws {
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowStore.swift").filter { !$0.isWhitespace }
        let expire = try #require(store.range(of: "expireWorkNoticeIfStale()"), "새로고침이 지난 안내를 걷지 않는다")
        let finish = try #require(store.range(of: "notice=Self.notice(for:failures)"))
        #expect(expire.lowerBound < finish.lowerBound, "새로고침 끝이 아닌 자리에서 걷는다")
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("result:store.visibleWorkNotice"))
    }
}
