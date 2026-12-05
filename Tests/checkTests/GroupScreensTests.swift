import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 M4(맥 화면 1) — 그룹 화면의 문 · 권한 · 흐름 · 문구(판정은 WorkTimerStoreGroupScreens 한 곳).
//  · 문: 켜는 날 전(legacy · groups_ui 거짓)에는 새 화면이 하나도 안 열리고 그룹 요청도 0건이다.
//  · 배타: 그룹 화면 ↔ 다른 하위 패널 문 전부(어느 쪽을 나중에 열어도 패널은 하나).
//  · 권한: 그룹원 관리 단추가 계약 §3-2 역할표를 따른다 · 대화방 칸은 대화방 문이 열렸을 때만.
//  · 흐름: 링크로 들어가기 · 승인 대기 · 만들기(공개 · 승인제) · 나가기/해산/내보내기는 한 번 더 묻기 · 내 설정 뒤집기.
// 렌더는 GroupScreensRenderTests.swift(같은 픽스처). 스텁은 GroupStoreTests 의 `GroupStoreStubProtocol` 을 같이 쓴다.

enum GroupScreensFixture {
    static let me = "00000000-0000-0000-0000-0000000000aa"
    static let minji = "00000000-0000-0000-0000-0000000000b1"
    static let haneul = "00000000-0000-0000-0000-0000000000b2"
    static let junho = "00000000-0000-0000-0000-0000000000b3"
    static let seoyeon = "00000000-0000-0000-0000-0000000000b4"
    static let teamA = "a0000000-0000-0000-0000-00000000000a"
    static let teamB = "b0000000-0000-0000-0000-00000000000b"
    static let teamC = "c0000000-0000-0000-0000-00000000000c"

