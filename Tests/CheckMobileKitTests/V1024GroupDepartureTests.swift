import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · B43 · #d_oyD6razea9xz〕 그룹에서 내보내지거나 그룹이 해산되면 어느 화면에 있든 한 줄 — '‘○○’ 그룹에서 나가게 됐어요' ·
/// '‘○○’ 그룹이 해산됐어요'. 서버 고침 없음: 이미 오는 `team` 신호 본문(change)으로 가르고, 내 그룹 목록에서 빠질 때 띄운다.
@MainActor
@Suite("1.0.24 — 내보내짐 · 해산 한 줄", .serialized)
struct V1024GroupDepartureTests {
    static let me = V1020GroupsSyncTests.me
    static let other = "b2222222-3333-4444-8555-000000000002"

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static var both: GroupList { decode(GroupList.self, V1020GroupsSyncTests.teamMine) }
    /// '주말 스터디'(g-w)가 빠진 목록.
    static var somaOnly: GroupList {
        decode(GroupList.self, """
        {"status":"ok","mode":"group","teams":[
         {"team_id":"g-soma","name":"소마 15기","role":"member","visibility":"private","join_policy":"open","admin_managed":true,
          "member_count":79,"weekly_goal_hours":30,"pending_requests":0,"chat_unread":5}],"requests_out":[]}
        """)
    }

