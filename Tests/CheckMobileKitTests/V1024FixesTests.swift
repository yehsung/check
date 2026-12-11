@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit
@testable import CheckWidgetsKit

/// 〔1.0.24 · 고장 고치기와 작은 것〕 대표 '지금 하기' 묶음(인계 `.claude/feature-survey-1206/HANDOFF-추천11-기기별.md`).
/// 고친 곳을 되돌리면 빨개지는 시험만 둔다.
@MainActor
@Suite("1.0.24 — 고장 고치기와 작은 것")
struct V1024FixesTests {
    // MARK: F07 — 첫 불러오기 실패면 실패 줄 + [다시 시도] (결재 #d_UB9Z6gH7xC85)

    func message(_ id: Int64) -> GroupChatMessageState {
        GroupChatMessageState(id: id, isMine: false, senderName: "가람", kind: .text("글 \(id)"),
                              sentAt: Date(timeIntervalSince1970: 1_789_000_000 + Double(id)))
    }

    @Test("F07 대화방: 받기 전 = 받는 중 · 첫 쪽 실패 = 실패(‘아직 글이 없어요’ 아님) · [다시 시도]로 받으면 빈 방/글 · 받아 둔 뒤의 실패는 글을 그대로")
    func roomFirstLoadFailure() async {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1024-f07-\(UUID().uuidString)")!)
        var answer: GroupReadResult = .failed
        var calls = 0
        store.readCall = { read in
            guard case .chatPage = read else { return .failed }
            calls += 1
            return answer
        }
        let g = "g-1"
        #expect(store.roomFirstState(g) == .loading, "받기 전인데 '아직 글이 없어요'를 세운다")
        await store.loadRoom(g, markRead: false)
        #expect(calls == 1 && store.roomFirstState(g) == .failed, "첫 쪽을 못 받았는데 실패 줄이 아니다")

        answer = .chatPage([], hasMore: false)
        await store.loadRoom(g, markRead: false)   // [다시 시도]
        #expect(store.roomFirstState(g) == .empty, "받았는데 빈 방이 아니다")

        answer = .chatPage([message(1), message(2)], hasMore: false)
        await store.loadRoom(g, markRead: false)
        #expect(store.roomFirstState(g) == .shown)

        answer = .failed
        await store.loadRoom(g, markRead: false)   // 새 글 신호로 다시 읽다 실패
        #expect(store.roomFirstState(g) == .shown && store.roomMessages[g]?.count == 2, "받아 둔 글을 실패 줄로 덮었다")

        // 받아 둔 빈 방에서 다시 읽기가 실패해도 실패 줄로 바뀌지 않는다(한 번이라도 받았다).
        let h = "g-2"
        answer = .chatPage([], hasMore: false)
        await store.loadRoom(h, markRead: false)
        answer = .failed
        await store.loadRoom(h, markRead: false)
        #expect(store.roomFirstState(h) == .empty)

        // 로그아웃하면 실패 표시도 지운다.
        let k = "g-3"
        await store.loadRoom(k, markRead: false)
        #expect(store.roomFirstState(k) == .failed)
        store.reset()
        #expect(!store.roomFirstFailed.contains(k))
    }

    @Test("F07 대화방: 읽기 함수가 없으면(데모) 받는 중으로 남지 않고 빈 방")
    func roomFirstStateWithoutReader() {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1024-f07d-\(UUID().uuidString)")!)
        #expect(store.roomFirstState("g-demo") == .empty)
    }