    static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static func bootstrap(mode: String = "group", groupsUI: Bool = true, teamChat: Bool = false,
                          canCreate: Bool = true, teamsMax: Int = 5) -> AppBootstrap {
        decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"features":{"groups_ui":\#(groupsUI),"person_work":true,"team_chat":\#(teamChat)},"me":{"can_create_team":\#(canCreate)},"limits":{"teams_max":\#(teamsMax),"team_member_cap_default":50}}"#)
    }

    static func row(_ id: String, _ name: String, role: String, visibility: String = "public", join: String = "open",
                    admin: Bool = false, count: Int = 5, goal: Int = 40, code: String? = nil, pending: Int = 0,
                    inviteByMembers: Bool = false, showWork: Bool = true) -> String {
        let invite = code.map { #"{"code":"\#($0)","expires_at":null,"max_uses":null,"uses":0,"link":"https://aing-check.vercel.app/g/\#($0)"}"# } ?? "null"
        return #"{"team_id":"\#(id)","name":"\#(name)","role":"\#(role)","visibility":"\#(visibility)","join_policy":"\#(join)","admin_managed":\#(admin),"member_count":\#(count),"member_cap":50,"weekly_goal_hours":\#(goal),"joined_at":"2026-11-20T00:00:00+00:00","prefs":{"show_work":\#(showWork),"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":\#(invite),"pending_requests":\#(pending),"chat_unread":0,"invite_by_members":\#(inviteByMembers)}"#
    }

    static func mineJSON(_ rows: [String], requestsOut: String = "[]") -> String {
        #"{"status":"ok","mode":"group","teams":[\#(rows.joined(separator: ","))],"requests_out":\#(requestsOut)}"#
    }

    static let waitingOut = #"[{"request_id":"r-out-1","team_id":"\#(teamC)","name":"새벽 러너스","created_at":"2026-11-25T12:00:00+00:00"}]"#

    static func boardMember(_ id: String, _ name: String, role: String, working: Bool = false, since: Date? = nil,
                            today: Int = 0, week: Int = 0, visible: Bool = true, stale: Bool = false) -> String {
        let work = visible
            ? #"{"visible":true,"is_working":\#(working),"working_since":\#(since.map { "\"\(iso($0))\"" } ?? "null"),"today_seconds":\#(today),"week_seconds":\#(week),"stale":\#(stale)}"#
            : #"{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"#
        return #"{"user_id":"\#(id)","display_name":"\#(name)","avatar_url":null,"character":"aing","status_message":null,"role":"\#(role)","center":null,"focus_mode":false,"work":\#(work)}"#
    }

    static func boardJSON(_ teamID: String, name: String, goal: Int, myRole: String, now: Date, members: [String]) -> String {
        #"{"status":"ok","team":{"team_id":"\#(teamID)","name":"\#(name)","weekly_goal_hours":\#(goal),"member_count":\#(members.count),"my_role":"\#(myRole)"},"week_start":"2026-11-23","now":"\#(iso(now))","members":[\#(members.joined(separator: ","))]}"#
    }

    /// 아잉 스터디(내가 고름) 현황 — 근무 중 · 부그룹장 · 근무 비공개 · 오래된 신호 · 쉬는 중.
    static func studyBoard(now: Date, myRole: String) -> String {
        boardJSON(teamA, name: "아잉 스터디", goal: 40, myRole: myRole, now: now, members: [
            boardMember(me, "예성", role: myRole, working: true, since: now.addingTimeInterval(-3_900), today: 3_900, week: 61_200),
            boardMember(minji, "민지", role: myRole == "deputy" ? "owner" : "deputy", working: true,
                        since: now.addingTimeInterval(-7_300), today: 9_000, week: 108_000),
            boardMember(haneul, "하늘", role: "member", visible: false),
            boardMember(junho, "준호", role: "member", working: true, since: now.addingTimeInterval(-5_400),
                        today: 5_400, week: 30_000, stale: true),
            boardMember(seoyeon, "하은", role: "member", today: 0, week: 52_000),
        ])
    }

    static let requestsJSON = #"{"status":"ok","items":[{"request_id":"req-1","user":{"user_id":"00000000-0000-0000-0000-0000000000c1","display_name":"도윤","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-11-26T01:00:00+00:00"},{"request_id":"req-2","user":{"user_id":"00000000-0000-0000-0000-0000000000c2","display_name":"지우","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-11-26T02:00:00+00:00"}]}"#

    static let publicJSON = #"{"status":"ok","items":[{"team_id":"\#(teamC)","name":"새벽 러너스","member_count":12,"join_policy":"approval","weekly_goal_hours":30,"created_at":"2026-11-01T00:00:00+00:00"},{"team_id":"d0000000-0000-0000-0000-00000000000d","name":"코테 스터디","member_count":8,"join_policy":"open","weekly_goal_hours":20,"created_at":"2026-11-02T00:00:00+00:00"},{"team_id":"\#(teamA)","name":"아잉 스터디","member_count":5,"join_policy":"open","weekly_goal_hours":40,"created_at":"2026-11-03T00:00:00+00:00"},{"team_id":"e0000000-0000-0000-0000-00000000000e","name":"주말 개발 모임","member_count":23,"join_policy":"open","weekly_goal_hours":15,"created_at":"2026-11-04T00:00:00+00:00"}],"next":null}"#
}

@MainActor
func groupScreenTokenStore(_ label: String, function: String = #function) -> TokenUsageStore {
    let home = CheckTestScratch.directory("token-\(label)", function: function)
    return TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-\(label)", function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
}

/// 그룹 화면 스토어 — 세션 · 부트를 바로 세운다. 요청은 전부 이 호스트의 스텁으로 간다(렌더 중 새는 요청도 밖으로 안 나간다).
@MainActor
func groupScreenStore(_ host: String, bootstrap: AppBootstrap? = GroupScreensFixture.bootstrap(), function: String = #function,
                         handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    GroupStoreStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GroupStoreStubProtocol.session())
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults(host, function: function),
                               tokenUsage: groupScreenTokenStore(host, function: function))
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: F.me)
    store.appBootstrap = bootstrap
    return store
}

/// 목록 · 현황을 요청 없이 바로 넣는다(렌더 · 판정 시험용).
@MainActor
func groupScreenSeed(_ store: WorkTimerStore, mine: String, board: String? = nil) {
    store.applyGroupList(GroupScreensFixture.decode(GroupList.self, mine), goalWriteGeneration: store.teamGoalWriteGeneration)
    if let board {
        store.applyGroupBoard(GroupScreensFixture.decode(GroupBoard.self, board), generation: store.sessionGeneration,
                              goalWriteGeneration: store.teamGoalWriteGeneration)
    }
    // 개인은 보드가 없어 동기화 문구가 처음 값('로그인 필요')에 머문다 — 실제로는 30초 현황 박자가 채운다.
    store.syncMessage = "동기화됨"
}

@MainActor
func groupScreenStopLoops(_ store: WorkTimerStore) {
    store.tickerTask?.cancel()
    store.refreshTask?.cancel()
}

/// 두 파일(판정 · 렌더)이 같이 쓰는 이름을 짧게.
private typealias F = GroupScreensFixture
@MainActor private func screenStore(_ host: String, bootstrap: AppBootstrap? = GroupScreensFixture.bootstrap(), function: String = #function,
                         handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}
