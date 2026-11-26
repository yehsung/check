import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 M3 — 맥 스토어의 그룹 상태 · API(WorkTimerStoreGroups). 두 모드를 잰다:
//  · legacy(켜는 날 전): 지금과 **같은 요청 · 같은 상태**(team_mine 등 새 RPC 를 하나도 안 낸다) · 팀 없으면 지금처럼 막힘.
//  · group(스텁 부트): 목록(team_mine) · 고르기(영속) · 만들기 · 들어가기(승인 대기 포함) · 요청 거두기 · 나가기 ·
//    현황(team_status_board → 팀 카드 줄) · 주간 목표(team_update) · 리그(team_league) · 개인(그룹 없음) 근무 게이트.
// 스텁은 이 파일 전용(호스트별 스크립트) — 기존 스텁 파일은 이 작업의 것이 아니라 고치지 않는다.

final class GroupStoreStubProtocol: URLProtocol {
    struct Reply: Sendable {
        var status: Int = 200
        var body: String
    }

    struct Call: Sendable {
        let url: URL
        let method: String
        let body: String
        let authorization: String?

        var path: String { url.path }
        var rpc: String {
            let prefix = "/rest/v1/rpc/"
            return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
        }
        var json: [String: Any] {
            (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
        }
    }

    typealias Handler = @Sendable (_ call: Call, _ index: Int) -> Reply?

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    private nonisolated(unsafe) static var callsByHost: [String: [Call]] = [:]

    static func register(host: String, handler: @escaping Handler) {
        lock.lock()
        defer { lock.unlock() }
        handlers[host] = handler
        callsByHost[host] = []
    }

    static func calls(host: String) -> [Call] {
        lock.lock()
        defer { lock.unlock() }
        return callsByHost[host] ?? []
    }

    static func rpcs(host: String) -> [String] { calls(host: host).map(\.rpc) }

    /// 그룹 · 팀 · 현황 · 리그 요청만(스토어의 다른 배경 요청 — 찌르기 · 메시지 요약 등 — 은 이 시험의 몫이 아니다).
    static let watched: Set<String> = [
        "team_mine", "team_status_board", "team_preview", "team_public_list", "team_create", "team_join", "team_join_public",
        "team_request_cancel", "team_requests", "team_request_decide", "team_leave", "team_kick", "team_set_role",
        "team_transfer_owner", "team_disband", "team_update", "team_rotate_code", "team_set_my_prefs", "team_league",
        "my_work_state", "/rest/v1/memberships", "my_team_invite_code", "join_team", "create_team", "set_team_weekly_goal",
        "lookup_team_by_code", "team_weekly_leaderboard", "/rest/v1/work_statuses", "/rest/v1/work_sessions",
        "/rest/v1/work_status_devices",
    ]