    @Test("F07 그룹 화면: 받는 중이면 도는 표시 · 연 뒤 실패면 실패 줄 · 연 앞 실패는 세지 않음")
    func detailLoadFailedRule() {
        let opened = Date(timeIntervalSince1970: 1_789_000_000)
        #expect(!GroupsRules.detailLoadFailed(fetching: false, failedAt: nil, openedAt: opened))
        #expect(GroupsRules.detailLoadFailed(fetching: false, failedAt: opened.addingTimeInterval(2), openedAt: opened))
        #expect(GroupsRules.detailLoadFailed(fetching: false, failedAt: opened, openedAt: opened))
        #expect(!GroupsRules.detailLoadFailed(fetching: true, failedAt: opened.addingTimeInterval(2), openedAt: opened), "다시 받는 중인데 실패 줄")
        #expect(!GroupsRules.detailLoadFailed(fetching: false, failedAt: opened.addingTimeInterval(-60), openedAt: opened), "열기 전 실패를 셌다")
    }

    @Test("F07 배선: 대화방 가운데 줄은 roomFirstState 로 · 그룹 화면과 설정은 현황 실패면 [다시 시도] — 주석을 걷고 본다")
    func f07Wiring() throws {
        let chat = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(chat.contains("switchgroups.roomFirstState(groupID){case.loading:LoadingRow()"), "대화방이 첫 받기 상태를 보지 않는다")
        #expect(chat.contains("LoadFailureRow(GroupsText.roomLoadFailed){Task{awaitgroups.loadRoom(groupID,markRead:true)}}"), "실패 줄의 [다시 시도]가 첫 쪽을 다시 받지 않는다")
        #expect(!chat.contains("ifmessages.isEmpty{Text(GroupsText.roomEmpty)"), "예전 '빈 방' 갈래가 남았다")

        let home = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(home.components(separatedBy: "GroupDetailLoadingView(groups:groups,groupID:groupID,openedAt:openedAt)").count - 1 == 2,
                "그룹 화면 · 설정 둘 다 실패 줄을 쓰지 않는다")
        #expect(home.components(separatedBy: ".onAppear{ifopenedAt==nil{openedAt=now()}}").count - 1 == 2)
        #expect(home.contains("LoadFailureRow(GroupsText.homeLoadFailed){groups.needs(.detail(groupID:groupID))}"))
        #expect(!home.contains("}else{ScrollView{InsetGroup{LoadingRow()"), "도는 표시만 남는 예전 갈래가 남았다")
    }
}

extension V1024FixesTests {
    // MARK: F09 — 구글 로그인 창 완료 처리기가 메인 밖에서 와도 꺼지지 않게 (결재 #d_0hQrVzU9RDoa)

    @Test("F09 배선: 로그인 창 완료 처리기는 @Sendable 이고 결과만 들고 메인으로 넘어가 끝낸다 — 주석을 걷고 본다")
    func f09WebAuthCompletionIsSendable() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift").filter { !$0.isWhitespace }
        #expect(code.contains("ASWebAuthenticationSession(url:url,callbackURLScheme:callbackScheme){@Sendable[weakself]callback,errorin"),
                "완료 처리기가 @Sendable 이 아니다 — @MainActor 클래스 안이라 메인 격리로 추론돼 메인 밖 호출에서 꺼진다")
        #expect(code.contains("Task{@MainActor[weakself]inself?.finish(result)}"), "메인으로 넘어가 끝내지 않는다")
        #expect(!code.contains("guardletselfelse{return}ifleterror=erroras?ASWebAuthenticationSessionError"), "예전 처리기 몸통이 남았다")
    }
}

extension V1024FixesTests {
    // MARK: F42 — 그룹 없는 사람의 '나' 탭 지난주 돌아보기에 60시간 목표를 그리지 않는다 (결재 #d_ExX55bmveAg7)