@MainActor private func seed(_ store: WorkTimerStore, mine: String, board: String? = nil) { groupScreenSeed(store, mine: mine, board: board) }
@MainActor private func stopLoops(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

@Suite(.serialized)
@MainActor
struct GroupScreensTests {
    // MARK: - 문(켜는 날 전엔 아무것도 안 선다)

    @Test("legacy · groups_ui 거짓 — 개인 홈 · 고르기 줄 · 그룹 화면 · 현황 덧씌우기가 전부 닫혀 있다(요청 0건)")
    func gatesClosedBeforeSwitchDay() async {
        for (label, bootstrap) in [("none", nil), ("legacy", F.bootstrap(mode: "legacy", groupsUI: false)),
                                   ("ui-off", F.bootstrap(mode: "group", groupsUI: false))] as [(String, AppBootstrap?)] {
            let host = "group-screens-gate-\(label)"
            let store = screenStore(host, bootstrap: bootstrap)
            defer { stopLoops(store) }
            store.currentTeamID = F.teamA
            #expect(!store.showsGroupScreens, "\(label)")
            #expect(!store.showsPersonalHome && !store.showsGroupSwitcher, "\(label)")
            store.openGroupPanel(.hub(.find))
            store.openGroupPanel(.settings)
            #expect(!store.isGroupPanelVisible, "\(label): 문이 닫혔는데 그룹 화면이 열렸다")
            let member = TeamMemberStatus(id: F.junho, name: "준호", status: .working, updatedAt: nil,
                                          currentSessionStartedAt: Date().addingTimeInterval(-60), weeklyDurationSeconds: 0)
            #expect(store.groupRowOverlay(for: F.junho, now: store.clock()) == nil)
            #expect(store.displayPresence(of: member, now: Date()) == member.presence(now: Date()))
            // 팀이 없어도 legacy 는 개인 홈이 아니다(지금처럼 합류 패널).
            store.currentTeamID = nil
            #expect(!store.showsPersonalHome, "\(label)")
            try? await Task.sleep(for: .milliseconds(50))
            // 이름으로 거르지 않는다(검토 ui#5) — 지금 판은 이 입구들에서 아무것도 내지 않으므로 기록 전체가 비어야 한다.
            #expect(GroupStoreStubProtocol.calls(host: host).isEmpty,
                    "\(label): 문이 닫혔는데 요청을 냈다: \(GroupStoreStubProtocol.calls(host: host).map { "\($0.method) \($0.path) \($0.body)" })")
        }
    }

    @Test("group 모드 개인 — 개인 홈 · 근무 단추 열림(단축키 짝) · 고르기 줄 없음 · 만들기 입구")
    func personalHomeOpensWithoutGroup() {
        let store = screenStore("group-screens-personal")
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([], requestsOut: F.waitingOut))
        #expect(store.isPersonal && store.showsPersonalHome)
        #expect(!store.isTeamless, "개인을 합류 패널로 막았다(GR-02)")
        #expect(store.canToggleWorkByShortcut, "근무 단축키 짝이 닫혀 있다")
        #expect(!store.showsGroupSwitcher)
        #expect(store.createGroupBlockedReason == nil)
        #expect(store.outgoingJoinRequests.map(\.name) == ["새벽 러너스"])
    }

    @Test("만들기 막힘 까닭 — 상한(서버 값) · 만들 자격 없음(GR-04) · 들어가기 상한")
    func createAndJoinBlockedReasons() {
        let full = screenStore("group-screens-blocked-full", bootstrap: F.bootstrap(teamsMax: 2))
        defer { stopLoops(full) }
        seed(full, mine: F.mineJSON([F.row(F.teamA, "하나", role: "owner"), F.row(F.teamB, "둘", role: "member")]))
        #expect(full.createGroupBlockedReason == "그룹은 2개까지 들 수 있어요")
        #expect(full.joinGroupBlockedReason == "그룹은 2개까지 들 수 있어요")

        let noRight = screenStore("group-screens-blocked-right", bootstrap: F.bootstrap(canCreate: false))
        defer { stopLoops(noRight) }
        seed(noRight, mine: F.mineJSON([]))
        #expect(noRight.createGroupBlockedReason == "이 계정은 그룹을 만들 수 없어요. 받은 코드로 들어가 주세요")
        #expect(noRight.joinGroupBlockedReason == nil)
    }

    // MARK: - 화면 오가기

    /// 다른 하위 패널을 여는 문 전부(V0356MissionStoreTests.openers 와 같은 표 + 미션).
    static var openers: [(String, @MainActor (WorkTimerStore) -> Void, KeyPath<WorkTimerStore, Bool>)] {
        var doors = V0356MissionStoreTests.openers
        doors.append(("미션", { $0.toggleMissionPanel() }, \.isMissionPanelVisible))
        return doors
    }

    @Test("그룹 화면 ↔ 다른 문 전부 — 어느 쪽을 나중에 열어도 패널은 하나만 선다")
    func groupPanelIsExclusiveWithEveryDoor() {
        for (index, opener) in Self.openers.enumerated() {
            let store = screenStore("group-screens-doors-\(index)")
            defer { stopLoops(store) }
            seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
            store.groupState.publicLoaded = true
            store.openGroupPanel(.hub(.find))
            #expect(store.isGroupPanelVisible, "\(opener.0): 준비 실패")
            opener.1(store)
            #expect(!store.isGroupPanelVisible, "\(opener.0) 을(를) 열었는데 그룹 화면이 남았다")
            #expect(store[keyPath: opener.2], "\(opener.0) 이(가) 안 열렸다")
            #expect(V0356MissionStoreTests.openFlags(store).count == 1, "\(opener.0): 동시에 선 패널 \(V0356MissionStoreTests.openFlags(store))")
            store.openGroupPanel(.settings)
            #expect(V0356MissionStoreTests.openFlags(store) == ["그룹"], "\(opener.0) 위에 그룹 화면을 열었는데 \(V0356MissionStoreTests.openFlags(store))")
        }
    }

    @Test("그룹 화면은 다른 하위 패널과 양방향 배타 · 로그아웃 정리 · 설정은 고른 그룹이 있을 때만")
    func groupPanelIsExclusive() {
        let store = screenStore("group-screens-exclusive")
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        store.groupState.publicLoaded = true   // 찾기 갈래가 여는 순간 목록을 다시 부르지 않게(이 시험은 오가기만 잰다)
        store.toggleMissionPanel()
        #expect(store.isMissionPanelVisible)
        store.openGroupPanel(.hub(.find))
        #expect(store.isGroupPanelVisible && !store.isMissionPanelVisible)
        store.toggleMissionPanel()
        #expect(store.isMissionPanelVisible && !store.isGroupPanelVisible, "미션을 열었는데 그룹 화면이 남았다")
        store.openGroupPanel(.hub(.code))
        store.toggleLeaderboard()
        #expect(!store.isGroupPanelVisible)
        store.closeLeaderboard()
        store.openGroupPanel(.hub(.code))
        store.toggleShopPanel()
        #expect(!store.isGroupPanelVisible)
        store.closeShopPanel()
        store.openGroupPanel(.hub(.create))
        #expect(store.groupState.panelPage == .hub(.create))
        store.resetGroupState()
        #expect(!store.isGroupPanelVisible, "로그아웃 정리 뒤에도 그룹 화면이 남았다")

        let personal = screenStore("group-screens-exclusive-personal")
        defer { stopLoops(personal) }
        seed(personal, mine: F.mineJSON([]))
        personal.openGroupPanel(.settings)
        #expect(!personal.isGroupPanelVisible, "고른 그룹 없이 설정 화면을 열었다")
    }

    // MARK: - 권한(계약 §3-2 역할표)

    @Test("그룹원 관리 단추 — 그룹장: 역할 · 넘기기 · 내보내기 / 부그룹장: 그룹원 내보내기만 / 그룹원: 없음 / 나 · 그룹장: 없음")
    func memberActionsFollowRoleTable() {
        let now = Date()
        func store(myRole: String, host: String) -> WorkTimerStore {
            let store = screenStore(host)
            seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: myRole)]),
                 board: F.studyBoard(now: now, myRole: myRole))
            return store
        }
        let owner = store(myRole: "owner", host: "group-screens-role-owner")
        let deputy = store(myRole: "deputy", host: "group-screens-role-deputy")
        let member = store(myRole: "member", host: "group-screens-role-member")
        defer { stopLoops(owner); stopLoops(deputy); stopLoops(member) }

        func actions(_ store: WorkTimerStore, _ userID: String) -> [GroupMemberAction] {
            store.groupMemberActions(for: store.groupBoardMember(userID)!)
        }
        #expect(actions(owner, F.me).isEmpty, "나에게 관리 단추")
        #expect(actions(owner, F.minji) == [.makeMember, .transfer, .kick], "그룹장 → 부그룹장")
        #expect(actions(owner, F.seoyeon) == [.makeDeputy, .transfer, .kick], "그룹장 → 그룹원")
        #expect(actions(deputy, F.minji).isEmpty, "부그룹장 → 그룹장")
        #expect(actions(deputy, F.seoyeon) == [.kick], "부그룹장 → 그룹원(내보내기만)")
        #expect(actions(member, F.seoyeon).isEmpty, "그룹원에게 관리 단추")
        #expect(member.groupManagementRoster.isEmpty, "그룹원에게 관리 명단")
        #expect(owner.groupManagementRoster.first?.userId == F.me && owner.groupManagementRoster[1].userId == F.minji,
                "명단이 그룹장 · 부그룹장 · 그룹원 순이 아니다")
        #expect(owner.showsSelectedGroupAdminSection && !deputy.showsSelectedGroupAdminSection)
        #expect(owner.canEditSelectedGroupGoal && deputy.canEditSelectedGroupGoal && !member.canEditSelectedGroupGoal,
                "목표 연필(PR-04)")
    }

    @Test("내 설정 칸 — 대화방 칸은 대화방 문이 열렸을 때만 · 뮤트 칸은 뒤집어 그린다 · 운영자 관리 그룹은 관리 칸 없음")
    func prefFieldsAndAdminManaged() {
        let store = screenStore("group-screens-prefs-fields")
        defer { stopLoops(store) }
        #expect(store.shownGroupPrefFields == [.showWork, .notify, .celebrate])
        store.appBootstrap = F.bootstrap(teamChat: true)
        #expect(store.shownGroupPrefFields == GroupPrefField.allCases)
        let prefs = GroupPrefs(showWork: false, notifyMuted: true, chatMuted: false, celebrate: nil)
        #expect(!GroupPrefField.showWork.isOn(prefs) && !GroupPrefField.notify.isOn(prefs))
        #expect(GroupPrefField.chat.isOn(prefs) && GroupPrefField.celebrate.isOn(prefs), "모르는 값은 서버 기본값(켜짐)")
        #expect(GroupPrefField.notify.patch(on: false) == GroupPrefs(notifyMuted: true))

        seed(store, mine: F.mineJSON([F.row(F.teamB, "소마", role: "owner", visibility: "private", join: "approval", admin: true)]))
        #expect(store.canEditSelectedGroupSettings && !store.showsSelectedGroupAdminSection, "운영자 관리 그룹에 관리 칸")
    }

    // MARK: - 현황 덧씌우기(§13-6 K)

    @Test("현황 줄 — 근무를 안 보이는 사람은 근무 안 함, 오래된 신호는 '연결 끊김'(보드 시각에 멈춤) · 근무 중 수에서 빠진다")
    func boardOverlayHidesAndFreezes() {
        let now = Date()
        let store = screenStore("group-screens-overlay")
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]), board: F.studyBoard(now: now, myRole: "owner"))
        // 받은 지 90초 안(60초 뒤) — 그 너머는 받기가 실패하는 동안이라 남의 근무 중 줄도 '연결 끊김'이다(12-05 결재 #d_BkiIxCt8zPeQ,
        // `PersonProfileCardTests.homeRowsShareStaleJudgement`). 여기서는 보드가 준 덧씌우기(숨김 · 서버 stale)만 잰다.
        let later = now.addingTimeInterval(60)
        let byID = Dictionary(uniqueKeysWithValues: store.teamMembers.map { ($0.id, $0) })
        #expect(store.groupRowOverlay(for: F.haneul, now: store.clock())! == (hidden: true, stale: false))
        #expect(store.displayPresence(of: byID[F.haneul]!, now: later) == .offWork)
        #expect(store.groupRowOverlay(for: F.junho, now: store.clock())! == (hidden: false, stale: true))
        #expect(store.displayPresence(of: byID[F.junho]!, now: later) == .staleWorking(frozenDurationSeconds: 5_400),
                "오래된 신호의 지금 근무가 보드 시각에 멈추지 않았다")
        #expect(store.displayWeeklySeconds(of: byID[F.junho]!, now: later) == store.displayWeeklySeconds(of: byID[F.junho]!, now: now),
                "오래된 신호의 주간 누적이 계속 자란다")
        #expect(store.displayPresence(of: byID[F.minji]!, now: later) == .activeWorking)
        let working = store.teamMembers.filter { store.displayPresence(of: $0, now: later) == .activeWorking }.map(\.id)
        #expect(Set(working) == [F.me, F.minji])
    }

    // MARK: - 코드 · 링크

    @Test("링크를 붙여 넣어도 코드로 — /g/ 뒤만, 대소문자 · 하이픈 · 공백 정리")
    func inviteInputAcceptsLinks() {
        #expect(GroupInviteInput.code(from: "https://aing-check.vercel.app/g/abcd-1234") == "ABCD1234")
        #expect(GroupInviteInput.code(from: "  HTTPS://AING-CHECK.VERCEL.APP/G/AbCd1234?ref=mail ") == "ABCD1234")
        #expect(GroupInviteInput.code(from: "aing-check.vercel.app/g/zz99/") == "ZZ99")
        #expect(GroupInviteInput.code(from: "ab cd-12") == "ABCD12")
        #expect(GroupInviteInput.code(from: "").isEmpty)
    }

    // MARK: - 흐름

    @Test("링크로 들어가기 → team_join(정규화한 코드) → '들어왔어요' 카드 → [끄기]는 그 그룹 보이기만 끈다(PR-02)")
    func joinByLinkThenHideWork() async {
        let host = "group-screens-join-link"
        let store = screenStore(host) { call, index in
            switch call.rpc {
            case "team_join": return .init(body: #"{"status":"ok","team_id":"\#(F.teamA)"}"#)
            case "team_mine": return .init(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            case "team_status_board": return .init(body: F.studyBoard(now: Date(), myRole: "member"))
            case "team_set_my_prefs": return .init(body: #"{"status":"ok","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}}"#)
            default: return nil
            }
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([]))
        store.openGroupPanel(.hub(.code))
        store.groupState.codeDraft = "https://aing-check.vercel.app/g/aing-2026"
        let result = await store.submitGroupJoinByCode()
        #expect(result == .done)
        #expect(GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_join" }?.json["p_code"] as? String == "AING2026")
        #expect(store.groupState.joinedGroupID == F.teamA)
        #expect(store.selectedGroupID == F.teamA && !store.showsPersonalHome)
        #expect(store.groupState.codeDraft.isEmpty)

        #expect(await store.hideMyWorkInJoinedGroup() == .done)
        let patch = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_set_my_prefs" }?.json["p_patch"] as? [String: Any]
        #expect(patch?.keys.sorted() == ["show_work"] && patch?["show_work"] as? Bool == false)
        #expect(!GroupPrefField.showWork.isOn(store.groupPrefs(for: F.teamA)))
        store.finishGroupResultCard()
        #expect(!store.isGroupPanelVisible && store.groupState.joinedGroupID == nil)
    }

    @Test("승인제 그룹 — '요청을 보냈어요'(기다림 줄) · 기다리는 요청이 개인 홈에 남고 [요청 거두기]가 team_request_cancel")
    func joinRequestedThenCancel() async {
        let host = "group-screens-join-requested"
        let store = screenStore(host) { call, index in
            switch call.rpc {
            case "team_join": return .init(body: #"{"status":"requested","team_id":"\#(F.teamC)"}"#)
            case "team_mine":
                return .init(body: index == 0 ? F.mineJSON([], requestsOut: F.waitingOut) : F.mineJSON([]))
            case "team_request_cancel": return .init(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([]))
        store.openGroupPanel(.hub(.code))
        store.groupState.codeDraft = "DAWN0001"
        #expect(await store.submitGroupJoinByCode() == .requested)
        #expect(store.groupState.screenResult == .requested)
        #expect(store.groupState.joinedGroupID == nil)
        #expect(store.outgoingJoinRequests.map(\.teamId) == [F.teamC])
        #expect(store.showsPersonalHome, "승인 대기 중에도 개인 홈이다")
        #expect(await store.submitCancelJoinRequest(teamID: F.teamC) == .done)
        #expect(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_request_cancel" }?.json["p_team_id"] as? String == F.teamC)
        #expect(store.outgoingJoinRequests.isEmpty)
    }

    @Test("만들기 — 공개 · 승인제 선택을 그대로 싣고, 코드 카드 → [확인]이 홈으로(칸은 처음으로)")
    func createSendsChoices() async {
        let host = "group-screens-create"
        let store = screenStore(host) { call, _ in
            switch call.rpc {
            case "team_create": return .init(body: #"{"status":"ok","team_id":"\#(F.teamA)","invite_code":"NEW12345"}"#)
            case "team_mine": return .init(body: F.mineJSON([F.row(F.teamA, "밤샘 모각코", role: "owner", visibility: "private", join: "approval", code: "NEW12345")]))
            case "team_status_board": return .init(body: F.boardJSON(F.teamA, name: "밤샘 모각코", goal: 25, myRole: "owner", now: Date(), members: []))
            default: return nil
            }
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([]))
        store.openGroupPanel(.hub(.create))
        store.groupState.createName = "  밤샘 모각코 "
        store.groupState.createGoalHours = 25
        store.groupState.createPublic = false
        store.groupState.createNeedsApproval = true
        #expect(await store.submitGroupCreate() == .done)
        let body = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_create" }?.json ?? [:]
        #expect(body["p_name"] as? String == "밤샘 모각코")
        #expect(body["p_weekly_goal_hours"] as? Int == 25)
        #expect(body["p_visibility"] as? String == "private")
        #expect(body["p_join_policy"] as? String == "approval")
        #expect(store.createdTeamCode == "NEW12345")
        #expect(store.selectedGroupID == F.teamA && store.selectedGroupRole == .owner)
        #expect(store.groupState.createName.isEmpty && store.groupState.createPublic && !store.groupState.createNeedsApproval)
        store.finishGroupResultCard()
        #expect(store.createdTeamCode == nil && !store.isGroupPanelVisible)
    }

    @Test("나가기 · 해산 · 내보내기 · 넘기기는 한 번 더 묻는다 — 묻는 동안 요청 0건, [확인] 뒤에만 나간다")
    func destructiveActionsNeedConfirm() async {
        let host = "group-screens-confirm"
        let store = screenStore(host) { call, _ in
            switch call.rpc {
            case "team_kick", "team_leave": return .init(body: #"{"status":"ok"}"#)
            case "team_mine": return .init(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026")]))
            case "team_status_board": return .init(body: F.studyBoard(now: Date(), myRole: "owner"))
            case "team_requests": return .init(body: F.requestsJSON)
            default: return nil
            }
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner", code: "AING2026")]),
             board: F.studyBoard(now: Date(), myRole: "owner"))
        store.openGroupPanel(.settings)
        #expect(store.groupState.renameDraft == "아잉 스터디", "설정을 열면 이름 칸을 지금 이름으로 채운다")
        let before = GroupStoreStubProtocol.watchedRPCs(host: host).filter { $0 == "team_kick" || $0 == "team_leave" }
        store.toggleGroupMemberRow(F.seoyeon)
        _ = await store.performGroupMemberAction(.kick, userID: F.seoyeon)
        #expect(store.groupState.pendingConfirm == .kick(userID: F.seoyeon))
        _ = await store.performGroupMemberAction(.transfer, userID: F.seoyeon)
        #expect(store.groupState.pendingConfirm == .transfer(userID: F.seoyeon))
        store.cancelPendingGroupAction()
        #expect(store.groupState.pendingConfirm == nil)
        #expect(GroupStoreStubProtocol.watchedRPCs(host: host).filter { $0 == "team_kick" || $0 == "team_leave" } == before,
                "묻기만 했는데 요청을 냈다")

        _ = await store.performGroupMemberAction(.kick, userID: F.seoyeon)
        #expect(await store.confirmPendingGroupAction() == .done)
        let kick = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_kick" }?.json ?? [:]
        #expect(kick["p_team_id"] as? String == F.teamA && kick["p_user_id"] as? String == F.seoyeon)
        #expect(store.groupState.expandedMemberID == nil && store.isGroupPanelVisible)

        store.groupState.pendingConfirm = .leave
        #expect(await store.confirmPendingGroupAction() == .done)
        #expect(GroupStoreStubProtocol.watchedRPCs(host: host).contains("team_leave"))
        #expect(!store.isGroupPanelVisible, "나간 뒤에도 그 그룹 설정 화면이 남았다")
    }

    @Test("거절 문구 — 그룹장이 나가려 하면 '넘긴 뒤에' 한 줄 · 결과 줄은 화면 아래에 남는다")
    func refusalShowsPlainLine() async {
        let host = "group-screens-refusal"
        let store = screenStore(host) { call, _ in
            call.rpc == "team_leave" ? .init(body: #"{"status":"owner_must_transfer"}"#) : nil
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        store.openGroupPanel(.settings)
        store.groupState.pendingConfirm = .leave
        let result = await store.confirmPendingGroupAction()
        #expect(result.message == "그룹장을 다른 사람에게 넘긴 뒤에 나갈 수 있어요")
        #expect(store.groupState.screenResult == result && store.isGroupPanelVisible)
    }

    @Test("내 설정 스위치 — 알림 받기를 끄면 notify_muted 참만 싣는다 · 관리 스위치는 team_update 한 칸")
    func prefAndAdminTogglesSendOneKey() async {
        let host = "group-screens-toggles"
        let store = screenStore(host) { call, _ in
            switch call.rpc {
            case "team_set_my_prefs": return .init(body: #"{"status":"ok"}"#)
            case "team_update": return .init(body: #"{"status":"ok"}"#)
            case "team_mine": return .init(body: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
            default: return nil
            }
        }
        defer { stopLoops(store) }
        seed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner")]))
        #expect(await store.setSelectedGroupPref(.notify, on: false) == .done)
        let prefs = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_set_my_prefs" }?.json["p_patch"] as? [String: Any]
        #expect(prefs?.keys.sorted() == ["notify_muted"] && prefs?["notify_muted"] as? Bool == true)
        #expect(await store.setSelectedGroupApproval(true) == .done)
        let patch = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_update" }?.json["p_patch"] as? [String: Any]
        #expect(patch?.keys.sorted() == ["join_policy"] && patch?["join_policy"] as? String == "approval")
    }

    // MARK: - 문구(DV-09 — 영어 낱말 없음)

    @Test("그룹 화면 문구에 영어 낱말이 없다 · '팀'이 아니라 '그룹'")
    func copyIsPlainKorean() {
        let group = F.decode(GroupSummary.self, F.row(F.teamA, "아잉", role: "deputy", visibility: "private", join: "approval"))
        let item = F.decode(PublicGroupItem.self, #"{"team_id":"x","name":"아잉","member_count":3,"join_policy":"approval","weekly_goal_hours":10}"#)
        var texts: [String] = [
            GroupScreenCopy.hubTitle, GroupScreenCopy.settingsTitle, GroupScreenCopy.personalTitle, GroupScreenCopy.personalLead,
            GroupScreenCopy.waitingApproval, GroupScreenCopy.cancelRequest, GroupScreenCopy.inviteCodeLabel,
            GroupScreenCopy.codeOnlyForManagers, GroupScreenCopy.codeHint, GroupScreenCopy.findEmpty, GroupScreenCopy.findLoading,
            GroupScreenCopy.noRequests, GroupScreenCopy.adminManaged, GroupScreenCopy.ownerLeaveNote,
            GroupScreenCopy.personalMemberPlaceholder, GroupScreenCopy.hiddenWork, GroupScreenCopy.hiddenChip,
            GroupScreenCopy.staleSignal,
            GroupScreenCopy.joinedVisibleLine, GroupScreenCopy.joinedHiddenLine, GroupScreenCopy.createdTitle,
            GroupScreenCopy.createdCaption, GroupScreenCopy.summaryLine(group), GroupScreenCopy.publicLine(item),
            GroupScreenCopy.previewLine(GroupInvitePreview(code: "A", status: .ok, name: "아잉", memberCount: 3, weeklyGoalHours: 9)),
            GroupScreenCopy.joinButtonTitle(needsApproval: true), GroupScreenCopy.joinButtonTitle(needsApproval: false),
            GroupScreenCopy.joinedTitle("아잉"), GroupScreenCopy.groupCountLine(count: 2, max: 5), GroupScreenCopy.limitLine(max: 5),
        ]
        texts += GroupHubMode.allCases.map(\.title) + GroupMemberAction.allCases.map(\.title)
        texts += GroupPrefField.allCases.flatMap { [$0.title, $0.detail] }
        for confirm in [GroupConfirm.leave, .disband, .rotateCode, .kick(userID: "u"), .transfer(userID: "u")] {
            texts += [GroupScreenCopy.confirmTitle(confirm, name: "민지"), GroupScreenCopy.confirmButton(confirm)]
        }
        for role in [GroupRole.owner, .deputy, .member, GroupRole(rawValue: "future")] {
            texts.append(GroupScreenCopy.roleLabel(role))
        }
        for text in texts {
            #expect(text.range(of: "[A-Za-z]", options: .regularExpression) == nil, "영어 낱말: \(text)")
            #expect(!text.contains("팀"), "'팀'이 남았다: \(text)")
        }
        #expect(GroupScreenCopy.summaryLine(group) == "부그룹장 · 5명 · 비공개 · 승인제")
    }

    // MARK: - 렌더(대표에게 보일 그림 + 높이 상한)
}
