import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.23 · 프로필 화면 검토 1차 고침〕 `.claude/profile-1205/review-ios-result.md` — 꼭-1(데모 훅이 Release 를 깸) · 꼭-2(새 그룹원이
/// '같은 그룹 아님'으로 굳음) · SE 시트 처음 높이 · R-1~R-5. 고친 곳을 되돌리면 빨개지는 시험만 둔다.
@MainActor
@Suite("1.0.23 — 프로필 검토 고침", .serialized)
struct V1023ProfileReviewFixTests {
    typealias P = V1023PersonProfileTests

    // MARK: 꼭-1 — 데모 이름은 #if DEBUG 안에서만

    /// 〔1.0.24 · 재검토 2차 T-2〕 `MobileDemoGroups.` 하나만 보던 것을 데모 이름 전부(`MobileDemo*` · `MobileStub*`)로 넓혔다 —
    /// 다른 데모 훅이 DEBUG 밖으로 새도 맥 스위트 · Debug 시뮬레이터는 초록이고 Release 아카이브에서야 멈춘다.
    @Test("꼭-1: Demo/ 밖 CheckMobileKit 의 데모 이름(MobileDemo* · MobileStub*)은 모두 #if DEBUG 안 — 밖이면 Release 빌드가 'cannot find' 로 멈춘다")
    func demoGroupsHooksAreDebugOnly() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let base = root.appendingPathComponent("Sources/CheckMobileKit")
        let walker = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        let demoName = try Regex(#"MobileDemo[A-Za-z0-9]*|MobileStub[A-Za-z0-9]*"#)
        var checked = 0
        var outside: [String] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            let relative = String(url.path.dropFirst(root.path.count + 1))
            guard !relative.hasPrefix("Sources/CheckMobileKit/Demo/") else { continue }
            for row in GamesChessDemoRouteTests.debugScopedLines(try GamesChessDemoRouteTests.strippedSource(relative))
            where row.line.contains(demoName) {
                checked += 1
                if !row.isDebugOnly { outside.append("\(relative): \(row.line.trimmingCharacters(in: .whitespaces))") }
            }
        }
        #expect(outside.isEmpty, "#if DEBUG 밖: \(outside)")
        #expect(checked >= 1, "데모 이름을 한 곳도 못 찾았다 — 경로가 틀렸다(공허한 초록 방지)")
    }

    // MARK: 꼭-2 — 낡은 보드에 그 사람이 없으면 한 번 다시 받는다

    @Test("꼭-2: 입구 그룹 보드가 열 때 낡았고 그 사람이 없으면 '같은 그룹 아님'이 아니라 받는 중 · 다시 받아 달라고 한다")
    func staleBoardWithoutPersonRefetches() {
        var input = GroupProfileInput(key: P.key("u-new", origin: .groupChat), selectedGroupID: "g-soma", myGroups: [P.weekend, P.soma],
                                      loadedBoards: ["g-w"], rows: [:], directoryTeamIDs: ["g-w"], staleAtOpenBoards: ["g-w"])
        var state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.needsDetail == "g-w" && state.openGroupID == "g-w", "낡은 보드로 '같은 그룹 아님'을 굳혔다")
        #expect(state.actions.block && state.tileArea == .loading, "받는 중에도 ⋯[차단]은 있고 타일은 '불러오는 중'이다")

        // 1:1 머리(입구 그룹 없음)도 디렉터리가 겹친다는 그룹이 낡았으면 같은 길.
        input.key = P.key("u-new", group: nil, origin: .conversation)
        state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.needsDetail == "g-w")

        // 받은 뒤(낡음에서 빠짐)에도 없으면 그때 '같은 그룹 아님'.
        input.key = P.key("u-new", origin: .groupChat)
        input.staleAtOpenBoards = []
        #expect(GroupProfileRules.state(input).kind == .outsideGroup)

        // 다시 받기가 연 뒤 실패 — 실패 줄 · 저절로 거듭 부르지 않는다.
        input.staleAtOpenBoards = ["g-w"]
        input.failedBoards = ["g-w"]
        state = GroupProfileRules.state(input)
        #expect(state.tileArea == .failed(.board("g-w")) && state.needsDetail == nil)

        // 내 그룹이 아닌 그룹은 묻지 않는다.
        input = GroupProfileInput(key: P.key("u-new", group: "g-other", origin: .groupChat), myGroups: [P.weekend],
                                  loadedBoards: ["g-w"], staleAtOpenBoards: ["g-w"])
        #expect(GroupProfileRules.state(input).kind == .outsideGroup, "디렉터리 겹침도 입구도 아닌 내 그룹 보드를 다시 받았다")

        // 〔재검토 2차 T-1〕 1:1 머리에서 고른 그룹(g-soma · 새 보드 · 그 사람 없음)이 먼저고, 낡은 g-w 는 디렉터리로만 겹친다 —
        // 디렉터리 반쪽이 없으면 g-soma 만 보고 '같은 그룹 아님'으로 굳는다.
        input = GroupProfileInput(key: P.key("u-new", group: nil, origin: .conversation), selectedGroupID: "g-soma", myGroups: [P.weekend, P.soma],
                                  loadedBoards: ["g-w", "g-soma"], rows: [:], directoryTeamIDs: ["g-w", "g-soma"], staleAtOpenBoards: ["g-w"])
        state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.needsDetail == "g-w" && state.openGroupID == "g-w", "디렉터리로만 겹친 낡은 보드를 다시 받지 않았다")
    }

    @Test("꼭-2(스토어 거쳐): 10분 묵은 보드에 새 그룹원이 없으면 받아 달라고 하고, 새로 받은 보드에 있으면 프로필이 선다")
    func newMemberAfterStaleBoardThroughStore() {
        let opened = P.boardNow.addingTimeInterval(10 * 60)
        let store = P.storeWithDana(fetchedAt: P.boardNow)
        store.canReport = true
        let chars = AppUserCharacterDirectory(knownIDs: [])
        let key = P.key("u-new", origin: .groupChat)
        func state(at now: Date) -> GroupProfileState {
            GroupProfileRules.state(GroupProfileInput.make(key: key, groups: store, messages: nil, characters: chars, now: now, openedAt: opened))
        }
        var current = state(at: opened)
        #expect(current.kind == .loading && current.needsDetail == "g-w", "10분 묵은 보드로 새 그룹원을 '같은 그룹 아님'으로 굳혔다")

        store.applyBoard("g-w", Self.decode(GroupBoard.self, """
        {"status":"ok","now":"2026-09-17T05:15:05Z","members":[{"user_id":"u-dana","display_name":"다나"},
         {"user_id":"u-new","display_name":"새사람","work":{"visible":true,"is_working":false,"today_seconds":0,"week_seconds":0}}]}
        """), at: opened.addingTimeInterval(3))
        current = state(at: opened.addingTimeInterval(3))
        #expect(current.kind == .resting && current.name == "새사람" && current.actions.report, "새로 받았는데 프로필이 서지 않았다")
    }

    @Test("꼭-2(스토어 거쳐 · 재검토 2차 T-1): 다시 받은 보드에도 그 사람이 없으면 그때 '같은 그룹 아님' · 다시 받아 달라고 하지 않는다(고리 없음)")
    func newMemberStillMissingAfterRefetch() {
        let opened = P.boardNow.addingTimeInterval(10 * 60)
        let store = P.storeWithDana(fetchedAt: P.boardNow)
        store.canReport = true
        let chars = AppUserCharacterDirectory(knownIDs: [])
        let key = P.key("u-new", origin: .groupChat)
        func state(at now: Date) -> GroupProfileState {
            GroupProfileRules.state(GroupProfileInput.make(key: key, groups: store, messages: nil, characters: chars, now: now, openedAt: opened))
        }
        #expect(state(at: opened).needsDetail == "g-w")
        store.applyBoard("g-w", Self.decode(GroupBoard.self, """
        {"status":"ok","now":"2026-09-17T05:15:05Z","members":[{"user_id":"u-dana","display_name":"다나"}]}
        """), at: opened.addingTimeInterval(3))
        let after = state(at: opened.addingTimeInterval(3))
        #expect(after.kind == .outsideGroup && after.needsDetail == nil, "다시 받아도 없는 사람을 또 받아 달라고 한다")
    }

    // MARK: R-4 — 정말 뒤로 갔다 온 때만 다시 연 것으로(재검토 2차)

    @Test("R-4: 뒤로 갔다(background) 돌아오면 다시 연 시각 · 알림 센터 · 제어 센터(inactive → active)는 아니다 · 한 번 쓰면 깃발을 내린다")
    func reopenOnlyAfterBackground() {
        let now = P.boardNow
        var wasBackground = false
        #expect(GroupProfileRules.reopenedAt(step: .inactive, wasBackground: &wasBackground, now: now) == nil)
        #expect(GroupProfileRules.reopenedAt(step: .active, wasBackground: &wasBackground, now: now) == nil, "알림 센터만 내렸다 올렸는데 다시 열었다")
        #expect(GroupProfileRules.reopenedAt(step: .inactive, wasBackground: &wasBackground, now: now) == nil)
        #expect(GroupProfileRules.reopenedAt(step: .background, wasBackground: &wasBackground, now: now) == nil && wasBackground)
        #expect(GroupProfileRules.reopenedAt(step: .inactive, wasBackground: &wasBackground, now: now) == nil && wasBackground)
        #expect(GroupProfileRules.reopenedAt(step: .active, wasBackground: &wasBackground, now: now) == now && !wasBackground)
        #expect(GroupProfileRules.reopenedAt(step: .active, wasBackground: &wasBackground, now: now) == nil, "한 번 돌아온 것을 두 번 셌다")
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    // MARK: R-3 — 정지된 사람을 내가 차단했으면 [차단 해제]

    @Test("R-3: 정지 + 내가 차단 → ⋯ = [차단 해제]만 · 정지 + 차단 안 함 → [차단]")
    func suspendedAndBlockedOffersUnblock() {
        var row = P.workingRow
        row.suspended = true
        let blocked = GroupProfileRules.state(P.input(row, blocked: true))
        #expect(blocked.kind == .suspended && blocked.actions == GroupProfileActions(unblock: true), "정지된 사람 차단을 프로필에서 풀 길이 없다")
        let open = GroupProfileRules.state(P.input(row, blocked: false))
        #expect(open.actions == GroupProfileActions(block: true))
    }

    // MARK: R-5 — refreshDetail 의 받기 시작 · 끝 배선

    @Test("R-5: refreshDetail 이 받기 시작 · 끝을 스토어에 적는다 — 500 이면 실패 시각 · 받는 중 비움 · 받아 둔 보드 그대로, 받으면 실패를 지움")
    func refreshDetailRecordsFetchFlags() async throws {
        let harness = PushHarness(label: "gdetail")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        groups.setVisible(true)
        sync.applyGroups(Self.decode(GroupList.self, V1020GroupsSyncTests.teamMine), unread: nil)
        // 〔재검토 2차 F1〕 200 → 500 차례 — 실패 뒤에도 받아 둔 보드 · 받은 시각이 그대로인지 · 받는 동안 '받는 중'인지(시작 배선)도 잰다.
        harness.rpc.mutate {
            $0["team_status_board"] = .json(V1020GroupsSyncTests.board)
            $0["team_person_ranking"] = .json(V1020GroupsSyncTests.ranking)
            $0["team_requests"] = .json(#"{"status":"ok","items":[]}"#)
        }
        await sync.refreshDetail("g-w")
        #expect(groups.boardFailedAt["g-w"] == nil && groups.boards["g-w"] != nil)
        let fetchedAt = try #require(groups.boardFetchedAt["g-w"])
        #expect(groups.boardFetching.isEmpty)

        harness.rpc.mutate { $0["team_status_board"] = MobileStubResponse(status: 500, body: Data(#"{"message":"boom"}"#.utf8), delay: 0.3) }
        let running = Task { await sync.refreshDetail("g-w") }
        #expect(await baseWaitUntil { groups.boardFetching == ["g-w"] }, "받기 시작을 적지 않았다 — [다시 시도] 동안 실패 줄이 남는다")
        await running.value
        #expect(groups.boardFailedAt["g-w"] != nil, "받기 실패를 적지 않았다")
        #expect(groups.boardFetching.isEmpty, "받기가 끝났는데 받는 중으로 남았다")
        #expect(groups.boards["g-w"] != nil && groups.boardFetchedAt["g-w"] == fetchedAt, "실패가 받아 둔 보드를 버렸다")

        harness.rpc.mutate { $0["team_status_board"] = .json(V1020GroupsSyncTests.board) }
        await sync.refreshDetail("g-w")
        #expect(groups.boardFailedAt["g-w"] == nil && groups.boardFetchedAt["g-w"] != nil && groups.boards["g-w"] != nil)
        #expect(groups.boardFetching.isEmpty)
    }

    // MARK: 소스 계약 — 화면 배선(아이폰 전용 파일이라 맥 스위트가 못 그린다)

    @Test("소스 계약: SE 시트 처음 높이 · 신고 보내는 중 끌어 닫기 막기 · 받은 뒤에만 차단 · 1:1 머리 탈퇴 상대 막기 · 돌아오면 다시 연 것으로")
    func wiring() throws {
        let person = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupPersonSheet.swift").filter { !$0.isWhitespace }
        #expect(person.contains("MessagesBlockConfirmSheet(peerName:key.fallbackName,startsLarge:true,"), "프로필 위 차단 확인이 반쯤에서 시작한다")
        #expect(person.contains("andBlock:mode==.reportAndBlock,startsLarge:true,onSent:{ifmode==.reportAndBlock{block()}else{reported()}}"),
                "프로필 위 신고 시트가 반쯤에서 시작하거나 [신고하고 차단]의 차단 갈래가 바뀌었다")
        // 〔1.0.24 · 재검토 2차〕 다시 연 시각은 순수 판정(`reopenedAt` — background 를 지난 뒤 active 만)이 준다.
        #expect(person.contains(".onChange(of:scenePhase){_,phaseinletstep:GroupProfileRules.SceneStep=phase==.background?.background:(phase==.active?.active:.inactive)ifletreopenedAt=GroupProfileRules.reopenedAt(step:step,wasBackground:&wasBackground,now:now()){openedAt=reopenedAt}}"),
                "돌아왔을 때 연 시각을 다시 두지 않거나 알림 센터만 내려도 다시 둔다(R-4)")

        let report = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift").filter { !$0.isWhitespace }
        #expect(report.contains("_detent=State(initialValue:startsLarge?.large:.medium)"))
        #expect(report.contains(".presentationDetents([.medium,.large],selection:$detent).interactiveDismissDisabled(isSending)"), "보내는 중에 끌어 닫힌다(R-2)")
        #expect(report.contains("GroupSheetChrome(title:title,closeDisabled:isSending){"), "보내는 중에 머리 ✕ 로 닫힌다(재검토 2차)")
        let chrome = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupSheetViews.swift").filter { !$0.isWhitespace }
        // 1.0.25 새 디자인 §10: ✕ 모양(기호 17 · label)이 붙었다 — 막는 자리(.disabled(closeDisabled))는 그대로.
        #expect(chrome.contains("Button{dismiss()}label:{Image(systemName:\"xmark\").font(.system(size:17,weight:.semibold)).foregroundStyle(MobileTheme.label)}.disabled(closeDisabled)"))
        // 〔1.0.24 · 그룹 사진〕 그룹 신고는 [그룹 이름] · [그룹 사진] 고르기 뒤의 대상(`resolved`)을 보낸다 — 받은 뒤에만 onSent 인 차례는 그대로.
        #expect(report.contains("letsent=awaitgroups.report(resolved,reason:reason,detail:reason==.other?detail:nil)isSending=falseifsent{dismiss()onSent()}"),
                "신고가 받아지기 전에 onSent(= 차단)를 부른다")

        let block = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesBlockSheets.swift").filter { !$0.isWhitespace }
        #expect(block.contains("_detent=State(initialValue:startsLarge?.large:.medium)"))
        #expect(block.contains(".presentationDetents([.medium,.large],selection:$detent)"))

        let conversation = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(conversation.contains("store.readOnlyBlock(for:peerID)!=.peerDeletedelse{returnnil}"), "1:1 머리에서 탈퇴한 상대 프로필이 열린다(R-1)")

        let ui = try IntegrationContractTests.code("ios/UITests/AingCheckPersonProfileTests.swift").filter { !$0.isWhitespace }
        #expect(ui.components(separatedBy: "tryrequireSmallScreen(app)").count - 1 == 2, "작은 화면 UI 시험이 기기 크기를 보지 않는다")
        #expect(ui.contains("XCTAssertNotNil(close,\"신고시트✕(닫기)가없다\")close?.tap()XCTAssertTrue(app.staticTexts[\"다나님을신고할까요?\"].waitForNonExistence"),
                "작은 화면 UI 시험이 꽉 높이 신고 시트를 끌어 내리기로 닫는다 — 반쯤에서 멈출 수 있다")
    }
}