    @Test("F42 규칙: 개인 = 목표 0 · 그룹 = 고른 그룹 목표 → 처음 든 그룹 → 기본 60 · 목표 0 이면 칩 없음")
    func recordsGoalRule() {
        #expect(MeStore.recordsGoalSeconds(personal: true, selectedGroupHours: 15, profileHours: 40) == 0, "개인에게 목표를 지어냈다")
        #expect(MeStore.recordsGoalSeconds(personal: false, selectedGroupHours: 15, profileHours: 40) == 15 * 3600, "고른 그룹 목표가 아니다")
        #expect(MeStore.recordsGoalSeconds(personal: false, selectedGroupHours: nil, profileHours: 40) == 40 * 3600)
        #expect(MeStore.recordsGoalSeconds(personal: false, selectedGroupHours: nil, profileHours: nil) == TeamWeeklyGoal.defaultGoalHours * 3600)
        let start = Date(timeIntervalSince1970: 1_789_000_000)
        let none = WeeklyRetro(weekStart: start, totalSeconds: 7_200, goalSeconds: 0, previousWeekSeconds: 0, sessionCount: 2,
                               busiestDayIndex: nil, busiestDaySeconds: 0)
        #expect(!MeText.retroShowsGoal(none) && !none.metGoal)
        #expect(MeText.retroShowsGoal(none.withGoal(40 * 3600)))
    }