    static func watchedRPCs(host: String) -> [String] { rpcs(host: host).filter(watched.contains) }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [GroupStoreStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    static func missing(_ name: String) -> Reply {
        Reply(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function public.\#(name) in the schema cache"}"#)
    }

    /// 스크립트하지 않은 RPC 는 **없는 함수**(스크립트를 잊은 시험이 '있는 빈 서버'로 조용히 초록이 되지 않게), 표 GET 은 빈 배열.
    static func defaultReply(for call: Call) -> Reply {
        call.path.hasPrefix("/rest/v1/rpc/") ? missing(call.rpc) : Reply(body: "[]")
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let body = String(decoding: Self.bodyData(from: request), as: UTF8.self)
        let call = Call(url: request.url!, method: request.httpMethod ?? "GET", body: body,
                        authorization: request.value(forHTTPHeaderField: "Authorization"))
        Self.lock.lock()
        let index = (Self.callsByHost[host] ?? []).filter { $0.rpc == call.rpc }.count
        Self.callsByHost[host, default: []].append(call)
        let handler = Self.handlers[host]
        Self.lock.unlock()
        let reply = handler?(call, index) ?? Self.defaultReply(for: call)
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let size = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: size)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

private enum G {
    static let me = "00000000-0000-0000-0000-0000000000aa"
    static let teamA = "a0000000-0000-0000-0000-00000000000a"
    static let teamB = "b0000000-0000-0000-0000-00000000000b"
    static let teamC = "c0000000-0000-0000-0000-00000000000c"
    static let other = "00000000-0000-0000-0000-0000000000bb"

    static func row(_ id: String, _ name: String, role: String = "member", goal: Int = 40, code: String? = nil,
                    prefs: String = #"{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true}"#) -> String {
        let invite = code.map { #"{"code":"\#($0)","expires_at":null,"max_uses":null,"uses":0,"link":"https://aing-check.vercel.app/g/\#($0)"}"# } ?? "null"
        return #"{"team_id":"\#(id)","name":"\#(name)","role":"\#(role)","visibility":"public","join_policy":"open","admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":\#(goal),"joined_at":"2026-11-20T00:00:00+00:00","prefs":\#(prefs),"invite":\#(invite),"pending_requests":0,"chat_unread":0}"#
    }

    static func mine(_ rows: [String], requestsOut: String = "[]") -> GroupStoreStubProtocol.Reply {
        .init(body: #"{"status":"ok","mode":"group","teams":[\#(rows.joined(separator: ","))],"requests_out":\#(requestsOut)}"#)
    }

    static func ok(_ extra: String = "") -> GroupStoreStubProtocol.Reply {
        .init(body: extra.isEmpty ? #"{"status":"ok"}"# : #"{"status":"ok",\#(extra)}"#)
    }

    static func status(_ word: String) -> GroupStoreStubProtocol.Reply {
        .init(body: #"{"status":"\#(word)"}"#)
    }

    static func board(_ teamID: String, name: String, goal: Int = 40, myRole: String = "owner", now: String,
                      members: [String]) -> GroupStoreStubProtocol.Reply {
        .init(body: #"{"status":"ok","team":{"team_id":"\#(teamID)","name":"\#(name)","weekly_goal_hours":\#(goal),"member_count":\#(members.count),"my_role":"\#(myRole)"},"week_start":"2026-11-23","now":"\#(now)","members":[\#(members.joined(separator: ","))]}"#)
    }

    static func member(_ id: String, _ name: String, working: Bool, since: String? = nil, today: Int, week: Int,
                       visible: Bool = true) -> String {
        let work = visible
            ? #"{"visible":true,"is_working":\#(working),"working_since":\#(since.map { "\"\($0)\"" } ?? "null"),"today_seconds":\#(today),"week_seconds":\#(week),"stale":false}"#
            : #"{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"#
        return #"{"user_id":"\#(id)","display_name":"\#(name)","avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,"focus_mode":false,"work":\#(work)}"#
    }

    static func bootstrap(mode: String, personWork: Bool = true, teamsMax: Int = 5) -> AppBootstrap {
        let json = #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","server_bundle":9,"features":{"groups_ui":\#(mode == "group"),"person_work":\#(personWork)},"me":{"can_create_team":true},"limits":{"teams_max":\#(teamsMax),"team_member_cap_default":50}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(AppBootstrap.self, from: Data(json.utf8))
    }
}

@MainActor
private func groupDefaults() -> UserDefaults {
    let suiteName = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

/// group 모드(또는 legacy) 로그인 스토어 — 세션을 바로 세운다(로그인 왕복은 이 시험의 몫이 아니다).
@MainActor
private func makeGroupStore(host: String, mode: String = "group", personWork: Bool = true, defaults: UserDefaults? = nil,
                            handler: @escaping GroupStoreStubProtocol.Handler) -> WorkTimerStore {
    GroupStoreStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: GroupStoreStubProtocol.session()
    )
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: defaults ?? groupDefaults())
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: G.me)
    store.appBootstrap = G.bootstrap(mode: mode, personWork: personWork)
    return store
}

@MainActor
private func stop(_ store: WorkTimerStore) {
    store.tickerTask?.cancel()
    store.refreshTask?.cancel()
}

@Suite(.serialized)
@MainActor
struct GroupStoreTests {
    // MARK: - legacy: 지금과 같은 요청 · 같은 상태

    @Test("legacy — 멤버십 확정은 지금 요청 그대로(memberships GET · 참여코드), 새 RPC 0건 · 팀 칸으로 한 줄을 짓는다")
    func legacyConfirmKeepsTodaysRequests() async {
        let host = "group-store-legacy-confirm"
        let store = makeGroupStore(host: host, mode: "legacy") { call, _ in
            switch call.rpc {
            case "/rest/v1/memberships":
                return .init(body: #"[{"team_id":"\#(G.teamA)","role":"owner","teams":{"name":"아잉팀","weekly_goal_hours":50}}]"#)
            case "my_team_invite_code":
                return .init(body: #"[{"invite_code":"AINGTEAM"}]"#)
            default: return nil
            }
        }
        defer { stop(store) }
        store.appBootstrap = nil   // 부트 없음(옛 서버) = legacy
        await store.confirmMembership()

        #expect(GroupStoreStubProtocol.watchedRPCs(host: host) == ["/rest/v1/memberships", "my_team_invite_code"])
        #expect(store.currentTeamID == G.teamA)
        #expect(store.teamName == "아잉팀")
        #expect(store.teamGoalSeconds == 50 * 3600)
        #expect(store.myTeamInviteCode == "AINGTEAM")
        #expect(!store.isGroupMode && !store.showsGroupScreens)
        #expect(store.myGroups.map(\.teamId) == [G.teamA])
        #expect(store.myGroups.first?.role == .owner)
        #expect(store.selectedGroupRole == .owner)
        #expect(store.canEditSelectedGroupGoal, "legacy 는 지금처럼 팀원 누구나 목표를 바꾼다")
        #expect(!store.canManageSelectedGroupRequests && !store.canEditSelectedGroupSettings)
        #expect(store.groupState.list == nil, "legacy 는 그룹 목록 상태를 만들지 않는다")
    }

    @Test("legacy — 팀이 없으면 지금처럼 막힌다(합류 패널 · 단축키 닫힘) · 그룹 전용 쓰기는 요청 없이 '아직'")
    func legacyTeamlessStillBlocksAndGroupWritesAreUnavailable() async {
        let host = "group-store-legacy-teamless"
        let store = makeGroupStore(host: host, mode: "legacy") { _, _ in nil }
        defer { stop(store) }
        store.currentTeamID = nil
        #expect(store.isTeamless)
        #expect(!store.isPersonal)
        #expect(!store.canToggleWorkByShortcut)
        #expect(store.myGroups.isEmpty)

        #expect(await store.leaveGroup(G.teamA) == .unavailable(message: WorkTimerStore.groupUnavailableMessage))
        #expect(await store.loadPublicGroups(query: "아잉") == .unavailable(message: WorkTimerStore.groupUnavailableMessage))
        #expect(await store.cancelJoinRequest(teamID: G.teamA) == .unavailable(message: WorkTimerStore.groupUnavailableMessage))
        #expect(!(await store.selectGroup(G.teamA)))
        #expect(GroupStoreStubProtocol.watchedRPCs(host: host).isEmpty, "legacy 에서 그룹 전용 RPC 를 냈다")
    }

    @Test("legacy — 코드로 들어가기 · 만들기 · 목표는 지금 RPC(join_team · create_team · set_team_weekly_goal)")
    func legacyWritesUseTodaysFunctions() async {
        let host = "group-store-legacy-writes"
        let store = makeGroupStore(host: host, mode: "legacy") { call, index in
            switch call.rpc {
            case "join_team":
                return .init(body: #"[{"team_id":"\#(G.teamA)","name":"아잉팀","weekly_goal_hours":40}]"#)
            case "/rest/v1/memberships":
                return .init(body: #"[{"team_id":"\#(G.teamA)","role":"member","teams":{"name":"아잉팀","weekly_goal_hours":40}}]"#)
            case "my_team_invite_code":
                return .init(body: #"[{"invite_code":"AINGTEAM"}]"#)
            case "set_team_weekly_goal":
                return .init(body: #"[{"weekly_goal_hours":30}]"#)
            default: return nil
            }
        }
        defer { stop(store) }
        store.currentTeamID = nil
        let joined = await store.joinGroup(code: "aing-team")
        #expect(joined == .done)
        #expect(store.currentTeamID == G.teamA)
        let rpcs = GroupStoreStubProtocol.watchedRPCs(host: host)
        #expect(rpcs.first == "join_team")
        #expect(!rpcs.contains("team_join") && !rpcs.contains("team_mine"))
        #expect(GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "join_team" }?.json["code"] as? String == "AINGTEAM",
                "코드를 정규화해 싣는다")

        // 이미 팀이 있으면 둘째 팀을 만들지 않는다(지금 판 규칙 — 화면은 첫 팀만 본다).
        let second = await store.createGroup(name: "둘째", weeklyGoalHours: 40)
        if case .unavailable = second {} else { Issue.record("legacy 에서 둘째 팀을 만들려 했다: \(second)") }
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("create_team"))

        #expect(await store.updateTeamGoal(hours: 30))
        #expect(GroupStoreStubProtocol.rpcs(host: host).contains("set_team_weekly_goal"))
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("team_update"))
        #expect(store.teamGoalSeconds == 30 * 3600)
    }

    // MARK: - group: 목록 · 고르기

    @Test("group — team_mine 로 목록, 처음 든 그룹을 고르고 팀 칸을 비춘다 · 고른 것은 영속(다시 읽어도 유지)")
    func groupListSelectsFirstThenPersistsChoice() async {
        let host = "group-store-list-select"
        let defaults = groupDefaults()
        let store = makeGroupStore(host: host, defaults: defaults) { call, _ in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "member", goal: 40),
                                             G.row(G.teamB, "둘째 그룹", role: "owner", goal: 20, code: "BBBB2222")])
            case "team_status_board": return G.board(G.teamB, name: "둘째 그룹", goal: 20, now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()

        #expect(store.myGroups.map(\.teamId) == [G.teamA, G.teamB])
        #expect(store.selectedGroupID == G.teamA, "처음 든 그룹 먼저(PR-03)")
        #expect(store.teamName == "첫 그룹")
        #expect(store.teamRole == "member")
        #expect(store.teamGoalSeconds == 40 * 3600)
        #expect(store.myTeamInviteCode == nil, "코드를 꺼낼 수 없는 그룹원에겐 코드 없음")
        #expect(!store.canEditSelectedGroupGoal, "그룹원은 목표 연필 없음(PR-04)")
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("/rest/v1/memberships"), "group 모드에서 첫 팀 GET 을 냈다")

        #expect(await store.selectGroup(G.teamB))
        #expect(store.selectedGroupID == G.teamB)
        #expect(store.teamName == "둘째 그룹")
        #expect(store.selectedGroupRole == .owner)
        #expect(store.canEditSelectedGroupGoal && store.canManageSelectedGroupRequests && store.canEditSelectedGroupSettings)
        #expect(store.selectedGroupInviteCode == "BBBB2222")
        #expect(store.selectedGroupInviteLink == "https://aing-check.vercel.app/g/BBBB2222")
        #expect(GroupStoreStubProtocol.watchedRPCs(host: host).last == "team_status_board")
        #expect(GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "team_status_board" }?.json["p_team_id"] as? String == G.teamB)

        // 다시 읽어도(재시작 · 메타 갱신) 고른 그룹이 유지된다.
        await store.reloadGroups()
        #expect(store.selectedGroupID == G.teamB)
        #expect(defaults.string(forKey: WorkTimerStore.groupSelectionKeyPrefix + G.me) == G.teamB)
        #expect(!(await store.selectGroup(G.teamC)), "내 그룹이 아닌 것은 못 고른다")
    }

    @Test("group — 현황은 team_status_board 한 번, 열린 몫을 빼서 팀 카드 줄로 · 안 보이는 사람은 0 · 내 상태는 건드리지 않는다")
    func groupBoardFillsRosterWithoutDoubleCounting() async {
        let host = "group-store-board"
        let now = "2026-11-26T03:00:00+00:00"   // KST 12:00 목요일
        let since = "2026-11-26T02:00:00+00:00" // 1시간 전 시작
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "owner", goal: 40)])
            case "team_status_board":
                return G.board(G.teamA, name: "새 이름", goal: 30, now: now, members: [
                    // 보드는 내가 근무 중이라는데 이 맥은 비근무 — 지금 길(applyRemoteOwnStatus)이라면 흡수할 자리다.
                    G.member(G.me, "나", working: true, since: since, today: 3600 + 600, week: 3600 + 7200),
                    G.member(G.other, "친구", working: true, since: since, today: 3600 + 900, week: 3600 + 10_000),
                    G.member("00000000-0000-0000-0000-0000000000cc", "숨김", working: false, today: 0, week: 0, visible: false),
                ])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        await store.refreshTeamStatus()

        #expect(GroupStoreStubProtocol.watchedRPCs(host: host) == ["team_mine", "team_status_board"], "표 GET 넷을 냈다")
        #expect(store.teamMembers.count == 3)
        let friend = store.teamMembers.first { $0.id == G.other }
        #expect(friend?.status == .working)
        #expect(friend?.todayDurationSeconds == 900, "열린 1시간을 빼야 live 계산이 두 번 세지 않는다")
        #expect(friend?.weeklyDurationSeconds == 10_000)
        let hidden = store.teamMembers.first { $0.name == "숨김" }
        #expect(hidden?.status == .offWork && hidden?.weeklyDurationSeconds == 0)
        #expect(store.groupBoardMember("00000000-0000-0000-0000-0000000000cc")?.work?.isVisible == false)
        #expect(store.teamName == "새 이름", "보드의 그룹 칸이 거울을 고친다")
        #expect(store.teamGoalSeconds == 30 * 3600)
        #expect(store.syncMessage == "동기화됨")
        #expect(store.startedAt == nil, "보드 줄로 내 근무를 흡수했다 — group 모드 내 상태는 내 상태 응답 몫")
        #expect(!store.snapshot.isWorking)
    }

    // MARK: - group: 만들기 · 들어가기 · 요청 · 나가기

    @Test("group — 만들기는 team_create(요청 id · 공개/승인제), 성공하면 새 그룹을 고르고 코드를 안내 칸에")
    func groupCreateSelectsNewGroup() async {
        let host = "group-store-create"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine":
                return index == 0 ? G.mine([G.row(G.teamA, "첫 그룹")])
                    : G.mine([G.row(G.teamA, "첫 그룹"), G.row(G.teamC, "새 그룹", role: "owner", goal: 25, code: "NEW12345")])
            case "team_create": return G.ok(#""team_id":"\#(G.teamC)","invite_code":"NEW12345""#)
            case "team_status_board": return G.board(G.teamC, name: "새 그룹", goal: 25, now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.canCreateGroup)
        let result = await store.createGroup(name: "  새 그룹 ", weeklyGoalHours: 25, visibility: .private, joinPolicy: .approval)
        #expect(result == .done)
        let create = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_create" }
        #expect(create?.json["p_name"] as? String == "새 그룹")
        #expect(create?.json["p_weekly_goal_hours"] as? Int == 25)
        #expect(create?.json["p_visibility"] as? String == "private")
        #expect(create?.json["p_join_policy"] as? String == "approval")
        #expect((create?.json["p_request_id"] as? String)?.count == 36)
        #expect(store.selectedGroupID == G.teamC)
        #expect(store.createdTeamCode == "NEW12345")
        #expect(store.groupState.pendingCreateRequestID == nil)
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("create_team"))
    }

    @Test("group — 만들기 거절은 쉬운 문구(상한 · 자격), 빈 이름은 요청 없이")
    func groupCreateRefusals() async {
        let host = "group-store-create-refused"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_mine": return G.mine([])
            case "team_create": return G.status("limit_teams")
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(await store.createGroup(name: "   ", weeklyGoalHours: 40) == .refused(.nameInvalid, message: "그룹 이름을 확인해 주세요"))
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("team_create"))
        let result = await store.createGroup(name: "다섯째", weeklyGoalHours: 40)
        #expect(result == .refused(.limitTeams, message: "그룹은 5개까지 들 수 있어요"))
        #expect(store.groupState.message == "그룹은 5개까지 들 수 있어요")
    }

    @Test("group — 코드로 들어가기: 미리보기(team_preview, 로그인 토큰) → team_join → 고르기")
    func groupJoinWithCodeSelectsJoinedGroup() async {
        let host = "group-store-join"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine":
                return index == 0 ? G.mine([]) : G.mine([G.row(G.teamB, "들어간 그룹")])
            case "team_preview":
                return .init(body: #"{"status":"ok","team":{"name":"들어간 그룹","member_count":7,"weekly_goal_hours":30,"join_policy":"open","visibility":"public"}}"#)
            case "team_join": return G.ok(#""team_id":"\#(G.teamB)""#)
            case "team_status_board": return G.board(G.teamB, name: "들어간 그룹", now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.isPersonal)

        await store.previewInvite(code: "abcd 1234")
        #expect(store.groupState.invitePreview?.name == "들어간 그룹")
        #expect(store.groupState.invitePreview?.memberCount == 7)
        #expect(store.groupState.invitePreview?.canJoin == true)
        let preview = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_preview" }
        #expect(preview?.json["p_code"] as? String == "ABCD1234")
        #expect(preview?.authorization == "Bearer access-token", "앱 안 미리보기는 로그인 토큰을 싣는다(◇39 Phase B)")

        #expect(await store.joinGroup(code: "ABCD1234") == .done)
        #expect(store.selectedGroupID == G.teamB)
        #expect(!store.isPersonal)
        #expect(store.groupState.invitePreview == nil)
    }

    /// 골든 2부(안드로이드 72fecd73 · 맥 몫 4) — 공용 층 `previewGroup` · `joinGroup` 도 코드를 다듬어 싣는다(안드로이드 `normalizeInviteCode` ·
    /// 옛 길 `lookupTeamByCode` · `joinTeam` 과 같은 바이트). 맥 화면은 이미 다듬어 부르므로 두 번 해도 같다.
    @Test("group — 공용 층이 초대 코드를 다듬어 싣는다(미리보기 · 들어가기)")
    func groupServiceNormalizesInviteCode() async throws {
        let host = "group-store-normalize"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_preview": return .init(body: #"{"status":"not_found"}"#)
            case "team_join": return .init(body: #"{"status":"not_found"}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        _ = try await store.service.previewGroup(code: " ab-cd 12\t34 ")
        _ = try await store.service.joinGroup(accessToken: "access-token", code: "ab-cd-1234")
        _ = try await store.service.joinGroupOrTeam(accessToken: "access-token", code: "abcd 1234", mode: .group)
        let codes = GroupStoreStubProtocol.calls(host: host)
            .filter { $0.rpc == "team_preview" || $0.rpc == "team_join" }
            .map { $0.json["p_code"] as? String }
        #expect(codes == ["ABCD1234", "ABCD1234", "ABCD1234"])
    }

    @Test("group — 승인제는 .requested · requests_out 으로 기다리는 중 · 요청 거두기")
    func groupJoinRequestedThenCancel() async {
        let host = "group-store-requested"
        let pending = #"[{"request_id":"r1","team_id":"\#(G.teamB)","name":"승인제 그룹","created_at":"2026-11-26T03:00:00+00:00"}]"#
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return index == 1 ? G.mine([], requestsOut: pending) : G.mine([])
            case "team_join": return .init(body: #"{"status":"requested","team_id":"\#(G.teamB)"}"#)
            case "team_request_cancel": return G.ok()
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        let result = await store.joinGroup(code: "APPR0VAL")
        #expect(result == .requested)
        #expect(result.message == WorkTimerStore.groupRequestedMessage)
        #expect(store.outgoingJoinRequests.map(\.teamId) == [G.teamB])
        #expect(store.isPersonal, "승인 전에는 여전히 개인")

        #expect(await store.cancelJoinRequest(teamID: G.teamB) == .done)
        #expect(store.outgoingJoinRequests.isEmpty)
        #expect(GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_request_cancel" }?.json["p_team_id"] as? String == G.teamB)
    }

    @Test("group — 나가기: 고른 그룹을 나가면 남은 첫 그룹으로 · 그룹장은 넘긴 뒤에만(문구)")
    func groupLeaveFallsBackToRemainingGroup() async {
        let host = "group-store-leave"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine":
                return index == 0 ? G.mine([G.row(G.teamA, "첫 그룹"), G.row(G.teamB, "둘째 그룹")]) : G.mine([G.row(G.teamA, "첫 그룹")])
            case "team_leave": return index == 0 ? G.status("owner_must_transfer") : G.ok()
            case "team_status_board":
                return index == 0 ? G.board(G.teamB, name: "둘째 그룹", now: "2026-11-26T03:00:00+00:00", members: [])
                    : G.board(G.teamA, name: "첫 그룹", now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(await store.selectGroup(G.teamB))

        let refused = await store.leaveGroup(G.teamB)
        #expect(refused == .refused(.ownerMustTransfer, message: "그룹장을 다른 사람에게 넘긴 뒤에 나갈 수 있어요"))
        #expect(store.selectedGroupID == G.teamB)

        #expect(await store.leaveGroup(G.teamB) == .done)
        #expect(store.myGroups.map(\.teamId) == [G.teamA])
        #expect(store.selectedGroupID == G.teamA, "나간 그룹 대신 남은 첫 그룹")
        #expect(store.teamName == "첫 그룹")
    }

    @Test("group — 마지막 그룹을 나가면 개인: 막지 않고(근무 · 단축키 열림) 내 근무는 my_work_state 로")
    func groupLeaveLastBecomesPersonalAndCanWork() async {
        let host = "group-store-personal"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return index == 0 ? G.mine([G.row(G.teamA, "하나뿐")]) : G.mine([])
            case "team_leave": return G.ok()
            case "team_status_board": return G.board(G.teamA, name: "하나뿐", now: "2026-11-26T03:00:00+00:00", members: [])
            case "my_work_state":
                return .init(body: #"{"status":"ok","server_now":"2026-11-26T03:00:00+00:00","week_start":"2026-11-23","open_session":null,"today_seconds":1200,"week_seconds":36000,"presence":"off_work","stale":false}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(await store.leaveGroup(G.teamA) == .done)

        #expect(store.currentTeamID == nil)
        #expect(store.isPersonal)
        #expect(!store.isTeamless, "group 모드의 개인을 합류 패널로 막았다(GR-02)")
        #expect(store.canToggleWorkByShortcut, "개인 근무 단축키가 닫혔다 — 알약 게이트와 짝")
        #expect(store.teamMembers.isEmpty)
        #expect(store.syncMessage != "소속 팀이 없어요 — 팀 코드로 참여해 주세요")
        #expect(GroupStoreStubProtocol.rpcs(host: host).contains("my_work_state"))
        #expect(store.myLiveWeeklySeconds == 36000, "명단 없이도 '이번 주'가 돈다")
    }

    @Test("group 모드라도 서버가 사람 키 근무를 안 받으면(person_work 없음) 지금처럼 막는다")
    func groupWithoutPersonWorkKeepsTeamlessGate() {
        let store = makeGroupStore(host: "group-store-no-person-work", personWork: false) { _, _ in nil }
        defer { stop(store) }
        store.currentTeamID = nil
        #expect(store.isGroupMode)
        #expect(store.isTeamless)
        #expect(!store.isPersonal)
        #expect(!store.canToggleWorkByShortcut)
    }

    // MARK: - group: 목표 · 리그 · 관리

    @Test("group — 주간 목표는 고른 그룹의 team_update{weekly_goal_hours}, 그룹원은 쉬운 문구로 거절")
    func groupWeeklyGoalUsesTeamUpdate() async {
        let host = "group-store-goal"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "owner", goal: 40)])
            case "team_update":
                return index == 0
                    ? .init(body: #"{"status":"ok","team":\#(G.row(G.teamA, "첫 그룹", role: "owner", goal: 12))}"#)
                    : G.status("forbidden")
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(await store.updateTeamGoal(hours: 12))
        #expect(store.teamGoalSeconds == 12 * 3600)
        let update = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_update" }
        #expect(update?.json["p_team_id"] as? String == G.teamA)
        #expect((update?.json["p_patch"] as? [String: Any])?["weekly_goal_hours"] as? Int == 12)
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("set_team_weekly_goal"))

        #expect(!(await store.updateTeamGoal(hours: 13)))
        #expect(store.syncMessage == "주간 목표는 그룹장과 부그룹장만 바꿀 수 있어요")
        #expect(store.teamGoalSeconds == 12 * 3600)
    }

    @Test("group — 리그는 team_league(같은 모양으로 접음 · 내 그룹 여러 줄)")
    func groupLeagueUsesTeamLeague() async throws {
        let host = "group-store-league"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_league":
                return .init(body: #"{"status":"ok","week_start":"2026-11-23","min_visible":3,"rows":[{"team_id":"\#(G.teamA)","name":"첫 그룹","visible_members":4,"avg_seconds":9000,"total_seconds":36000,"working_count":1,"weekly_goal_hours":40,"is_mine":true,"rank":1},{"team_id":"\#(G.teamC)","name":"남의 그룹","visible_members":3,"avg_seconds":100,"total_seconds":300,"working_count":0,"weekly_goal_hours":20,"is_mine":false,"rank":2}]}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        let page = try await store.fetchLeaguePageForCurrentMode(accessToken: "access-token", weekOffset: 0)
        #expect(page.supportsWeekOffset)
        #expect(page.entries.map(\.id) == [G.teamA, G.teamC])
        #expect(page.entries.first?.averageSeconds == 9000)
        #expect(page.entries.first?.center == nil)
        #expect(page.entries.first?.weekStart == "2026-11-23")
        #expect(store.isMyLeagueRow(G.teamA) && !store.isMyLeagueRow(G.teamC))
        #expect(GroupStoreStubProtocol.watchedRPCs(host: host) == ["team_league"])
    }

    @Test("group — 관리: 요청 읽기 · 승인(처리한 줄 지움) · 내 설정(그 줄 prefs 만) · 알림 끄면 인사 말풍선 판정이 꺼짐")
    func groupManageRequestsAndPrefs() async {
        let host = "group-store-manage"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "deputy")])
            case "team_requests":
                return .init(body: #"{"status":"ok","items":[{"request_id":"r1","user":{"user_id":"\#(G.other)","display_name":"새사람","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-11-26T03:00:00+00:00"},{"request_id":"r2","user":null,"created_at":null}]}"#)
            case "team_request_decide": return G.ok()
            case "team_set_my_prefs": return .init(body: #"{"status":"ok","prefs":{"show_work":true,"notify_muted":true,"chat_muted":false,"celebrate":true}}"#)
            case "team_status_board": return G.board(G.teamA, name: "첫 그룹", myRole: "deputy", now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.canManageSelectedGroupRequests && !store.canEditSelectedGroupSettings, "부그룹장: 요청은 ○ · 설정은 ×")

        #expect(await store.loadJoinRequests(teamID: G.teamA) == .done)
        #expect(store.groupState.joinRequests[G.teamA]?.map(\.requestId) == ["r1", "r2"])
        #expect(store.groupState.joinRequests[G.teamA]?.first?.user?.displayName == "새사람")

        #expect(await store.decideJoinRequest(teamID: G.teamA, requestID: "r1", approve: true) == .done)
        #expect(store.groupState.joinRequests[G.teamA]?.map(\.requestId) == ["r2"])
        let decide = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_request_decide" }
        #expect(decide?.json["p_request_id"] as? String == "r1" && decide?.json["p_approve"] as? Bool == true)

        #expect(store.selectedGroupAllowsGreetings)
        #expect(await store.setMyGroupPrefs(teamID: G.teamA, patch: GroupPrefs(notifyMuted: true)) == .done)
        let prefs = GroupStoreStubProtocol.calls(host: host).first { $0.rpc == "team_set_my_prefs" }
        #expect((prefs?.json["p_patch"] as? [String: Any])?.keys.sorted() == ["notify_muted"], "안 바꾸는 칸을 실었다")
        #expect(store.groupPrefs(for: G.teamA)?.notifyMuted == true)
        #expect(!store.selectedGroupAllowsGreetings)
        #expect(store.selectedGroupAllowsCelebration)
    }

    @Test("group — 내보내진 뒤 현황이 not_member 면 목록을 다시 읽어 개인으로")
    func groupBoardNotMemberReloads() async {
        let host = "group-store-kicked"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return index == 0 ? G.mine([G.row(G.teamA, "첫 그룹")]) : G.mine([])
            case "team_status_board": return G.status("not_member")
            case "my_work_state": return .init(body: #"{"status":"ok","today_seconds":0,"week_seconds":0,"presence":"off_work"}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.selectedGroupID == G.teamA)
        await store.refreshTeamStatus()
        #expect(store.selectedGroupID == nil)
        #expect(store.isPersonal)
    }

    @Test("모드가 legacy → group 으로 바뀌면 다음 현황 갱신이 목록부터 읽는다 · group → legacy 면 첫 팀으로 되돌린다")
    func modeFlipBothWays() async {
        let host = "group-store-mode-flip"
        let store = makeGroupStore(host: host, mode: "legacy") { call, _ in
            switch call.rpc {
            case "/rest/v1/memberships":
                return .init(body: #"[{"team_id":"\#(G.teamA)","role":"member","teams":{"name":"첫 팀","weekly_goal_hours":40}}]"#)
            case "my_team_invite_code": return .init(body: "[]")
            case "team_mine": return G.mine([G.row(G.teamA, "첫 팀"), G.row(G.teamB, "둘째")])
            case "team_status_board": return G.board(G.teamB, name: "둘째", now: "2026-11-26T03:00:00+00:00", members: [])
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.currentTeamID == G.teamA && store.groupState.list == nil)

        store.appBootstrap = G.bootstrap(mode: "group")
        store.persistSelectedGroupID(G.teamB)
        await store.refreshTeamStatus()
        #expect(store.groupState.list != nil)
        #expect(store.selectedGroupID == G.teamB, "영속한 고른 그룹으로")

        store.appBootstrap = G.bootstrap(mode: "legacy")
        await store.refreshTeamStatus()
        #expect(store.groupState.list == nil)
        #expect(store.currentTeamID == G.teamA, "되돌리면 지금 길(첫 팀 하나)")
    }

    @Test("로그아웃은 그룹 상태를 비운다(고른 그룹 영속값은 계정 키라 남김)")
    func signOutResetsGroupState() async {
        let host = "group-store-signout"
        let defaults = groupDefaults()
        let store = makeGroupStore(host: host, defaults: defaults) { call, _ in
            call.rpc == "team_mine" ? G.mine([G.row(G.teamA, "첫 그룹")]) : nil
        }
        defer { stop(store) }
        await store.confirmMembership()
        #expect(store.groupState.list != nil)
        store.signOut(notifyServer: false)
        #expect(store.groupState.list == nil)
        #expect(store.myGroups.isEmpty)
        #expect(defaults.string(forKey: WorkTimerStore.groupSelectionKeyPrefix + G.me) == G.teamA)
    }

    // MARK: - 30초 박자 · 팝오버 즉시 새로고침이 보드를 다시 읽는다(검토 ui#1)

    /// 보드 한 장 — 준호(other)가 끊김(stale)인지 · 보이기 켰는지만 바꾼다.
    private nonisolated static func pulseBoard(staleOther: Bool, otherVisible: Bool, now: String) -> GroupStoreStubProtocol.Reply {
        let other = otherVisible
            ? #"{"user_id":"\#(G.other)","display_name":"준호","avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,"focus_mode":false,"work":{"visible":true,"is_working":true,"working_since":"2026-11-26T02:00:00+00:00","today_seconds":3600,"week_seconds":7200,"stale":\#(staleOther)}}"#
            : G.member(G.other, "준호", working: false, today: 0, week: 0, visible: false)
        return G.board(G.teamA, name: "첫 그룹", now: now,
                       members: [G.member(G.me, "나", working: false, today: 0, week: 0), other])
    }

    @Test("group — 30초 박자(workTickIfPossible)는 옛 work_tick 을 타지 않고 보드를 다시 읽는다 · 끊김 · 비공개가 굳지 않는다")
    func groupPollingBeatRereadsBoard() async throws {
        let host = "group-store-beat-board"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹")])
            case "team_status_board":
                // 로그인 때는 준호가 끊김 · 그다음 박자엔 다시 이어짐 · 셋째 박자엔 보이기를 끔.
                switch index {
                case 0: return Self.pulseBoard(staleOther: true, otherVisible: true, now: "2026-11-26T03:00:00+00:00")
                case 1: return Self.pulseBoard(staleOther: false, otherVisible: true, now: "2026-11-26T03:00:30+00:00")
                default: return Self.pulseBoard(staleOther: false, otherVisible: false, now: "2026-11-26T03:01:00+00:00")
                }
            // 켜는 날 전(Phase B 숨김 계정)엔 옛 work_tick 이 산다 — 성공으로 답해도 group 모드는 그 길을 타면 안 된다.
            case "work_tick": return .init(body: #"{"v":1,"server_now":"2026-11-26T03:00:00+00:00","team_id":"\#(G.teamA)","statuses":[],"sessions_active":[],"sessions_weekly":[],"devices":[],"away":null}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmMembership()
        await store.refreshTeamStatus()
        #expect(store.groupBoardMember(G.other)?.work?.stale == true)

        // 박자 한 번 — 실제로 불리는 자리(폴링 본문의 workTickIfPossible)로 잰다.
        let handoff = await store.workTickIfPossible()
        #expect(handoff == .fallback)
        #expect(store.groupBoardMember(G.other)?.work?.stale == false, "박자가 보드를 다시 안 읽어 끊김이 굳었다")
        #expect(store.groupState.board?.now?.date == ISO8601DateFormatter().date(from: "2026-11-26T03:00:30Z"))

        // 팝오버 즉시 새로고침(activateStoredSession fast path) — 같은 길.
        await store.refreshTeamStatusOnDemand()
        #expect(store.groupBoardMember(G.other)?.work?.visible == false, "즉시 새로고침이 보드를 다시 안 읽었다")

        let rpcs = GroupStoreStubProtocol.rpcs(host: host)
        #expect(!rpcs.contains("work_tick"), "group 모드에서 옛 work_tick 을 냈다: \(rpcs)")
        #expect(rpcs.filter { $0 == "team_status_board" }.count == 3)
        #expect(store.legacyWorkTickTeamID == nil)
    }

    @Test("legacy — 박자는 지금처럼 옛 work_tick 한 건(팀 있음) · 보드 · 새 RPC 0건")
    func legacyPollingBeatKeepsWorkTick() async {
        let host = "group-store-beat-legacy"
        let store = makeGroupStore(host: host, mode: "legacy") { call, _ in
            switch call.rpc {
            case "work_tick": return .init(body: #"{"v":1,"server_now":"2026-11-26T03:00:00+00:00","team_id":"\#(G.teamA)","statuses":[],"sessions_active":[],"sessions_weekly":[],"devices":[],"away":null}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        store.currentTeamID = G.teamA
        store.membershipConfirmed = true
        #expect(store.legacyWorkTickTeamID == G.teamA)
        _ = await store.workTickIfPossible()
        let rpcs = GroupStoreStubProtocol.rpcs(host: host)
        #expect(rpcs.first == "work_tick", "legacy 박자가 옛 work_tick 을 안 냈다: \(rpcs)")
        #expect(!rpcs.contains("team_status_board") && !rpcs.contains("team_mine"))
    }

    @Test("adoptGroupBoardSnapshot — 고른 그룹 보드만 원본에 넣고 명단은 안 건드린다(합칠 때 v2 길이 부른다)")
    func adoptBoardSnapshotKeepsRoster() async {
        let host = "group-store-adopt-snapshot"
        let store = makeGroupStore(host: host) { call, _ in
            call.rpc == "team_mine" ? G.mine([G.row(G.teamA, "첫 그룹", role: "member")]) : nil
        }
        defer { stop(store) }
        await store.confirmGroupMembership()
        let roster = [TeamMemberStatus(id: G.me, name: "나", status: .working, updatedAt: nil, currentSessionStartedAt: nil,
                                       weeklyDurationSeconds: 20, todayDurationSeconds: 10)]
        store.teamMembers = roster
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let other = try! decoder.decode(GroupBoard.self, from: Data(G.board(G.teamB, name: "남의 그룹", myRole: "owner",
                                                                            now: "2026-11-26T03:00:00+00:00", members: []).body.utf8))
        store.adoptGroupBoardSnapshot(other, goalWriteGeneration: store.teamGoalWriteGeneration)
        #expect(store.groupState.board == nil, "다른 그룹 보드를 넣었다")
        let mine = try! decoder.decode(GroupBoard.self, from: Data(G.board(G.teamA, name: "새 이름", goal: 30, myRole: "deputy",
                                                                           now: "2026-11-26T03:00:00+00:00", members: []).body.utf8))
        store.adoptGroupBoardSnapshot(mine, goalWriteGeneration: store.teamGoalWriteGeneration)
        #expect(store.groupState.board == mine)
        #expect(store.teamName == "새 이름" && store.teamRole == "deputy" && store.teamGoalSeconds == 30 * 3600)
        #expect(store.teamMembers == roster, "명단은 v2 길이 따로 짓는다")
    }

    // MARK: - 순수: 문구 · 변환

    @Test("상태값 문구는 쉬운 한국어(영어 낱말 없음) · 모르는 값은 일반 문구")
    func statusMessagesArePlainKorean() {
        let words: [RPCStatus] = [.requested, .alreadyMember, .notFound, .expired, .usedUp, .full, .limitTeams, .limitCreated,
                                  .limitDaily, .notAllowed, .nameInvalid, .suspended, .notEnabled, .forbidden, .ownerMustTransfer,
                                  .notMember, .invalid, "brand_new_word"]
        let actions: [GroupAction] = [.create, .joinCode, .joinPublic, .cancelRequest, .leave, .kick, .setRole, .transfer, .disband,
                                      .update, .rotateCode, .decideRequest, .loadRequests, .prefs, .weeklyGoal]
        for word in words {
            for action in actions {
                let text = WorkTimerStore.groupStatusMessage(word, action: action, teamsMax: 5)
                #expect(!text.isEmpty)
                #expect(text.range(of: "[A-Za-z]", options: .regularExpression) == nil, "영어 낱말: \(text)")
            }
        }
        #expect(WorkTimerStore.groupStatusMessage("brand_new_word", action: .create, teamsMax: nil) == "잠시 후 다시 해 주세요")
        #expect(WorkTimerStore.groupStatusMessage(.limitTeams, action: .joinCode, teamsMax: nil) == "그룹을 더 들 수 없어요")
    }

    @Test("리그 줄 변환 — 인원 = 보이기 켠 사람, 평균 = 서버 avg, 센터 없음")
    func leagueRowMapping() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let row = try decoder.decode(LeagueRow.self, from: Data(#"{"team_id":"t","name":"그룹","visible_members":3,"avg_seconds":200,"total_seconds":600,"working_count":2,"weekly_goal_hours":null,"is_mine":false,"rank":4}"#.utf8))
        let entry = TeamLeaderboardEntry(groupLeagueRow: row, weekStart: "2026-11-23")
        #expect(entry.memberCount == 3 && entry.averageSeconds == 200 && entry.workingCount == 2)
        #expect(entry.weeklyGoalHours == TeamWeeklyGoal.defaultGoalHours)
        #expect(entry.participantCount == 3)
        #expect(entry.center == nil)
    }
}

// MARK: - team_rotate_code 답의 invite(계약 판 1 §13-7 — team_mine 과 같은 모양)

extension GroupStoreTests {
    @Test("코드 바꾸기 — 답에 invite 가 있으면 team_mine 을 다시 읽지 않고 그 그룹 줄의 invite 를 바꾼다")
    func rotateCodeAdoptsTheInviteWithoutRereadingTheList() async {
        let host = "group-store-rotate-invite"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "owner", code: "OLDCODE1"), G.row(G.teamB, "둘째", code: "BCODE001")])
            case "team_rotate_code":
                return G.ok(#""invite_code":"NEWCODE1","invite":{"code":"NEWCODE1","link":"https://aing-check.vercel.app/g/NEWCODE1","expires_at":null,"max_uses":5,"uses":0}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmGroupMembership()
        #expect(store.currentTeamID == G.teamA)
        #expect(store.selectedGroupInviteCode == "OLDCODE1")
        let before = GroupStoreStubProtocol.watchedRPCs(host: host).count
        let result = await store.rotateInviteCode(teamID: G.teamA, maxUses: 5)
        #expect(result == .done)
        #expect(Array(GroupStoreStubProtocol.watchedRPCs(host: host).dropFirst(before)) == ["team_rotate_code"],
                "invite 를 받았는데 team_mine 을 또 읽었다")
        let teams = store.groupState.list?.teams ?? []
        #expect(teams.first { $0.teamId == G.teamA }?.invite?.code == "NEWCODE1")
        #expect(teams.first { $0.teamId == G.teamA }?.invite?.maxUses == 5)
        #expect(teams.first { $0.teamId == G.teamB }?.invite?.code == "BCODE001", "다른 그룹 줄의 코드를 건드렸다")
        // 화면('초대' 칸 · 팝오버 참여코드 줄)이 읽는 거울 칸도 새 코드 — 옛 코드(이미 무효)가 새 링크 옆에 남지 않게(검토 must).
        #expect(store.selectedGroupInviteCode == "NEWCODE1", "고른 그룹의 초대 코드 칸이 옛 코드에 머물렀다")
        #expect(store.myTeamInviteCode == "NEWCODE1")
        #expect(store.selectedGroupInviteLink == "https://aing-check.vercel.app/g/NEWCODE1")
    }

    @Test("코드 바꾸기 — 고르지 않은 그룹의 코드를 바꾸면 고른 그룹의 초대 코드 칸은 그대로")
    func rotateCodeOnAnotherGroupKeepsTheSelectedInviteCode() async {
        let host = "group-store-rotate-other"
        let store = makeGroupStore(host: host) { call, _ in
            switch call.rpc {
            case "team_mine":
                return G.mine([G.row(G.teamA, "첫 그룹", role: "owner", code: "OLDCODE1"), G.row(G.teamB, "둘째", role: "owner", code: "BCODE001")])
            case "team_rotate_code":
                return G.ok(#""invite_code":"BNEWCODE","invite":{"code":"BNEWCODE","link":"https://aing-check.vercel.app/g/BNEWCODE","expires_at":null,"max_uses":null,"uses":0}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmGroupMembership()
        #expect(store.currentTeamID == G.teamA)
        #expect(await store.rotateInviteCode(teamID: G.teamB) == .done)
        #expect(store.groupState.list?.teams?.first { $0.teamId == G.teamB }?.invite?.code == "BNEWCODE")
        #expect(store.selectedGroupInviteCode == "OLDCODE1", "다른 그룹 코드를 바꿨는데 고른 그룹 코드 칸이 바뀌었다")
    }

    @Test("코드 바꾸기 — 답에 invite 가 없으면(옛 초안 서버) 지금처럼 team_mine 을 다시 읽는다")
    func rotateCodeWithoutInviteRereadsTheList() async {
        let host = "group-store-rotate-legacy"
        let store = makeGroupStore(host: host) { call, index in
            switch call.rpc {
            case "team_mine": return G.mine([G.row(G.teamA, "첫 그룹", role: "owner", code: index == 0 ? "OLDCODE1" : "NEWCODE1")])
            case "team_rotate_code": return G.ok(#""invite_code":"NEWCODE1""#)
            default: return nil
            }
        }
        defer { stop(store) }
        await store.confirmGroupMembership()
        let before = GroupStoreStubProtocol.watchedRPCs(host: host).count
        #expect(await store.rotateInviteCode(teamID: G.teamA) == .done)
        #expect(Array(GroupStoreStubProtocol.watchedRPCs(host: host).dropFirst(before)) == ["team_rotate_code", "team_mine"])
        #expect(store.selectedGroupInviteCode == "NEWCODE1")
    }
}
