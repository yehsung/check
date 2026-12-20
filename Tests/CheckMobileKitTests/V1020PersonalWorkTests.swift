import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · GR-02 · PR-04 · 계약 §5 `work_phone_start` '팀 없이 시작' · §13-6 L `my_work_state`〕 group 모드 지금 탭.
///  - 든 그룹이 없는 개인: 꺼진 버튼 · 옛 팀 합류 카드가 아니라 혼자 근무한다(내 근무는 `my_work_state`, 목표 없음).
///  - 그룹이 있으면 상태 카드 목표 = 고른 그룹 목표, 연필은 그룹장 · 부그룹장만(그룹 목표 시트).
///  - legacy(켜는 날 전): 지금 그대로(무소속은 꺼진 버튼 + 합류 카드 · 연필은 누구나).
@MainActor
@Suite("1.0.20 — group 모드 개인 근무 · 그룹 목표", .serialized)
struct V1020PersonalWorkTests {
    static let groupID = "aaaaaaaa-0000-4000-8000-00000000000a"
    static let personalIdle = #"{"status":"ok","open_session":null,"today_seconds":600,"week_seconds":7200,"presence":"off_work","stale":false}"#
    static let started = #"""
    {"status":"ok","session":{"id":"s9","started_at":"2026-09-17T05:05:00+00:00","ended_at":null,"origin":"phone"},
     "server_now":"2026-09-17T05:05:00+00:00","check_after_seconds":9000,"grace_seconds":600}
    """#

    private func refreshed(_ h: NowHarness) async {
        h.store.refresh()
        await h.settle()
    }

    @Test("group 모드 · 그룹 없음: 내 근무를 my_work_state 로 읽어 카드(목표 없음) · 버튼이 켜지고 팀 없이 시작 · 위젯엔 지어낸 목표를 싣지 않는다")
    func personalCanWork() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("memberships", .json("[]"))
        h.server.override("rpc.my_work_state", .json(Self.personalIdle))
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
        await h.launch()
        h.model.groups.setVisible(true)
        await refreshed(h)

        #expect(h.store.hasNoTeam && h.store.isPersonalInGroupMode)
        #expect(!h.requests("rpc.my_work_state").isEmpty, "개인의 내 근무를 읽지 않았다")
        let card = try #require(h.store.myCard(now: h.clock.now))
        #expect(!card.hasGoal && !card.isWorking && card.todaySeconds == 600 && card.weekSeconds == 7200)
        #expect(card.weekLine == "이번 주 2.0시간", "\(card.weekLine)")
        #expect(h.store.showsWorkControl && !h.store.showsDisabledWorkControlForNoTeam, "개인에게 꺼진 버튼이 섰다")
        #expect(!h.store.canEditGoalHere, "개인에게 목표 연필이 섰다")

        h.server.override("rpc.work_phone_start", .json(Self.started))
        // 〔1.0.27 · 7번〕 시작 뒤 서버는 근무 중이라고 답한다 — 단추 아래 안내는 그 상태를 따른다(근무 안 함으로 읽히면 '시작했어요'를 걷는다).
        h.server.override("rpc.my_work_state", .json(#"{"status":"ok","open_session":{"id":"s9","started_at":"2026-09-17T05:05:00+00:00","source":"phone"},"today_seconds":600,"week_seconds":7200,"presence":"working","stale":false}"#))
        await h.store.clockIn()
        #expect(h.requests("rpc.work_phone_start").count == 1, "그룹 없는 개인의 시작이 나가지 않았다")
        #expect(h.store.workNotice == NowText.workStarted)
        await h.settle()
        // 〔1.0.24 · F10〕 목표는 지어내지 않되(0 · noGoal) '소속 없음'으로도 싣지 않는다 — 위젯이 오늘 · 이번 주를 그린다.
        let me = try #require(h.model.widgetSnapshots.current?.me)
        #expect(me != NowStore.widgetNoTeamMe, "혼자 근무하는 사람의 위젯에 '그룹에 들면 보여요'를 실었다")
        #expect(me.goalHours == 0 && me.noGoal == true, "목표 없는 개인에게 위젯 목표를 지어냈다: \(me)")
        #expect(me.todaySeconds >= 600 && me.weekSeconds >= 7200, "개인 카드의 오늘 · 이번 주가 위젯에 안 실렸다: \(me)")
    }

    @Test("개인 근무 중: 열린 세션 · 출처 · 받은 뒤 지난 시간을 센다 · 끊긴 세션은 멈춘 값 · 종료는 그 세션 id 로")
    func personalWorkingCounts() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("memberships", .json("[]"))
        h.server.override("rpc.my_work_state", .json(#"{"status":"ok","open_session":{"id":"S-OPEN","started_at":"2026-09-17T04:00:00+00:00","source":"mac"},"today_seconds":3600,"week_seconds":9000,"presence":"working","stale":false}"#))
        await h.launch()
        h.model.groups.setVisible(true)
        await refreshed(h)
        #expect(h.store.isMyWorkOpen && h.store.myWorkOrigin == .mac)
        let before = try #require(h.store.myCard(now: h.clock.now))
        let later = try #require(h.store.myCard(now: h.clock.now.addingTimeInterval(120)))
        #expect(later.todaySeconds == before.todaySeconds + 120 && later.stateText == NowText.workingOnMac)

        h.server.override("rpc.work_phone_stop", .json(#"{"status":"ok","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
        await h.store.clockOut()
        let stop = try #require(h.requests("rpc.work_phone_stop").first)
        #expect(stop.bodyText.contains("s-open"), "종료가 개인의 열린 세션 id 를 싣지 않았다: \(stop.bodyText)")
    }

    @Test("legacy 무소속은 지금 그대로: my_work_state 를 묻지 않고 · 꺼진 버튼 · 시작을 눌러도 요청 0 · '팀에 들어가면'")
    func legacyTeamlessUnchanged() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("memberships", .json("[]"))
        await h.launch()
        h.model.groups.setVisible(false)
        await refreshed(h)
        #expect(h.store.hasNoTeam && !h.store.isPersonalInGroupMode)
        #expect(h.requests("rpc.my_work_state").isEmpty)
        #expect(!h.store.showsWorkControl && h.store.showsDisabledWorkControlForNoTeam == h.store.phoneWorkAvailable)
        await h.store.clockIn()
        #expect(h.requests("rpc.work_phone_start").isEmpty && h.store.workNotice == NowText.workNeedsTeam)
        #expect(h.store.canEditGoalHere, "legacy 연필이 사라졌다")
    }

    @Test("group 모드 · 그룹 있음: 카드 목표 = 고른 그룹 목표 · 연필은 그룹장 · 부그룹장만 · 운영자 관리 그룹은 아님")
    func groupGoalOnCard() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        await h.launch()
        let groups = h.model.groups
        groups.setVisible(true)
        groups.apply(items: [GroupChipItem(id: Self.groupID, name: "주말 스터디", memberCount: 4)],
                     cards: [GroupCardState(groupID: Self.groupID, name: "주말 스터디", role: .member, memberCount: 4)])
        groups.applyHomes([GroupHomeState(groupID: Self.groupID, weeklyGoalHours: 15)])
        await refreshed(h)
        // 앱의 그룹 동기화가 늦게 끝나며 넣어 둔 그룹을 걷을 수 있다(전체 실행 부하) — 카드는 읽는 순간의 그룹 값을 쓰므로 바로 앞에 다시 놓는다.
        groups.setVisible(true)
        groups.apply(items: [GroupChipItem(id: Self.groupID, name: "주말 스터디", memberCount: 4)],
                     cards: [GroupCardState(groupID: Self.groupID, name: "주말 스터디", role: .member, memberCount: 4)])
        groups.applyHomes([GroupHomeState(groupID: Self.groupID, weeklyGoalHours: 15)])
        let card = try #require(h.store.myCard(now: h.clock.now))
        #expect(card.hasGoal && card.goalHours == 15, "고른 그룹 목표가 아니다: \(card.goalHours)")
        #expect(!h.store.canEditGoalHere, "일반 그룹원에게 연필이 섰다")
        groups.apply(items: [GroupChipItem(id: Self.groupID, name: "주말 스터디", memberCount: 4)],
                     cards: [GroupCardState(groupID: Self.groupID, name: "주말 스터디", role: .deputy, memberCount: 4)])
        #expect(h.store.canEditGoalHere)
        groups.apply(items: [GroupChipItem(id: Self.groupID, name: "소마", memberCount: 80)],
                     cards: [GroupCardState(groupID: Self.groupID, name: "소마", role: .owner, adminManaged: true, memberCount: 80)])
        #expect(!h.store.canEditGoalHere, "운영자 관리 그룹에 연필이 섰다")
    }

    @Test("소스 계약: 개인은 합류 카드 갈래로 가지 않음 · 연필은 canEditGoalHere · group 모드 연필은 그룹 목표 시트 · 버튼 잠금 · 이유 줄")
    func wiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("ifstore.hasNoTeam,!store.isPersonalInGroupMode{"))
        #expect(tab.contains("onEditGoal:store.canEditGoalHere?onEditGoal:nil"))
        #expect(tab.contains("ifstore.groupWording,letid=store.context.links.groups?.selectedID{goalGroupID=id}"))
        #expect(tab.contains("GroupGoalSheet(groups:groups,groupID:id)"))
        #expect(tab.contains(".disabled(store.isWorkBusy||(store.hasNoTeam&&!store.isPersonalInGroupMode))"))
        // 〔B4〕 이유 줄은 단추 아래 한 줄 판정(`NowWorkLines.notice`)이 낸다 — 개인(group 모드)은 무소속 줄을 받지 않는다.
        #expect(tab.contains("NowWorkLines.notice(hasNoTeam:store.hasNoTeam&&!store.isPersonalInGroupMode,"))
        #expect(NowWorkLines.notice(hasNoTeam: true, working: false, origin: .unknown, pushDenied: false, result: nil)?.text == NowText.workNeedsTeam)
        #expect(NowWorkOrigin(source: "phone") == .phone && NowWorkOrigin(source: "linux") == .unknown && NowWorkOrigin(source: nil) == .unknown)
    }
}