    @Test("F42 스토어: group 모드에서 든 그룹이 없으면 기록 목표 0 · 화면 회고도 0 — legacy 무소속은 지금처럼 60")
    func personalRecordsHaveNoGoal() async throws {
        // 든 그룹이 없으니 프로필 팀 칸을 기다리지 않는다(기다리면 시한까지 멈춘다) — 소속 읽기는 아래에서 직접 기다린다.
        let harness = await RankMeHarness(label: "v1024-f42-personal", waitsForProfile: false) { request in
            if request.path == "/rest/v1/memberships" { return .json("[]") }
            // 개인은 기록을 읽을 때마다 소속을 한 번 다시 읽는다(팀 칸이 비어서) — group 모드 답(든 그룹 없음)을 바로 준다.
            if request.path == "/rest/v1/rpc/team_mine" { return .json(#"{"status":"ok","mode":"group","teams":[]}"#) }
            return MeStoreTests.rootResponder(request)
        }
        defer { harness.tearDown() }
        await harness.model.session.refreshProfile(joinsRunning: true)
        #expect(!harness.me.isPersonalRecords, "legacy(그룹 화면 꺼짐) 무소속을 개인으로 봤다")
        harness.model.groups.setVisible(true)
        #expect(harness.model.session.groupList?.groups.isEmpty == true, "전제: 내 그룹 목록을 받았고 비었다")
        #expect(harness.me.isPersonalRecords)
        await harness.me.loadRecords()
        let retro = try #require(harness.me.retroForDisplay)
        #expect(retro.goalSeconds == 0 && harness.me.retro?.goalSeconds == 0, "그룹 없는 사람의 회고에 \(retro.goalSeconds / 3600)시간 목표")
        #expect(!MeText.retroShowsGoal(retro))
    }

    @Test("F42 배선: 회고 칩은 목표가 있을 때만(두 갈래 다) — 주석을 걷고 본다")
    func f42Wiring() throws {
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeRecordsViews.swift").filter { !$0.isWhitespace }
        #expect(view.components(separatedBy: "ifletretro,MeText.retroShowsGoal(retro){chip(retro)}").count - 1 == 2, "목표 없는 회고에 칩을 세운다")
        #expect(!view.contains("ifletretro{chip(retro)}"))
        let records = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreRecords.swift").filter { !$0.isWhitespace }
        #expect(records.contains("letgoalSeconds=Self.recordsGoalSeconds(personal:isPersonalRecords,selectedGroupHours:selectedGroupGoalHours,"),
                "기록 계산이 개인 · 고른 그룹 규칙을 쓰지 않는다")
    }

    // MARK: F10 — 위젯 '내 오늘'이 그룹 없이 혼자 근무하는 사람에게도 오늘 · 이번 주를 보인다 (결재 #d_5uL4k8Zd5vCr)

    @Test("F10 위젯 모델: noGoal 이면 목표 0 이어도 '소속 없음'이 아니라 내 오늘 · '이번 주 2.0시간'(퍼센트 없음) · 옛 스냅샷은 그대로")
    func widgetPersonalMe() throws {
        let now = Date(timeIntervalSince1970: 1_789_000_000)
        var snapshot = WidgetSnapshot(generatedAt: now)
        snapshot.me = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 600, weekSeconds: 7_200, goalHours: 0,
                                        status: .off, noGoal: true)
        guard case .me(let me) = AingWidgetMyTodayState(snapshot: snapshot, at: now) else {
            Issue.record("혼자 근무하는 사람에게 '그룹에 들면 보여요'를 띄운다")
            return
        }
        #expect(!me.hasGoal && me.todaySeconds == 600 && me.weekCaption == "2.0시간", "\(me.weekCaption)")

        snapshot.me = NowStore.widgetNoTeamMe
        #expect(AingWidgetMyTodayState(snapshot: snapshot, at: now) == .noTeam, "legacy 무소속 안내가 사라졌다")

        // 앱이 쓰고 위젯이 읽는 길(JSON): noGoal 이 살아남고, 옛 스냅샷(칸 없음)은 nil.
        let me2 = WidgetSnapshot.Me(working: true, sessionStartedAt: now, todaySeconds: 1, weekSeconds: 2, goalHours: 0, noGoal: true)
        let back = try JSONDecoder().decode(WidgetSnapshot.Me.self, from: JSONEncoder().encode(me2))
        #expect(back.noGoal == true)
        let old = try JSONDecoder().decode(WidgetSnapshot.Me.self, from: Data(#"{"working":false,"todaySeconds":0,"weekSeconds":0,"goalHours":40}"#.utf8))
        #expect(old.noGoal == nil)
        guard case .me(let team) = AingWidgetMyTodayState(snapshot: { var s = snapshot; s.me = old; return s }(), at: now) else {
            Issue.record("목표 있는 사람이 '내 오늘'이 아니다")
            return
        }
        #expect(team.hasGoal && team.weekCaption == "0.0/40시간")
    }

    @Test("F10 위젯 배선: 목표가 없으면 퍼센트 · 막대 없이 한 줄 — 주석을 걷고 본다")
    func f10WidgetWiring() throws {
        let view = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgets.swift").filter { !$0.isWhitespace }
        #expect(view.contains("ifme.hasGoal{ViewThatFits(in:.horizontal){weekRow("), "목표 없는 사람에게도 퍼센트 줄을 그린다")
        #expect(view.contains("}else{ViewThatFits(in:.horizontal){weekPlainRow(AingWidgetText.weekLine(me.weekCaption))weekPlainRow(me.weekCaption)}}"))
    }
}

extension V1024FixesTests {
    // MARK: F13 — 그룹 개편 뒤 남은 '팀' 문구 (결재 #d_LcRB4xuxzOji)

    @Test("F13: 차단 확인 창 · 위젯 고르기 설명에 '팀'이 남지 않는다")
    func f13NoTeamWording() {
        #expect(BlockReportText.blockConfirmScopeNote == "순위판·그룹 현황의 이름은 그대로 남아요.")
        #expect(AingWidgetText.workingGalleryDescription == "지금 근무 중인 사람을 우리 그룹부터 보여 줘요.")
        #expect(!BlockReportText.blockConfirmScopeNote.contains("팀") && !AingWidgetText.workingGalleryDescription.contains("팀"))
    }
}

extension V1024FixesTests {
    // MARK: F25 — 운영자가 이름을 가린 그룹에 한 줄 안내 (결재 #d_omVfQ263wPhw)

    @Test("F25: team_mine 의 name_hidden 을 읽어 카드에 싣는다 · 없거나 false 면 꺼짐")
    func f25NameHiddenDecoded() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let hidden = try decoder.decode(GroupSummary.self, from: Data(#"{"team_id":"g-1","name":"주말 스터디","role":"owner","name_hidden":true}"#.utf8))
        #expect(hidden.nameHidden == true)
        #expect(GroupsServerMapping.card(hidden, board: nil, myUserID: "me").nameHidden, "가린 이름 깃발을 카드에 싣지 않았다")
        let plain = try decoder.decode(GroupSummary.self, from: Data(#"{"team_id":"g-2","name":"평범","role":"member"}"#.utf8))
        #expect(!GroupsServerMapping.card(plain, board: nil, myUserID: "me").nameHidden)
        #expect(!GroupsText.nameHiddenNote.contains("바꾸면"), "이름을 바꿔도 풀리지 않는다 — 바꾸면 보인다고 하지 않는다")
    }

    @Test("F25 배선: 그룹 화면 · 설정 둘 다 가린 이름 한 줄 — 주석을 걷고 본다")
    func f25Wiring() throws {
        let home = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(home.components(separatedBy: "ifcard.nameHidden{GroupNameHiddenNote()").count - 1 == 2, "그룹 화면 · 설정 중 안내가 빠진 곳이 있다")
        #expect(home.contains("Text(GroupsText.nameHiddenNote)"))
    }
}

extension V1024FixesTests {
    // MARK: F03 — 토큰 · 미니게임 순위가 고른 그룹 · [전체]를 따른다 (결재 #d_KHHsREmO0EVL 추천 11가지)

    private static func rankLaunched(_ label: String) async -> PushHarness {
        let harness = PushHarness(label: label)
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        return harness
    }

    private static func bodies(_ harness: PushHarness, _ rpc: String) -> [String] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }.compactMap(\.bodyText)
    }

    @Test("F03 규칙: 그룹 화면이 없으면 범위 없음(지금 바이트) · [전체] = global · 그룹 칩 = group + 그 그룹 id")
    func rankArgumentsRule() {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1024-f03-\(UUID().uuidString)")!)
        store.apply(items: [GroupChipItem(id: "g-1", name: "주말", memberCount: 3), GroupChipItem(id: "g-2", name: "소마", memberCount: 80)],
                    cards: [])
        #expect(store.rankArguments == .none, "legacy 에 범위를 실었다")
        store.setVisible(true)
        store.selectRankingGroup("g-2")
        #expect(store.rankArguments == GroupRankArguments(scope: .group, teamID: "g-2"))
        store.selectRankingAll()
        #expect(store.rankArguments == GroupRankArguments(scope: .global, teamID: nil))
    }

    @Test("F03 순위 탭: 토큰 · 미니게임(오늘 · 어제 1등 · 역대) 요청에 칩의 범위를 싣고, 칩을 바꾸면 신선해도 그 범위로 다시 받는다")
    func rankingsCarryScope() async throws {
        let harness = await Self.rankLaunched("v1024-f03-rank")
        defer { harness.tearDown() }
        let groups = harness.model.groups
        let rankings = harness.model.rankings
        groups.setVisible(true)
        groups.apply(items: [GroupChipItem(id: "g-w", name: "주말", memberCount: 3)], cards: [])
        groups.selectRankingGroup("g-w")
        harness.rpc.mutate {
            $0["token_usage_board"] = .json("[]")
            $0["minigame_board"] = .json("[]")
            $0["minigame_yesterday_winner"] = .json("null")
            $0["minigame_alltime_board"] = .json("[]")
        }

        rankings.select(board: .tokens)
        await rankings.loadTokens()
        let token = try #require(Self.bodies(harness, "token_usage_board").last)
        #expect(token.contains(#""p_scope":"group""#) && token.contains(#""p_team_id":"g-w""#), "그룹 칩인데 범위를 싣지 않았다: \(token)")

        let before = Self.bodies(harness, "token_usage_board").count
        groups.selectRankingAll()
        rankings.refreshIfStale()   // 화면의 onChange 가 부르는 것
        #expect(await baseWaitUntil { Self.bodies(harness, "token_usage_board").count > before }, "칩을 [전체]로 바꿨는데 다시 받지 않았다(신선도에 막힘)")
        let global = try #require(Self.bodies(harness, "token_usage_board").last)
        #expect(global.contains(#""p_scope":"global""#) && !global.contains("p_team_id\":\"g-w"), "\(global)")

        groups.selectRankingGroup("g-w")
        rankings.select(board: .minigame)
        await rankings.loadMiniGame()
        // 판을 고를 때 떠난 받기와 겹치면 뒤에 떠난 쪽만 어제 1등까지 간다 — 그 요청을 기다린다.
        #expect(await baseWaitUntil { !Self.bodies(harness, "minigame_yesterday_winner").isEmpty }, "어제 1등을 묻지 않았다")
        let mini = try #require(Self.bodies(harness, "minigame_board").last)
        let winner = try #require(Self.bodies(harness, "minigame_yesterday_winner").last)
        #expect(mini.contains(#""p_scope":"group""#) && mini.contains(#""p_team_id":"g-w""#), "\(mini)")
        #expect(winner.contains(#""p_scope":"group""#) && winner.contains(#""p_team_id":"g-w""#), "어제 1등이 범위를 따르지 않는다: \(winner)")
        await rankings.loadMiniGameAllTime()
        let allTime = try #require(Self.bodies(harness, "minigame_alltime_board").last)
        #expect(allTime.contains(#""p_scope":"group""#) && allTime.contains(#""p_team_id":"g-w""#), "\(allTime)")
    }

    @Test("F03 게임 탭: 오늘 순위 · 어제 1등 · 역대도 같은 범위 · 칩이 바뀌면 60초 안이어도 요약을 다시 받는다")
    func gamesHubCarriesScope() async throws {
        let harness = await Self.rankLaunched("v1024-f03-games")
        defer { harness.tearDown() }
        let groups = harness.model.groups
        let hub = harness.model.games.miniGames
        groups.setVisible(true)
        groups.apply(items: [GroupChipItem(id: "g-w", name: "주말", memberCount: 3)], cards: [])
        groups.selectRankingAll()
        harness.rpc.mutate {
            $0["minigame_board"] = .json("[]")
            $0["minigame_yesterday_winner"] = .json("null")
            $0["minigame_alltime_board"] = .json("[]")
        }
        let kind = try #require(MiniGameKind.phoneCases.first)
        await hub.loadBoard(kind, withWinner: true)
        let mini = try #require(Self.bodies(harness, "minigame_board").last)
        let winner = try #require(Self.bodies(harness, "minigame_yesterday_winner").last)
        #expect(mini.contains(#""p_scope":"global""#) && winner.contains(#""p_scope":"global""#), "\(mini) · \(winner)")
        await hub.performLoadAllTimeBoard(kind)
        #expect(Self.bodies(harness, "minigame_alltime_board").last?.contains(#""p_scope":"global""#) == true)

        hub.refreshSummariesIfStale()
        await baseYield(turns: 30)
        let afterFirst = Self.bodies(harness, "minigame_board").count
        hub.refreshSummariesIfStale()
        await baseYield(turns: 30)
        #expect(Self.bodies(harness, "minigame_board").count == afterFirst, "60초 안에 같은 범위로 또 받았다")
        groups.selectRankingGroup("g-w")
        hub.refreshSummariesIfStale()
        #expect(await baseWaitUntil { Self.bodies(harness, "minigame_board").count > afterFirst }, "칩이 바뀌었는데 요약을 다시 받지 않았다")
        #expect(Self.bodies(harness, "minigame_board").last?.contains(#""p_team_id":"g-w""#) == true)
    }

    @Test("F03 배선: 순위 탭이 칩 범위가 바뀌면 다시 받기를 부른다 — 주석을 걷고 본다")
    func f03Wiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains(".onChange(of:groups?.rankArguments){_,_instore.refreshIfStale()}"))
    }
}

extension V1024FixesTests {
    // MARK: F06 — 대결 8종이 그룹 모드를 알아본다 · 오목 채팅 자유 글 · 대결 순위 범위 (결재 #d_jQ7S9XzwRvQy)