    static func signal(_ change: String, team: String = "g-w", user: String?) -> TeamChangeSignal {
        let userField = user.map { #","user_id":"\#($0)""# } ?? ""
        return decode(TeamChangeSignal.self, #"{"v":1,"team_id":"\#(team)","change":"\#(change)"\#(userField)}"#)
    }

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "gdepart")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    // MARK: 신호 본문 꺼내기(CheckCore)

    @Test("프레임: 우리 채널의 team 브로드캐스트면 change · team_id · user_id 를 꺼낸다(서버가 덧붙인 id 는 버림) · 다른 이벤트 · 다른 채널 · 깨진 글은 nil")
    func decodesTeamFrame() throws {
        let channel = RealtimeLinkConstants.pokeChannel(userID: Self.me)
        func frame(event: String = "team", topic: String? = nil, payload: String) -> String {
            #"{"event":"broadcast","topic":"\#(topic ?? RealtimeFrame.wireTopic(channel: channel))","ref":null,"#
                + #""payload":{"type":"broadcast","event":"\#(event)","payload":\#(payload)}}"#
        }
        let kicked = try #require(TeamChangeSignal.decode(
            frame: frame(payload: #"{"v":1,"team_id":"g-w","change":"kicked","user_id":"\#(Self.me)","id":"0f1e"}"#), channel: channel))
        #expect(kicked.teamId == "g-w" && kicked.change == .kicked && kicked.userId == Self.me)
        let disbanded = try #require(TeamChangeSignal.decode(frame: frame(payload: #"{"v":1,"team_id":"g-w","change":"disbanded"}"#), channel: channel))
        #expect(disbanded.change == .disbanded && disbanded.userId == nil)

        #expect(TeamChangeSignal.decode(frame: frame(event: "team_chat", payload: #"{"v":1,"team_id":"g-w"}"#), channel: channel) == nil,
                "대화방 새 글 신호를 그룹 변화로 읽었다")
        #expect(TeamChangeSignal.decode(frame: frame(topic: "realtime:poke:someone-else", payload: #"{"team_id":"g-w","change":"kicked"}"#),
                                        channel: channel) == nil, "남의 채널 프레임을 읽었다")
        #expect(TeamChangeSignal.decode(frame: "{not json", channel: channel) == nil)
    }

    // MARK: 한 줄 고르기(GroupsSync)

    @Test("내가 내보내짐: '‘주말 스터디’ 그룹에서 나가게 됐어요' — 신호의 user_id 대소문자는 가리지 않는다")
    func kickedShowsRemovedLine() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        #expect(groups.departureNotice == nil)

        sync.noteTeamChange(Self.signal("kicked", user: Self.me.uppercased()))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹에서 나가게 됐어요")
        #expect(groups.items.map(\.id) == ["g-soma"])
    }

    @Test("해산: '‘주말 스터디’ 그룹이 해산됐어요' — 해산 신호는 user_id 없이 그룹원 모두에게 온다")
    func disbandedShowsDisbandedLine() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)

        sync.noteTeamChange(Self.signal("disbanded", user: nil))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹이 해산됐어요")
    }

    @Test("신호보다 먼저 떠난 읽기가 옛 목록을 들고 와도 까닭을 잃지 않는다 — 빠지는 읽기에서 '해산됐어요'")
    func staleReadKeepsReason() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.noteTeamChange(Self.signal("disbanded", user: nil))
        sync.applyGroups(Self.both, unread: nil)
        #expect(groups.departureNotice == nil, "그룹이 아직 목록에 있는데 한 줄을 띄웠다")
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹이 해산됐어요", "옛 목록 읽기가 해산 까닭을 지웠다")
    }

    @Test("다른 그룹원이 내보내짐 · 나감: 한 줄 없음(그룹원 수만 바뀐다)")
    func otherMemberChangesAreSilent() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.noteTeamChange(Self.signal("kicked", user: Self.other))
        sync.noteTeamChange(Self.signal("left", user: Self.other))
        sync.applyGroups(Self.both, unread: nil)
        #expect(groups.departureNotice == nil)
        // 남의 나감을 내 나감으로 적지 않았다 — 그 뒤 신호 없이 빠지면 모른 채 '나가게 됐어요'(조용히 삼키지 않는다).
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹에서 나가게 됐어요", "다른 그룹원의 나감을 내가 나간 것으로 적었다")
    }

    @Test("신호를 놓쳤다(백그라운드 · 끊김): 까닭을 모르니 '나가게 됐어요' — 해산이었어도 참인 말")
    func missedSignalFallsBackToRemovedLine() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹에서 나가게 됐어요")
    }

    @Test("내가 다른 기기에서 나감(left · 나): 한 줄 없음")
    func leftOnAnotherDeviceIsSilent() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.noteTeamChange(Self.signal("left", user: Self.me))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == nil, "내가 나간 그룹을 '나가게 됐어요'로 알렸다")
    }

    @Test("이 기기에서 내가 나가기 · 해산: 그 자리 안내만(‘…에서 나왔어요’ · '해산한 그룹이에요') — 해산 신호가 와도 한 줄을 겹쳐 띄우지 않는다")
    func selfLeaveAndDisbandAreSilent() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        groups.writeCall = { _ in .ok }
        sync.applyGroups(Self.both, unread: nil)

        #expect(await groups.leave("g-w"))
        #expect(groups.toast == GroupsText.leftToast("주말 스터디"))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == nil, "내가 나간 그룹을 한 번 더 알렸다")

        // 해산(그룹장) — 서버가 해산 신호를 그룹원 모두(나 포함)에게 보낸다.
        sync.applyGroups(Self.both, unread: nil)
        #expect(await groups.disband("g-w"))
        sync.noteTeamChange(Self.signal("disbanded", user: nil))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == nil, "내가 해산한 그룹을 '해산됐어요'로 한 번 더 알렸다")

        // 실패한 나가기는 적어 두지 않는다 — 그 뒤 남이 내보내면 한 줄이 선다.
        sync.applyGroups(Self.both, unread: nil)
        groups.writeCall = { _ in .failed }
        #expect(!(await groups.leave("g-w")))
        sync.noteTeamChange(Self.signal("kicked", user: Self.me))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹에서 나가게 됐어요", "실패한 나가기 표시가 남아 내보내짐을 삼켰다")
    }

    @Test("켜기 되돌림(legacy 목록): 그룹이 다 빠져 보여도 한 줄 없음 · 로그아웃은 적어 둔 까닭과 한 줄을 버린다")
    func legacyListAndResetAreSilent() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.applyGroups(GroupList(status: .ok, mode: .legacy, teams: []), unread: nil)
        #expect(groups.departureNotice == nil, "legacy 목록을 그룹 끝으로 읽었다")

        sync.applyGroups(Self.both, unread: nil)
        sync.noteTeamChange(Self.signal("disbanded", user: nil))
        groups.departureNotice = "남은 한 줄"
        sync.reset()
        groups.reset()
        #expect(groups.departureNotice == nil)
        groups.setVisible(true)
        sync.applyGroups(Self.both, unread: nil)
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹에서 나가게 됐어요", "로그아웃 앞 사람의 해산 까닭이 남았다")
    }

    // MARK: 배선

    @Test("배선: 진짜 전송자의 team 본문이 실시간 러너를 거쳐 그룹 동기화에 닿는다")
    func runnerForwardsLiveTransportTeamChange() async throws {
        let harness = await Self.launched()
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        // 소켓은 connect 전엔 열리지 않는다 — 시험 프로세스 잠금만 이 한 번 푼다.
        let live = try #require(LiveRealtimeTransport(environment: ["CHECK_E2E": "1"]))
        let runner = MobileRealtimeRunner(service: harness.model.context.service, transport: live, clock: harness.model.context.clock,
                                          runsTimers: false)
        runner.groupsSync = sync
        let forward = try #require(live.onTeamChange, "러너가 전송자의 team 본문을 받지 않는다")
        sync.applyGroups(Self.both, unread: nil)
        forward(Self.signal("disbanded", user: nil))
        sync.applyGroups(Self.somaOnly, unread: nil)
        #expect(groups.departureNotice == "‘주말 스터디’ 그룹이 해산됐어요")
    }

    @Test("소스 계약: 전송자는 team 본문을 초인종(onEvent)보다 먼저 넘긴다 · 탭 막대 위 덮개가 한 줄을 그린다")
    func wiring() throws {
        let transport = try IntegrationContractTests.code("Sources/CheckCore/RealtimeTransport.swift").filter { !$0.isWhitespace }
        #expect(transport.contains(
            "ifcase.broadcast(letname)=event,name==RealtimeLinkConstants.teamBroadcastEvent,letonTeamChange=self.onTeamChange,"
                + "letsignal=TeamChangeSignal.decode(frame:text,channel:channel){onTeamChange(signal)}self.emit(event,generation:generation)"),
            "team 본문을 넘기지 않거나 초인종 뒤에 넘긴다 — 다시 읽기가 까닭을 모른 채 끝난다")

        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift").filter { !$0.isWhitespace }
        #expect(root.contains(".overlay(alignment:.bottom){GroupDepartureNoticeOverlay(groups:model.groups)}"), "어느 화면에서든 그리는 덮개가 없다")

        let overlay = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupDepartureNoticeOverlay.swift")
            .filter { !$0.isWhitespace }
        #expect(overlay.contains("AccessibilityNotification.Announcement(text).post()"), "보이스오버가 한 줄을 읽지 않는다")
        #expect(overlay.contains("ifgroups.departureNotice==text{withAnimation{groups.departureNotice=nil}}"), "한 줄이 사라지지 않는다")
    }
}
