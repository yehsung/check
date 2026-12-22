import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔종합 검토 12-23〕 그룹 없이 근무를 켜 둔 채 그룹에 들어가면 그다음 근무부터 [근무 종료]가 안 됐다.
/// 앱이 그룹에 들기 전에 받은 근무 번호(`personalWork`)를 계속 보내 서버가 mismatch 로 닫지 않았다.
@MainActor
@Suite("근무 종료 — 그룹에 들어간 뒤 · 근무가 바뀐 뒤", .serialized)
struct V1031WorkEndAfterJoinTests {
    private typealias G = V1021GroupNowTests

    private static func myWork(open id: String) -> MobileStubResponse {
        .json(#"{"status":"ok","open_session":{"id":"\#(id)","started_at":"2026-09-17T04:00:00+00:00","source":"phone"},"today_seconds":600,"week_seconds":7200,"presence":"working","stale":false}"#)
    }
    private static func session(_ id: String, status: String, ended: Bool = false) -> MobileStubResponse {
        .json(#"{"status":"\#(status)","session":{"id":"\#(id)","started_at":"2026-09-17T05:05:00+00:00","ended_at":\#(ended ? "\"2026-09-17T05:06:00+00:00\"" : "null"),"origin":"phone"},"server_now":"2026-09-17T05:06:00+00:00"}"#)
    }

    private func refreshed(_ h: NowHarness) async {
        h.store.refresh()
        await h.settle()
    }

    /// 그룹 없는 사람이 [근무 시작]을 눌러 s-old 로 근무 중이다.
    private func launchAlone(_ h: NowHarness) async {
        h.server.override("rpc.app_bootstrap", G.groupBoot)
        h.server.override("memberships", G.denied)
        h.server.override("rpc.team_mine", G.noGroups)
        h.server.override("rpc.my_work_state", G.personalIdle)
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null}"#))
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        await refreshed(h)
        h.server.override("rpc.work_phone_start", Self.session("s-old", status: "ok"))
        h.server.override("rpc.work_phone_touch", Self.session("s-old", status: "ok"))
        h.server.override("rpc.my_work_state", Self.myWork(open: "s-old"))
        await h.store.clockIn()
        await h.settle()
    }

    private func join(_ h: NowHarness, working: Bool) async {
        h.server.override("rpc.team_mine", G.teamMine())
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: working))
        await h.model.session.refreshProfile()   // 앱이 그룹에 들어간 직후 하는 읽기(내 그룹 목록)
        for _ in 0..<10 where h.store.isPersonalInGroupMode || h.store.isMyWorkOpen != working { await refreshed(h) }
        #expect(!h.store.isPersonalInGroupMode && h.store.isMyWorkOpen == working, "전제: 그룹에 들었다")
    }

    private func sentIDs(_ h: NowHarness) -> [String] {
        h.requests("rpc.work_phone_stop").map { request in
            let body = try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8)) as? [String: Any]
            return body?["p_session_id"] as? String ?? "없음"
        }
    }

    @Test("그룹 없이 근무 → 그룹에 들어감 → 끝냄 → 다시 시작: [근무 종료]는 지금 근무의 번호를 보낸다")
    func endsTheNextWorkAfterJoining() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        await launchAlone(h)
        #expect(h.store.isPersonalInGroupMode && h.store.isMyWorkOpen, "전제: 그룹 없이 근무 중")
        await join(h, working: true)

        h.server.override("rpc.work_phone_stop", Self.session("s-old", status: "ok", ended: true))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        await h.store.clockOut()
        await h.settle()
        h.server.override("rpc.work_phone_start", Self.session("s-new", status: "ok"))
        h.server.override("rpc.work_phone_touch", Self.session("s-new", status: "ok"))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: true))
        await h.store.clockIn()
        await h.settle()
        await h.store.clockOut()
        #expect(sentIDs(h) == ["s-old", "s-new"], "그룹에 들기 전 근무 번호를 보냈다: \(sentIDs(h))")
    }

    @Test("서버가 '다른 근무'라고 답하면 바로 닫지 않고 알린 뒤, 다시 누르면 그 답에 실린 지금 근무를 끝낸다")
    func secondPressEndsTheCurrentWork() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        await launchAlone(h)
        await join(h, working: true)
        h.server.override("rpc.work_phone_stop", Self.session("s-mac", status: "mismatch"))
        await h.store.clockOut()
        #expect(h.store.workNotice == NowText.workChanged)
        #expect(h.store.isMyWorkOpen, "닫히지 않은 근무를 끝난 것으로 보였다")
        #expect(h.requests("rpc.work_phone_stop").count == 1, "묻지 않고 다시 보냈다")
        h.server.override("rpc.work_phone_stop", Self.session("s-mac", status: "ok", ended: true))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        await h.store.clockOut()
        #expect(sentIDs(h).last == "s-mac", "답에 실린 지금 근무 번호를 쓰지 않았다: \(sentIDs(h))")
        #expect(h.store.workNotice == NowText.workStopped)
    }

    @Test("그룹이 없으면 지금처럼 내 근무 번호로 끝낸다")
    func aloneStillUsesMyWork() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        await launchAlone(h)
        h.server.override("rpc.work_phone_stop", Self.session("s-old", status: "ok", ended: true))
        await h.store.clockOut()
        #expect(sentIDs(h) == ["s-old"])
    }

    @Test("[근무도 끝내고 로그아웃]도 같다 — 바뀐 근무면 한 번 멈추고, 다시 누르면 지금 근무를 끝내고 나간다")
    func signOutEndsTheCurrentWorkOnSecondPress() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        await launchAlone(h)
        await join(h, working: true)
        h.model.context.links.now = h.store
        let me = h.model.me
        h.server.override("rpc.work_phone_stop", Self.session("s-mac", status: "mismatch"))
        await me.signOut(endingWork: true)
        #expect(h.model.session.isSignedIn && me.signOutNotice == MeText.signOutWorkStopFailed, "근무가 열린 채 로그아웃했다")
        h.server.override("rpc.work_phone_stop", Self.session("s-mac", status: "ok", ended: true))
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: false))
        await me.signOut(endingWork: true)
        #expect(sentIDs(h).last == "s-mac", "답에 실린 지금 근무 번호를 쓰지 않았다: \(sentIDs(h))")
        #expect(!h.model.session.isSignedIn)
    }
}