    @Test("F06 호스트: 서버 문이 group 이면 대결 8종 모두 group 모드 · 대결 전체 스위치가 꺼졌으면 [전체]에 '켜면 보여요' · 로그아웃이면 legacy")
    func duelStoresSeeGroupMode() async throws {
        let harness = PushHarness(label: "v1024-f06-host")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        defer { harness.tearDown() }
        let m = harness.model
        func modes() -> [Bool] {
            [m.gomoku.duelGroup.isGroupMode, m.chess.duelGroup.isGroupMode, m.tetris.duelGroup.isGroupMode, m.rummy.duelGroup.isGroupMode,
             m.reversi.duelGroup.isGroupMode, m.crossyDuel.duelGroup.isGroupMode, m.alkkagi.duelGroup.isGroupMode, m.mahjong.duelGroup.isGroupMode]
        }
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(#"{"status":"ok","mode":"group","features":{"groups_ui":true,"global_rank":true}}"#)
        }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.session.bootstrap?.resolvedMode.isGroup == true, "전제: 세션이 group 문을 받았다")
        #expect(modes() == Array(repeating: true, count: 8), "대결 스토어가 그룹 모드를 모른다: \(modes())")

        m.groups.applyRankSwitches(RankVisibility().setting(.duel, .global, false))
        m.gomoku.duelGroup.setRankQuery(.global)
        #expect(m.gomoku.duelGroup.needsRankOptIn, "대결 전체 스위치가 꺼졌는데 [전체] 빈 표를 '아무도 없음'으로 그린다")

