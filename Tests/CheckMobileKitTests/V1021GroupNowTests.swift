import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.21 · 대표 #d_5wgKMze9n56e "지금 서버에서 바로 풀고, 아이폰 다음 판에서 앱도 고치기"〕 12-01 켠 뒤 group 모드 지금 탭.
///
/// 1.0.20(build 36)은 group 모드에서도 지금 탭을 새로 고칠 때마다 옛 소속(`memberships?select=…,teams(…)`)을 읽었다. 켜기가 teams 를
/// 닫자 403 이 와서 소속을 잃고 '불러오지 못했어요' + 근무 시작 · 종료 버튼이 사라졌다(그룹원 · 개인 둘 다 — 인계
/// `mac/HANDOFF-switch-denials-1201.md`). 1.0.21 은 group 모드에서 옛 팀 읽기 · 회수된 함수를 부르지 않는다:
///  - 소속 = 내 그룹(`team_mine`), 현황 = 고른 그룹 `team_status_board`(그룹 연결이 꽂기 전이면 직접 한 번).
///  - 목표 연필 = 그룹 목표 쓰기(`team_update`), 설정 초대 코드 · 옛 팀 리그는 부르지 않는다.
/// 서버가 teams 를 다시 닫아도(memberships 403) 버튼이 선다는 것을 403 스텁으로 못 박는다.
@MainActor
@Suite("1.0.21 — group 모드 지금 탭은 옛 팀 읽기 없이 근무 버튼이 선다", .serialized)
struct V1021GroupNowTests {
    static let groupID = "g-now"
    static let denied = MobileStubResponse.json(
        #"{"code":"42501","details":null,"hint":null,"message":"permission denied for table teams"}"#, status: 403)
    static let groupBoot = MobileStubResponse.json(
        #"{"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true},"release":{"terms_version":"2026-12-01"},"me":{"age_confirmed":true,"terms_version":"2026-12-01"}}"#)
    static func teamMine(role: String = "member") -> MobileStubResponse {
        .json(#"""
        {"status":"ok","mode":"group","teams":[
         {"team_id":"\#(groupID)","name":"지금 그룹","role":"\#(role)","visibility":"private","join_policy":"open","admin_managed":false,
          "member_count":2,"weekly_goal_hours":30,"prefs":{"show_work":true}}],"requests_out":[]}
        """#)
    }
    static let noGroups = MobileStubResponse.json(#"{"status":"ok","mode":"group","teams":[],"requests_out":[]}"#)
    /// 나는 쉬는 중 · 민트는 근무 중(기준 시각 2026-09-17 05:05Z).
    static let board = MobileStubResponse.json(#"""
    {"status":"ok","now":"2026-09-17T05:05:00Z",
     "team":{"team_id":"g-now","name":"지금 그룹","weekly_goal_hours":30,"member_count":2,"my_role":"member"},
     "members":[
      {"user_id":"u-me","display_name":"나","role":"member","work":{"visible":true,"is_working":false,"today_seconds":600,"week_seconds":7200}},
      {"user_id":"u-mint","display_name":"민트","role":"member","work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":3600}}]}
    """#)
    static let personalIdle = MobileStubResponse.json(
        #"{"status":"ok","open_session":null,"today_seconds":600,"week_seconds":7200,"presence":"off_work","stale":false}"#)
    static let started = MobileStubResponse.json(#"""
    {"status":"ok","session":{"id":"s9","started_at":"2026-09-17T05:05:00+00:00","ended_at":null,"origin":"phone"},
     "server_now":"2026-09-17T05:05:00+00:00","check_after_seconds":9000,"grace_seconds":600}
    """#)
    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    /// 켠 뒤 회수된 옛 함수 · 옛 팀 읽기 — group 모드에서 한 번도 나가면 안 된다.
    static let legacyOnly = ["memberships", "rpc.my_team_invite_code", "rpc.set_team_weekly_goal", "rpc.team_weekly_leaderboard"]

    /// 켠 뒤 서버: group 부트 · 옛 소속 읽기는 403(서버가 teams 를 다시 닫은 모양).
    private func groupServer(_ h: NowHarness, mine: MobileStubResponse) {
        h.server.override("rpc.app_bootstrap", Self.groupBoot)
        h.server.override("memberships", Self.denied)
        h.server.override("rpc.team_mine", mine)
        h.server.override("rpc.team_status_board", Self.board)
        h.server.override("rpc.my_work_state", Self.personalIdle)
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

    private func legacyCalls(_ h: NowHarness) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: Self.legacyOnly.map { ($0, h.requests($0).count) }).filter { $0.value > 0 }
    }

    // MARK: - 순수

    @Test("내 그룹 → 지금 탭 소속: 고른 그룹이 있으면 그것 · 없으면 처음 든 그룹 · 빈 칸은 프로필과 같은 기본값 · 그룹 0개면 개인(nil)")
    func membershipFromList() throws {
        let list = try Self.decode(GroupList.self, Data(#"""
        {"status":"ok","mode":"group","teams":[
          {"team_id":"g-a","name":"가","role":"owner","weekly_goal_hours":12},
          {"team_id":"g-b","name":null,"role":null,"weekly_goal_hours":null}]}
        """#.utf8))
        #expect(NowStore.membership(from: list, preferring: "g-b")
                == NowMembership(teamID: "g-b", teamName: "팀", goalHours: TeamWeeklyGoal.defaultGoalHours, role: "member"))
        #expect(NowStore.membership(from: list, preferring: "g-gone") == NowMembership(teamID: "g-a", teamName: "가", goalHours: 12, role: "owner"))
        #expect(NowStore.membership(from: list, preferring: nil)?.teamID == "g-a")
        let empty = try Self.decode(GroupList.self, Data(#"{"status":"ok","mode":"group","teams":[]}"#.utf8))
        #expect(NowStore.membership(from: empty, preferring: "g-a") == nil)
    }

    // MARK: - group 모드

    @Test("그룹원 · 옛 소속 읽기 403: 소속은 내 그룹에서 · 현황은 그룹 현황 · 안내 없음 · 근무 버튼이 서고 시작이 나간다 · 옛 읽기 0회")
    func memberWorksWithoutLegacyReads() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: Self.teamMine())
        await launchGroup(h)
        await refreshed(h)

        #expect(h.store.membership?.teamID == Self.groupID, "소속을 내 그룹에서 세우지 않았다: \(String(describing: h.store.membership))")
        #expect(!h.store.hasNoTeam && h.store.notice == nil, "안내가 떴다: \(h.store.notice ?? "nil")")
        #expect(h.store.teamLoadState == .loaded, "내 카드 자리가 \(h.store.teamLoadState)")
        #expect(h.store.showsWorkControl, "근무 시작 · 종료 버튼이 사라졌다")
        #expect(!h.store.isMyWorkOpen)
        #expect(h.store.workingPeople(now: h.clock.now).map(\.id).contains(NowStubServer.mint), "그룹 현황 명단을 쓰지 않았다")
        #expect(h.requests("work_statuses").isEmpty, "group 모드에서 옛 팀 상태 GET 을 불렀다")

        h.server.override("rpc.work_phone_start", Self.started)
        // 〔1.0.27 · 7번〕 시작 뒤 현황은 나를 근무 중으로 준다 — 단추 아래 안내는 그 상태를 따른다.
        h.server.override("rpc.team_status_board", V1027AutoEndLineTests.board(meWorking: true))
        await h.store.clockIn()
        #expect(h.requests("rpc.work_phone_start").count == 1, "그룹원의 근무 시작이 나가지 않았다")
        #expect(h.store.workNotice == NowText.workStarted, "\(h.store.workNotice ?? "nil")")
        await h.settle()
        #expect(legacyCalls(h).isEmpty, "group 모드에서 옛 팀 읽기 · 회수된 함수를 불렀다: \(legacyCalls(h))")
    }

    @Test("그룹 없는 개인 · 옛 소속 읽기 403: 그룹 화면 문이 열리기 전에도 개인 — 내 근무를 읽고 버튼이 선다(꺼진 '팀에 들어가면' 아님) · 옛 읽기 0회")
    func personalWorksWithoutLegacyReads() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: Self.noGroups)
        await launchGroup(h)
        h.model.groups.setVisible(false)   // 문이 아직 안 열린 순간(부트 답을 화면에 놓기 전)도 같은 결과여야 한다
        await refreshed(h)

        #expect(h.store.hasNoTeam && h.store.isPersonalInGroupMode, "개인으로 서지 않았다")
        #expect(h.store.notice == nil, "안내가 떴다: \(h.store.notice ?? "nil")")
        #expect(!h.requests("rpc.my_work_state").isEmpty, "개인의 내 근무를 읽지 않았다")
        #expect(h.store.showsWorkControl && !h.store.showsDisabledWorkControlForNoTeam, "개인에게 버튼이 서지 않았다")
        h.server.override("rpc.work_phone_start", Self.started)
        await h.store.clockIn()
        #expect(h.requests("rpc.work_phone_start").count == 1, "개인의 근무 시작이 나가지 않았다")
        await h.settle()
        #expect(legacyCalls(h).isEmpty, "group 모드에서 옛 팀 읽기 · 회수된 함수를 불렀다: \(legacyCalls(h))")
    }

    @Test("내 그룹 읽기가 실패하면 '불러오지 못했어요'(당겨서 다시) · 옛 소속 읽기로 접지 않는다 · 다음 새로고침에 돌아온다")
    func groupListFailureShowsRetryNotLegacy() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: .json(#"{"message":"boom"}"#, status: 500))
        await launchGroup(h)
        await refreshed(h)
        #expect(h.store.notice == NowText.loadFailed, "\(h.store.notice ?? "nil")")
        #expect(legacyCalls(h).isEmpty, "그룹 읽기가 실패하자 옛 길로 접었다: \(legacyCalls(h))")

        h.server.override("rpc.team_mine", Self.teamMine())
        await refreshed(h)
        #expect(h.store.notice == nil && h.store.showsWorkControl, "다시 읽어도 돌아오지 않았다")
    }

    @Test("그룹장 목표 연필: 그룹 목표 쓰기(team_update)로 저장 · 옛 set_team_weekly_goal 은 안 부른다")
    func goalSavesThroughGroupWrite() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: Self.teamMine(role: "owner"))
        h.server.override("rpc.team_update", .json(#"{"status":"ok","team":{"team_id":"g-now","weekly_goal_hours":25}}"#))
        await launchGroup(h)
        let sync = try #require(h.model.groupsSync)
        if h.model.groups.selectedCard == nil {
            sync.applyGroups(try Self.decode(GroupList.self, Data(Self.teamMine(role: "owner").body)), unread: nil)
        }
        #expect(h.model.groups.selectedID == Self.groupID)
        h.model.groups.setVisible(true)
        await refreshed(h)
        #expect(h.store.canEditGoalHere, "전제: 그룹장에게 연필")

        #expect(await h.store.saveGoal(hours: 25))
        #expect(h.requests("rpc.team_update").count == 1, "그룹 목표 쓰기가 나가지 않았다")
        #expect(h.store.membership?.goalHours == 25 && h.store.goalNotice == nil)
        #expect(legacyCalls(h).isEmpty, "group 모드에서 옛 팀 읽기 · 회수된 함수를 불렀다: \(legacyCalls(h))")
    }

    @Test("설정 · 순위: group 모드에서는 옛 팀 초대 코드 · 옛 팀 리그를 부르지 않는다")
    func settingsAndLeagueSkipRevokedCalls() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, mine: Self.teamMine())
        await launchGroup(h)
        await h.model.me.loadSettings()
        await h.model.rankings.loadLeague()
        #expect(h.requests("rpc.my_team_invite_code").isEmpty, "설정이 회수된 초대 코드 함수를 불렀다")
        #expect(h.requests("rpc.team_weekly_leaderboard").isEmpty, "순위가 회수된 팀 리그 함수를 불렀다")
        #expect(!h.model.rankings.leagueState.isLoading, "옛 리그 자리에 '불러오는 중'이 남았다")
    }

    // MARK: - legacy(켜기 전 · 되돌린 뒤) 그대로

    @Test("legacy: 지금처럼 옛 소속 읽기로 소속 · 팀 상태 · 버튼 · 설정 초대 코드 · 옛 목표 쓰기")
    func legacyUnchanged() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("rpc.my_team_invite_code", .json(#""ABCD1234""#))
        await h.launch()
        #expect(!h.model.session.serverMode.isGroup, "전제: legacy")
        await refreshed(h)
        #expect(h.store.membership?.teamID == NowStubServer.teamID && h.store.notice == nil)
        #expect(!h.requests("memberships").isEmpty && !h.requests("work_statuses").isEmpty, "legacy 의 옛 읽기가 빠졌다")
        #expect(h.store.showsWorkControl, "legacy 근무 버튼이 사라졌다")
        #expect(h.requests("rpc.team_status_board").isEmpty, "legacy 에서 그룹 현황을 불렀다")

        #expect(await h.store.saveGoal(hours: 33))
        #expect(h.requests("rpc.set_team_weekly_goal").count == 1 && h.requests("rpc.team_update").isEmpty, "legacy 목표 쓰기 길이 바뀌었다")

        await h.model.me.loadSettings()
        #expect(h.requests("rpc.my_team_invite_code").count == 1, "legacy 설정이 초대 코드를 묻지 않았다")
    }
}