        await m.session.signOut()
        #expect(modes() == Array(repeating: false, count: 8), "로그아웃 뒤에도 앞사람 모드가 남았다")
    }

    @Test("F06 규칙: [내 그룹] = group(내 그룹 전부) · [전체] = global · 처음(범위 없음)은 [내 그룹]")
    func duelRankScopeRule() {
        #expect(DuelRankScopeRules.choice(.legacy) == .myGroups)
        #expect(DuelRankScopeRules.choice(.group()) == .myGroups && DuelRankScopeRules.choice(.global) == .everyone)
        #expect(DuelRankScopeRules.query(.myGroups) == .group() && DuelRankScopeRules.query(.everyone) == .global)
    }

    @Test("F06 배선: 호스트를 그룹 스토어에 잇고 · 오목 채팅은 group 모드면 입력칸 · 키보드 단추 없이 '빠른 문구만' · 순위 여덟에 [내 그룹 | 전체] — 주석을 걷고 본다")
    func f06Wiring() throws {
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift").filter { !$0.isWhitespace }
        #expect(model.contains("host.groups=self.groups"))
        let context = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileContext.swift").filter { !$0.isWhitespace }
        #expect(context.contains("extensionMobileGomokuHost:DuelGroupGatesSource{"))
        let chat = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesGomokuChat.swift").filter { !$0.isWhitespace }
        #expect(chat.contains("privatevarfreeTextAllowed:Bool{!store.duelGroup.isGroupMode}"))
        #expect(chat.contains("ifisExpanded{iffreeTextAllowed{composer.padding(.top,6)}elseifstore.chatNotice!=DuelGroupText.quickPhrasesOnly{statusLine(DuelGroupText.quickPhrasesOnly"),
                "group 모드에서 입력칸이 선다")
        #expect(chat.contains("ifisCompact,freeTextAllowed{keyboardButton}") && chat.contains("if!isExpanded,freeTextAllowed{keyboardButton}"))
        let files = ["GamesGomokuRanking", "GamesChessRanking", "GamesTetrisDuelRanking", "GamesReversiRanking", "GamesRummyRanking",
                     "GamesMahjongScreen", "GamesAlkkagiScreen", "GamesCrossyDuelScreen"]
        for file in files {
            let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/\(file).swift").filter { !$0.isWhitespace }
            #expect(code.contains("DuelRankScopeBar(duelGroup:") && code.contains(".selectRankQuery(query)"), "\(file) 순위에 범위 고르기가 없다")
        }
    }
}
