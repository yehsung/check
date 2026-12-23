import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.23 · 사람 프로필〕 대표 "모바일에서 특히 그룹 목록에서 사람 클릭하면 아무것도 안뜨는게 이상해 … 프로필에 상대방 정보같은거 몇개 띄어주고
/// 메세지 보내기 버튼도 있고" · 결재 #d_8dQ72Rrka7eq "대결 신청은 빼고 시안대로". 인계 .claude/profile-1205/handoff-ios.md 7절.
/// - 판정(`GroupProfileRules.state`)은 평평한 입력으로 상태마다 잰다(CheckCore 생성자가 필요 없다).
/// - 오늘 · 이번 주 셈은 보드 JSON 을 디코드해 잰다(두 번 세기 · 끊김 · `board.now` 없음 · 자정 넘김).
/// - 스토어(받아 둔 보드 · 비우는 자리 셋) · `GroupsSync.applyDetail` · 소스 계약(서버 호출 없음 · 대결 없음 · 차단 확인 한 곳).
/// - 〔12-05 덧붙임〕 두 폰을 하나로 정한 여덟 가지(서버 등수 · 디렉터리 밖 상태 메시지 · 같은 그룹 아님 단추 · 신고만 뒤 닫기 ·
///   별명 누르기 · 방금 시작 · 받기 실패 줄 · 디렉터리 받기 전) + 낡은 보드(60초 다시 받기 · 실패 뒤 90초 끊김).
@MainActor
@Suite("1.0.23 — 사람 프로필")
struct V1023PersonProfileTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static let weekend = GroupChipItem(id: "g-w", name: "주말 스터디", memberCount: 6)
    static let soma = GroupChipItem(id: "g-soma", name: "호두 연구소", memberCount: 79)
    static let algo = GroupChipItem(id: "g-algo", name: "알고리즘 모각코", memberCount: 31)
    static let boardNowText = "2026-09-17T05:05:00Z"
    static let boardNow = ISO8601DateFormatter().date(from: boardNowText)!

    static func key(_ id: String = "u-dana", group: String? = "g-w", origin: GroupProfileOrigin = .groupHome, isMe: Bool = false) -> PersonProfileKey {
        PersonProfileKey(userID: id, fallbackName: "다나", groupID: group, origin: origin, isMe: isMe)
    }

    static let workingRow = GroupProfileBoardRow(name: "다나", photoURL: URL(string: "https://example.invalid/dana.jpg"), character: "aing_rainbow",
                                                 role: .deputy, statusMessage: "오늘은 디자인 마감", isWorking: true,
                                                 workingSince: boardNow.addingTimeInterval(-(2 * 3600 + 13 * 60)), todaySeconds: 20400,
                                                 weekSeconds: 83700)

    static func rank(_ ids: [String]) -> [GroupPersonRankRowState] {
        ids.enumerated().map { GroupPersonRankRowState(id: $0.element, name: $0.element, seconds: 100_000 - $0.offset * 1000) }
    }

    /// 주말 스터디(보드 · 순위 · 목표 20시간)에 다나가 있는 기본 입력.
    static func input(_ row: GroupProfileBoardRow = workingRow, key: PersonProfileKey = key(), groups: [GroupChipItem] = [weekend],
                      blocked: Bool? = false) -> GroupProfileInput {
        GroupProfileInput(key: key, selectedGroupID: "g-w", myGroups: groups, loadedBoards: ["g-w"], rows: ["g-w": row],
                          rankRows: ["g-w": rank(["u-minjun", "u-dana", "me", "u-harin"])], goalHours: ["g-w": 20], blockedByMe: blocked)
    }

    // MARK: 상태마다

    @Test("근무 중: '근무 중 · 2시간 13분째' · 빛 · 타일 셋(오늘 · 이번 주 + 목표 막대 · 순위 2위 4명 중) · 꼬리표 · 사진 · 단추 다")
    func working() {
        let state = GroupProfileRules.state(Self.input())
        #expect(state.kind == .working)
        guard case .working(let since)? = state.work else { Issue.record("근무 줄이 없다"); return }
        #expect(GroupProfileRules.workingLine(since: since, now: Self.boardNow) == "근무 중 · 2시간 13분째")
        #expect(state.mood == .working && state.characterID == "aing_rainbow")
        #expect(state.tileArea == .tiles(GroupProfileTiles(todaySeconds: 20400, weekSeconds: 83700, goalProgress: 1,
                                                           goalMet: true, rank: 2, rankTotal: 4)))
        #expect(state.roleBadge == GroupsText.roleDeputy && state.statusMessage == "오늘은 디자인 마감")
        #expect(state.photoURL != nil)
        #expect(state.actions == GroupProfileActions(message: .enabled, report: true, block: true, reportAndBlock: true))
        #expect(state.sharedGroups.map(\.id) == ["g-w"] && state.openGroupName == "주말 스터디")
        #expect(state.needsDetail == nil, "보드 · 순위가 다 있는데 다시 받아 달라고 한다")
    }

    @Test("끊김: '연결 끊김' · 표정 lost · 타일은 보드 원값")
    func disconnected() {
        var row = Self.workingRow
        row.stale = true
        let state = GroupProfileRules.state(Self.input(row))
        #expect(state.kind == .disconnected && state.work == .disconnected && state.mood == .lost)
        guard case .tiles(let tiles) = state.tileArea else { Issue.record("타일이 없다"); return }
        #expect(tiles.todaySeconds == 20400 && tiles.weekSeconds == 83700)
    }

    @Test("쉬는 중: '쉬는 중' · 빛 없음(표정 plain) · 타일 있음")
    func resting() {
        var row = Self.workingRow
        row.isWorking = false
        row.workingSince = nil
        let state = GroupProfileRules.state(Self.input(row))
        #expect(state.kind == .resting && state.work == .resting && state.mood == .plain)
        if case .tiles = state.tileArea {} else { Issue.record("쉬는 사람의 타일이 사라졌다") }
    }

    @Test("근무 숨김: 근무 줄 · 타일 통째 없음 · 상태 메시지 · 같이 있는 그룹은 있음")
    func workHidden() {
        let row = GroupProfileBoardRow(name: "서연", statusMessage: "조용히 공부 중", workVisible: false)
        let state = GroupProfileRules.state(Self.input(row))
        #expect(state.kind == .workHidden && state.work == nil && state.tileArea == .none)
        #expect(state.statusMessage == "조용히 공부 중" && state.sharedGroups.map(\.id) == ["g-w"])
        #expect(state.actions.message == .enabled && state.actions.report)
    }

    @Test("정지: 이름 · 캐릭터 · '이용 정지'만 — 사진 · 상태 메시지 · 근무 · 타일 · 같이 있는 그룹 · 메시지 없음, ⋯ = [차단]")
    func suspended() {
        var row = Self.workingRow
        row.suspended = true
        let state = GroupProfileRules.state(Self.input(row))
        #expect(state.kind == .suspended && state.mutedChip == GroupsText.suspendedMember)
        #expect(state.photoURL == nil && state.statusMessage == nil && state.work == nil && state.tileArea == .none && state.sharedGroups.isEmpty)
        #expect(state.characterID == "aing_rainbow" && state.name == "다나")
        #expect(state.actions == GroupProfileActions(block: true))
    }

    @Test("내가 차단: '차단한 사람' · ⋯ = [차단 해제]만 · 메시지 없음")
    func blockedByMe() {
        let state = GroupProfileRules.state(Self.input(blocked: true))
        #expect(state.kind == .blockedByMe && state.mutedChip == BlockReportText.blockedListTitle)
        #expect(state.photoURL == nil && state.tileArea == .none && state.sharedGroups.isEmpty && state.statusMessage == nil)
        #expect(state.actions == GroupProfileActions(unblock: true))
    }

    @Test("차단 목록 모름: 차단 모양이 아니고 [메시지 보내기]는 보이되 잠김")
    func blockedUnknown() {
        let state = GroupProfileRules.state(Self.input(blocked: nil))
        #expect(state.kind == .working)
        #expect(state.actions.message == .locked)
    }

    @Test("보드 받는 중: kind loading · 타일 자리 로딩 · '같은 그룹 아님'이 아니다 · 받아 달라고 한다")
    func loading() {
        var input = Self.input()
        input.loadedBoards = []
        input.rows = [:]
        input.directoryTeamIDs = ["g-w"]
        let state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.tileArea == .loading && state.needsDetail == "g-w")
        #expect(state.sharedGroups.map(\.id) == ["g-w"], "디렉터리 겹침 칩이 받는 동안에도 서야 한다")
        #expect(state.photoURL == nil && state.work == nil)
    }

    @Test("다시 고르기: 연 그룹 보드에 없으면 받아 둔 다른 내 그룹 → 디렉터리 겹침(받는 중) → 둘 다 없으면 '같은 그룹 아님'")
    func reselect() {
        var somaRow = Self.workingRow
        somaRow.role = .owner
        var input = GroupProfileInput(key: Self.key(origin: .groupChat), selectedGroupID: "g-w", myGroups: [Self.weekend, Self.soma],
                                      loadedBoards: ["g-w", "g-soma"], rows: ["g-soma": somaRow],
                                      rankRows: ["g-soma": Self.rank(["u-dana"])])
        var state = GroupProfileRules.state(input)
        #expect(state.openGroupID == "g-soma" && state.roleBadge == GroupsText.roleOwner, "다른 내 그룹 보드에서 다시 고르지 않았다")
        guard case .tiles(let tiles) = state.tileArea else { Issue.record("타일이 없다"); return }
        #expect(tiles.rank == 1 && tiles.rankTotal == 1)

        input.rows = [:]
        input.loadedBoards = ["g-w"]
        input.directoryTeamIDs = ["g-soma"]
        state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.openGroupID == "g-soma" && state.needsDetail == "g-soma")

        input.directoryTeamIDs = nil
        state = GroupProfileRules.state(input)
        #expect(state.kind == .outsideGroup)
        // 덧붙임 3: 같은 그룹이 아니면 서버가 보내기를 거절한다 — 1:1 머리 밖에서는 단추를 뺀다.
        #expect(state.actions == GroupProfileActions(block: true), "그룹 대화방에서 연 '같은 그룹 아님'에 [메시지 보내기]가 섰다")
        input.key = Self.key(group: nil, origin: .conversation)
        #expect(GroupProfileRules.state(input).actions == GroupProfileActions(message: .enabled, block: true), "1:1 머리의 '같은 그룹 아님'은 단추가 있다(시트만 닫힘)")
    }

    @Test("같은 그룹 아님: 근무 줄 · 타일 · 칩 없음 · 사진 없음(입력에 사진이 있어도)")
    func outsideGroup() {
        var input = Self.input(key: Self.key(group: nil, origin: .conversation))
        input.rows = [:]
        input.loadedBoards = ["g-w"]
        let state = GroupProfileRules.state(input)
        #expect(state.kind == .outsideGroup && state.photoURL == nil && state.work == nil && state.tileArea == .none && state.sharedGroups.isEmpty)
        #expect(state.roleBadge == nil && state.statusMessage == nil)
    }

    @Test("덧붙임 8: 1:1 머리에서 디렉터리를 못 받았으면 '같은 그룹 아님'이 아니다 — 안 불렀으면 부탁 · 받는 중 · 연 뒤 실패면 실패 줄 · 받은 뒤 겹침 없을 때만 '같은 그룹 아님'")
    func conversationWithoutDirectory() {
        var input = Self.input(key: Self.key(group: nil, origin: .conversation))
        input.rows = [:]
        input.loadedBoards = []
        input.directoryTeamIDs = nil
        input.inDirectory = false

        input.directoryLoad = .notRequested
        var state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.tileArea == .loading && state.needsDirectory, "디렉터리를 받기 전에 '같은 그룹 아님'으로 그렸다")
        #expect(state.photoURL == nil && state.sharedGroups.isEmpty && state.actions.block)

        input.directoryLoad = .loading
        state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.tileArea == .loading && !state.needsDirectory, "받는 중인데 또 부탁한다")

        input.directoryLoad = .failed
        state = GroupProfileRules.state(input)
        #expect(state.tileArea == .failed(.directory) && !state.needsDirectory, "연 뒤 받기가 실패했는데 실패 줄이 없다")

        input.directoryLoad = .loaded
        state = GroupProfileRules.state(input)
        #expect(state.kind == .outsideGroup && !state.needsDirectory)

        // 받아 둔 보드에 있으면 디렉터리 없이도 그 그룹이다.
        input.directoryLoad = .notRequested
        input.rows = ["g-w": Self.workingRow]
        input.loadedBoards = ["g-w"]
        state = GroupProfileRules.state(input)
        #expect(state.kind == .working && !state.needsDirectory)
    }

    @Test("덧붙임 2: 근무 숨김의 상태 메시지는 디렉터리에 있는 사람일 때만(디렉터리 받기 전 · 없는 사람은 숨김) — 근무가 보이는 사람은 그대로")
    func hiddenWorkStatusNeedsDirectory() {
        let hidden = GroupProfileBoardRow(name: "서연", statusMessage: "조용히 공부 중", workVisible: false)
        var input = Self.input(hidden)
        #expect(GroupProfileRules.state(input).statusMessage == "조용히 공부 중")
        input.inDirectory = false
        #expect(GroupProfileRules.state(input).statusMessage == nil, "디렉터리에 없는 사람(서로 차단)의 상태 메시지가 보인다")
        input.inDirectory = true
        input.directoryLoad = .loading
        #expect(GroupProfileRules.state(input).statusMessage == nil, "디렉터리를 받기 전에 상태 메시지를 보였다")
        var visible = Self.input()
        visible.inDirectory = false
        #expect(GroupProfileRules.state(visible).statusMessage == "오늘은 디자인 마감", "근무가 보이는 사람까지 숨겼다")
    }

    @Test("덧붙임 6: 근무 시작 1분 안은 '근무 중 · 방금 시작했어요' — 60초부터 지금 규칙('1분째')")
    func justStarted() {
        let start = Self.boardNow
        #expect(GroupProfileRules.workingLine(since: start, now: start) == "근무 중 · 방금 시작했어요")
        #expect(GroupProfileRules.workingLine(since: start, now: start.addingTimeInterval(59)) == "근무 중 · 방금 시작했어요")
        #expect(GroupProfileRules.workingLine(since: start, now: start.addingTimeInterval(60)) == GroupsText.profileWorking(GroupsRules.hoursMinutes(60)))
        #expect(!GroupProfileRules.workingLine(since: start, now: start.addingTimeInterval(60)).contains("0분째"))
        #expect(GroupProfileRules.workingLine(since: nil, now: start) == "근무 중")
    }

    @Test("덧붙임 7: 연 그룹 보드 받기가 연 뒤 실패하면 '불러오지 못했어요' 줄(다시 시도 = 그 그룹) · 저절로 다시 부르지 않는다 · 다시 받는 중이면 로딩")
    func boardLoadFailed() {
        var input = Self.input()
        input.loadedBoards = []
        input.rows = [:]
        input.directoryTeamIDs = ["g-w"]
        input.failedBoards = ["g-w"]
        var state = GroupProfileRules.state(input)
        #expect(state.kind == .loading && state.tileArea == .failed(.board("g-w")) && state.needsDetail == nil)
        input.fetchingBoards = ["g-w"]
        state = GroupProfileRules.state(input)
        #expect(state.tileArea == .loading && state.needsDetail == "g-w", "다시 받는 중인데 실패 줄이 남았다")

        // 나도 같다(내 줄 프로필).
        var me = Self.input(key: Self.key("me", isMe: true))
        me.isMe = true
        me.loadedBoards = []
        me.rows = [:]
        me.failedBoards = ["g-w"]
        #expect(GroupProfileRules.state(me).tileArea == .failed(.board("g-w")))
    }

    @Test("덧붙임 2절: 열려 있는 동안 보드가 60초보다 낡으면 다시 받아 달라고 한다(값은 그대로) · 연 뒤 실패면 자동으로 거듭 부르지 않고 실패 줄 · 열 때 낡았으면 근무 줄 · 세 칸이 '불러오는 중'")
    func staleBoardRefetch() {
        var input = Self.input()
        input.boardAge = ["g-w": 50]
        #expect(GroupProfileRules.state(input).needsDetail == nil)
        // 1분 틱 여유(안드로이드 3차 F3): 지난 틱에 받아 59초쯤 된 보드도 이번 틱에 받는다 — 2분마다로 늘어지지 않게.
        input.boardAge = ["g-w": 59]
        #expect(GroupProfileRules.state(input).needsDetail == "g-w", "틱마다 1번이 아니라 2분마다로 늘어진다")
        input.boardAge = ["g-w": 61]
        var state = GroupProfileRules.state(input)
        #expect(state.needsDetail == "g-w", "낡은 보드를 다시 받지 않는다")
        #expect(state.kind == .working && state.work != nil, "열려 있는 동안 다시 받을 때 이전 값을 걷었다(깜박임)")
        input.failedBoards = ["g-w"]
        state = GroupProfileRules.state(input)
        #expect(state.needsDetail == nil, "연 뒤 실패했는데 저절로 다시 부른다(안드로이드 끝없는 고리)")
        #expect(state.refreshFailed == .board("g-w") && state.kind == .working, "받아 둔 값 아래 [다시 시도]가 없다")
        input.fetchingBoards = ["g-w"]
        #expect(GroupProfileRules.state(input).refreshFailed == nil, "[다시 시도]로 다시 받는 중인데 실패 줄이 남았다")

        // 열 때 이미 낡은 보드: 근무 줄 · 세 칸을 그리지 않고 받는 중 · 이름 · 꼬리표 · 단추는 그대로.
        var opened = Self.input()
        opened.boardAge = ["g-w": 40 * 60]
        opened.staleAtOpenBoards = ["g-w"]
        state = GroupProfileRules.state(opened)
        #expect(state.kind == .loading && state.work == nil && state.tileArea == .loading && state.mood == .plain, "낡은 근무 시간을 한 번 보였다")
        #expect(state.needsDetail == "g-w" && state.roleBadge == GroupsText.roleDeputy && state.actions.message == .enabled)
        opened.failedBoards = ["g-w"]
        state = GroupProfileRules.state(opened)
        #expect(state.tileArea == .failed(.board("g-w")) && state.needsDetail == nil && state.work == nil)
        #expect(!GroupProfileRules.boardExpired(age: 90, failed: true) && GroupProfileRules.boardExpired(age: 91, failed: true))
        #expect(!GroupProfileRules.boardExpired(age: 3600, failed: false), "실패하지 않았는데 끊김으로 봤다")
    }

    @Test("나: [내 프로필 고치기] · ⋯ 없음 · 같이 있는 그룹 줄 없음 · 근무 보이기를 끈 그룹이면 타일 대신 한 줄")
    func me() {
        var input = Self.input(key: Self.key("me", isMe: true))
        input.isMe = true
        input.rows = ["g-w": Self.workingRow]
        var state = GroupProfileRules.state(input)
        #expect(state.kind == .me && state.actions == GroupProfileActions(editMine: true) && !state.actions.hasMenu)
        #expect(state.sharedGroups.isEmpty)
        if case .tiles = state.tileArea {} else { Issue.record("내 타일이 없다") }
        input.myShowWork = ["g-w": false]
        state = GroupProfileRules.state(input)
        #expect(state.tileArea == .myRowHidden)
    }

    @Test("여러 그룹: 연 그룹 = 입구 그룹 · 1:1 머리는 고른 그룹이 겹치면 그것 아니면 items 순서 첫 겹침 · 칩은 연 그룹이 맨 앞 · 내 목록 밖 그룹은 안 나온다")
    func manyGroups() {
        var input = GroupProfileInput(key: Self.key(group: "g-soma", origin: .rankings), selectedGroupID: "g-w",
                                      myGroups: [Self.weekend, Self.soma, Self.algo], loadedBoards: ["g-w", "g-soma"],
                                      rows: ["g-w": Self.workingRow, "g-soma": Self.workingRow], directoryTeamIDs: ["g-algo", "g-other"])
        var state = GroupProfileRules.state(input)
        #expect(state.openGroupID == "g-soma")
        #expect(state.sharedGroups.map(\.id) == ["g-soma", "g-w", "g-algo"], "연 그룹이 맨 앞이 아니거나 내 목록 밖 그룹이 섰다: \(state.sharedGroups.map(\.id))")

        input.key = Self.key(group: nil, origin: .conversation)
        state = GroupProfileRules.state(input)
        #expect(state.openGroupID == "g-w", "고른 그룹이 겹치는데 그것을 안 골랐다")
        input.selectedGroupID = "g-none"
        state = GroupProfileRules.state(input)
        #expect(state.openGroupID == "g-w", "items 순서 첫 겹침이 아니다")

        input.directoryTeamIDs = nil
        input.rows = ["g-soma": Self.workingRow]
        state = GroupProfileRules.state(input)
        #expect(state.sharedGroups.map(\.id) == ["g-soma"], "디렉터리가 비어도 보드에 있는 그룹은 나와야 한다")
    }

    @Test("덧붙임 1 순위: 서버 등수(동점이면 같은 등수) · 'N명 중' = 줄 수 · 등수가 없으면 줄 자리 + 1 · 줄에 없으면 순위 타일 없음 · 순위를 아직 안 받았으면 받아 달라고 한다")
    func rankTile() {
        let found = GroupProfileRules.rank(of: "b", in: Self.rank(["a", "b", "c"]))
        #expect(found?.rank == 2 && found?.total == 3)
        let tied = [GroupPersonRankRowState(id: "a", name: "a", seconds: 9000, rank: 1),
                    GroupPersonRankRowState(id: "b", name: "b", seconds: 7200, rank: 2),
                    GroupPersonRankRowState(id: "c", name: "c", seconds: 7200, rank: 2),
                    GroupPersonRankRowState(id: "d", name: "d", seconds: 60, rank: 4)]
        let third = GroupProfileRules.rank(of: "c", in: tied)
        #expect(third?.rank == 2 && third?.total == 4, "동점인데 자리 순번을 썼다")
        #expect(tied.enumerated().map { $0.element.displayRank(index: $0.offset) } == [1, 2, 2, 4], "그룹 화면 · 순위 탭 숫자가 서버 등수가 아니다")
        var input = Self.input()
        input.rankRows = ["g-w": Self.rank(["u-minjun"])]
        guard case .tiles(let tiles) = GroupProfileRules.state(input).tileArea else { Issue.record("타일이 없다"); return }
        #expect(tiles.rank == nil)
        input.rankRows = [:]
        #expect(GroupProfileRules.state(input).needsDetail == "g-w")
    }

    @Test("목표를 모르면 막대가 없다")
    func noGoal() {
        var input = Self.input()
        input.goalHours = [:]
        guard case .tiles(let tiles) = GroupProfileRules.state(input).tileArea else { Issue.record("타일이 없다"); return }
        #expect(tiles.goalProgress == nil && !tiles.goalMet)
    }

    @Test("신고 함수가 없으면 [신고] · [신고하고 차단]이 없다 · 메시지 스토어가 없으면 차단 · 차단 해제도 없다")
    func actionsFollowCapabilities() {
        var input = Self.input()
        input.canReport = false
        #expect(GroupProfileRules.state(input).actions == GroupProfileActions(message: .enabled, block: true))
        input.canBlock = false
        input.blockedByMe = nil
        #expect(GroupProfileRules.state(input).actions == GroupProfileActions(message: .locked))
    }

    // MARK: 오늘 · 이번 주 셈(보드 JSON)

    static func member(_ work: String, now: String? = boardNowText) -> (GroupBoardMember, Date?) {
        let board = decode(GroupBoard.self, """
        {"status":"ok",\(now.map { #""now":"\#($0)","# } ?? "")"members":[{"user_id":"u-dana","display_name":"다나",\(work)}]}
        """)
        return (board.members![0], board.now?.date)
    }

    @Test("근무 중 · board.now 있음: 지금 = board.now 면 원값, 10분 뒤면 원값 + 600(두 번 세지 않음)")
    func totalsWorking() {
        let (member, boardNow) = Self.member(#""work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}"#)
        let at = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: Self.boardNow, isMe: false)
        #expect(at.today == 20400 && at.week == 93900)
        let later = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: Self.boardNow.addingTimeInterval(600), isMe: false)
        #expect(later.today == 21000 && later.week == 94500)
    }

    @Test("끊김: 지금을 10분 옮겨도 원값 그대로")
    func totalsStale() {
        let (member, boardNow) = Self.member(#""work":{"visible":true,"is_working":true,"stale":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}"#)
        let later = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: Self.boardNow.addingTimeInterval(600), isMe: false)
        #expect(later.today == 20400 && later.week == 93900)
    }

    @Test("board.now 가 없으면 원값 그대로(자라지 않는다)")
    func totalsNoBoardNow() {
        let (member, boardNow) = Self.member(#""work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}"#, now: nil)
        #expect(boardNow == nil)
        let later = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: Self.boardNow.addingTimeInterval(600), isMe: false)
        #expect(later.today == 20400 && later.week == 93900)
    }

    @Test("자정(KST)을 넘기면 오늘의 닫힌 몫은 0 — 오늘은 자정부터 연 몫만")
    func totalsAfterMidnight() {
        let (member, boardNow) = Self.member(#""work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}"#)
        // 2026-09-18 00:30 KST = 2026-09-17 15:30Z
        let nextDay = ISO8601DateFormatter().date(from: "2026-09-17T15:30:00Z")!
        let totals = GroupProfileRules.workTotals(member: member, boardNow: boardNow, now: nextDay, isMe: false)
        #expect(totals.today == 1800)
    }

    @Test("근무 칸이 visible=false 인 응답과 work 칸이 통째로 없는 응답이 같은 답(근무 숨김)")
    func hiddenWorkSameAnswer() {
        let now = Self.boardNow
        let (hidden, n1) = Self.member(#""work":{"visible":false}"#)
        let (missing, n2) = Self.member(#""status_message":"안녕""#)
        let a = GroupProfileBoardRow(member: hidden, boardNow: n1, now: now, isMe: false, knownCharacters: [])
        let b = GroupProfileBoardRow(member: missing, boardNow: n2, now: now, isMe: false, knownCharacters: [])
        for row in [a, b] {
            let state = GroupProfileRules.state(Self.input(row))
            #expect(state.kind == .workHidden && state.tileArea == .none && state.work == nil)
        }
    }

    @Test("보드 줄 → 입력: 모르는 캐릭터 id 는 버린다 · 빈 사진 주소는 없음 · 정지된 내 줄은 정지가 아니다")
    func boardRowMapping() {
        let board = Self.decode(GroupBoard.self, """
        {"status":"ok","now":"\(Self.boardNowText)","members":[
         {"user_id":"u-a","display_name":"가","character":"aing_rainbow","avatar_url":"","role":"deputy"},
         {"user_id":"u-b","display_name":"나","character":"future_cat","suspended":true}]}
        """)
        let a = GroupProfileBoardRow(member: board.members![0], boardNow: board.now?.date, now: Self.boardNow, isMe: false, knownCharacters: ["aing_rainbow"])
        #expect(a.character == "aing_rainbow" && a.photoURL == nil && a.role == .deputy)
        let b = GroupProfileBoardRow(member: board.members![1], boardNow: board.now?.date, now: Self.boardNow, isMe: true, knownCharacters: ["aing_rainbow"])
        #expect(b.character == nil && !b.suspended)
    }

    // MARK: 스토어

    static let storeBoard = """
    {"status":"ok","now":"\(boardNowText)","team":{"team_id":"g-w","weekly_goal_hours":20},
     "members":[{"user_id":"u-dana","display_name":"다나","character":"aing_rainbow","work":{"visible":true,"is_working":false,"today_seconds":60,"week_seconds":120}}]}
    """

    static func storeWithBoards() -> GroupsStore {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [weekend, soma], cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", memberCount: 6),
                                                   GroupCardState(groupID: "g-soma", name: "호두 연구소", memberCount: 79)])
        store.applyBoard("g-w", decode(GroupBoard.self, storeBoard), at: boardNow)
        store.applyBoard("g-soma", decode(GroupBoard.self, storeBoard), at: boardNow)
        return store
    }

    @Test("스토어: 받아 둔 보드 · 들지 않은 그룹 · ok 아닌 답은 버림 · 로그아웃(reset) · 목록에서 빠짐 · 켜기 되돌림(빈 목록) · 나가기에 빠진다")
    func storeBoardsLifecycle() async {
        var store = Self.storeWithBoards()
        #expect(Set(store.boards.keys) == ["g-w", "g-soma"] && store.boardMember("g-w", userID: "u-dana")?.displayName == "다나")
        store.applyBoard("g-other", Self.decode(GroupBoard.self, Self.storeBoard), at: Self.boardNow)
        store.applyBoard("g-w", Self.decode(GroupBoard.self, #"{"status":"not_member"}"#), at: Self.boardNow)
        #expect(store.boards["g-other"] == nil && store.boards["g-w"]?.members?.count == 1)

        store.reset()
        #expect(store.boards.isEmpty, "계정을 바꿔도 앞 사람의 보드가 남았다")

        store = Self.storeWithBoards()
        store.apply(items: [Self.weekend], cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", memberCount: 6)])
        #expect(Set(store.boards.keys) == ["g-w"], "목록에서 빠진 그룹 보드가 남았다")
        store.apply(items: [], cards: [])
        #expect(store.boards.isEmpty, "켜기 되돌림(빈 목록) 뒤 보드가 남았다")

        store = Self.storeWithBoards()
        #expect(await store.leave("g-soma"))
        #expect(Set(store.boards.keys) == ["g-w"], "나간 그룹 보드가 남았다")
    }

    @Test("입력 만들기: 받아 둔 보드 · 순위 · 목표 · 캐릭터 표 · 메시지 스토어가 없으면 차단 '모름'(메시지 잠금 · 차단 없음)")
    func makeInput() {
        let store = Self.storeWithBoards()
        store.applyRankings(people: [(groupID: "g-w", weeksAgo: 0, rows: Self.rank(["u-dana"]))])
        let input = GroupProfileInput.make(key: Self.key(), groups: store, messages: nil,
                                           characters: AppUserCharacterDirectory(knownIDs: ["aing_rainbow"]), now: Self.boardNow, openedAt: Self.boardNow)
        #expect(input.loadedBoards == ["g-w", "g-soma"] && Set(input.rows.keys) == ["g-w", "g-soma"])
        #expect(input.rows["g-w"]?.character == "aing_rainbow")
        #expect(input.rankRows.keys.sorted() == ["g-w"] && input.goalHours["g-w"] == 20)
        #expect(input.blockedByMe == nil && !input.canBlock)
        let state = GroupProfileRules.state(input)
        #expect(state.kind == .resting && state.actions.message == .locked && !state.actions.block)
        #expect(state.sharedGroups.map(\.id) == ["g-w", "g-soma"])
    }

    @Test("스토어: 받은 시각 · 받는 중 · 실패 깃발 — 성공하면 실패를 지우고, 실패해도 받아 둔 보드는 남고, 비우는 자리에서 함께 빠진다")
    func storeFetchFlags() {
        let store = Self.storeWithBoards()
        #expect(store.boardFetchedAt["g-w"] == Self.boardNow && store.boardFailedAt.isEmpty && store.boardFetching.isEmpty)
        store.boardFetchStarted("g-w")
        #expect(store.boardFetching == ["g-w"])
        let failedAt = Self.boardNow.addingTimeInterval(70)
        store.boardFetchFinished("g-w", failedAt: failedAt)
        #expect(store.boardFetching.isEmpty && store.boardFailedAt["g-w"] == failedAt && store.boards["g-w"] != nil, "실패가 받아 둔 보드를 지웠다")
        store.applyBoard("g-w", Self.decode(GroupBoard.self, Self.storeBoard), at: failedAt.addingTimeInterval(5))
        #expect(store.boardFailedAt["g-w"] == nil && store.boardFetchedAt["g-w"] == failedAt.addingTimeInterval(5))
        store.boardFetchStarted("g-other")
        #expect(store.boardFetching.isEmpty, "들지 않은 그룹이 받는 중으로 섰다")
        store.boardFetchStarted("g-soma")
        store.boardFetchFinished("g-soma", failedAt: failedAt)
        store.apply(items: [Self.weekend], cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", memberCount: 6)])
        #expect(store.boardFailedAt["g-soma"] == nil && store.boardFetchedAt["g-soma"] == nil)
        store.reset()
        #expect(store.boardFetchedAt.isEmpty && store.boardFailedAt.isEmpty && store.boardFetching.isEmpty)
    }

    static func storeWithDana(fetchedAt: Date) -> GroupsStore {
        let store = GroupsStore()
        store.setVisible(true)
        store.apply(items: [Self.weekend], cards: [GroupCardState(groupID: "g-w", name: "주말 스터디", memberCount: 6)])
        store.applyBoard("g-w", Self.decode(GroupBoard.self, """
        {"status":"ok","now":"\(Self.boardNowText)","members":[{"user_id":"u-dana","display_name":"다나",
         "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}}]}
        """), at: fetchedAt)
        store.applyRankings(people: [(groupID: "g-w", weeksAgo: 0, rows: Self.rank(["u-dana"]))])
        return store
    }

    @Test("덧붙임 2절: 그룹 화면을 40분 열어 둔 뒤 사람을 누르면 — 낡은 근무 시간을 한 번도 안 보이고 '불러오는 중' → 실패면 실패 줄(자동 다시 없음) · 연 앞의 실패는 안 센다 → [다시 시도]로 받으면 새 값")
    func longOpenGroupScreenThenProfile() {
        let store = Self.storeWithDana(fetchedAt: Self.boardNow)
        let chars = AppUserCharacterDirectory(knownIDs: [])
        let opened = Self.boardNow.addingTimeInterval(40 * 60)
        func state(at now: Date) -> GroupProfileState {
            GroupProfileRules.state(GroupProfileInput.make(key: Self.key(), groups: store, messages: nil, characters: chars, now: now, openedAt: opened))
        }
        var current = state(at: opened)
        #expect(current.kind == .loading && current.work == nil && current.tileArea == .loading, "40분 묵은 근무 시간을 그렸다")
        #expect(current.needsDetail == "g-w", "40분 묵은 보드를 다시 받지 않는다")

        // 그룹 화면이 열려 있던 동안(연 앞) 실패한 깃발은 세지 않는다 — 그대로 받는 중.
        store.boardFetchStarted("g-w")
        store.boardFetchFinished("g-w", failedAt: opened.addingTimeInterval(-10))
        current = state(at: opened)
        #expect(current.tileArea == .loading && current.needsDetail == "g-w")

        // 연 뒤 받기가 실패했다 — 실패 줄 · 저절로 다시 부르지 않는다.
        store.boardFetchStarted("g-w")
        store.boardFetchFinished("g-w", failedAt: opened.addingTimeInterval(1))
        current = state(at: opened.addingTimeInterval(120))
        #expect(current.tileArea == .failed(.board("g-w")) && current.needsDetail == nil && current.work == nil)

        // [다시 시도] → 새로 받았다 — 이제 새 보드의 값(받은 때 = 지금이라 원값).
        let refetched = opened.addingTimeInterval(130)
        store.applyBoard("g-w", Self.decode(GroupBoard.self, """
        {"status":"ok","now":"2026-09-17T05:47:10Z","members":[{"user_id":"u-dana","display_name":"다나",
         "work":{"visible":true,"is_working":false,"today_seconds":21000,"week_seconds":94500}}]}
        """), at: refetched)
        current = state(at: refetched)
        #expect(current.kind == .resting && current.needsDetail == nil)
        guard case .tiles(let tiles) = current.tileArea else { Issue.record("새로 받았는데 타일이 없다"); return }
        #expect(tiles.todaySeconds == 21000 && tiles.weekSeconds == 94500)
    }

    @Test("덧붙임 2절: 갓 받은 보드로 열고 오래 두면 — 1분 틱에 다시 받되 값은 그대로 · 다시 받기가 실패하면 거듭 부르지 않고 90초 뒤 끊김 · 원값")
    func freshOpenThenRefreshFails() {
        let fetched = Self.boardNow
        let store = Self.storeWithDana(fetchedAt: fetched)
        let chars = AppUserCharacterDirectory(knownIDs: [])
        let opened = fetched.addingTimeInterval(20)
        func state(at now: Date) -> GroupProfileState {
            GroupProfileRules.state(GroupProfileInput.make(key: Self.key(), groups: store, messages: nil, characters: chars, now: now, openedAt: opened))
        }
        var current = state(at: opened)
        #expect(current.kind == .working && current.needsDetail == nil)
        current = state(at: fetched.addingTimeInterval(70))
        #expect(current.kind == .working && current.needsDetail == "g-w", "열려 있는 동안 60초가 넘었는데 다시 받지 않는다(또는 값을 걷었다)")

        store.boardFetchStarted("g-w")
        store.boardFetchFinished("g-w", failedAt: fetched.addingTimeInterval(71))
        current = state(at: fetched.addingTimeInterval(80))
        #expect(current.kind == .working && current.needsDetail == nil && current.refreshFailed == .board("g-w"))
        current = state(at: fetched.addingTimeInterval(95))
        #expect(current.kind == .disconnected && current.work == .disconnected, "실패한 채 90초가 넘었는데 '근무 중'이다")
        guard case .tiles(let tiles) = current.tileArea else { Issue.record("타일이 없다"); return }
        #expect(tiles.todaySeconds == 20400 && tiles.weekSeconds == 93900, "실패한 낡은 보드에 흐른 시간을 더했다")
        #expect(current.needsDetail == nil, "실패한 뒤 저절로 다시 부른다")
        // 12-06 더함: '연결 끊김'이 선 뒤에도 [다시 시도] 줄이 있다(안드로이드 6de69358 은 닫았다 열어야 풀렸다).
        #expect(current.refreshFailed == .board("g-w"), "연결 끊김인데 [다시 시도]가 없다")

        // [다시 시도] → 받는 중엔 실패 줄을 걷고 · 받으면 끊김이 풀린다.
        store.boardFetchStarted("g-w")
        #expect(state(at: fetched.addingTimeInterval(96)).refreshFailed == nil)
        store.applyBoard("g-w", Self.decode(GroupBoard.self, """
        {"status":"ok","now":"2026-09-17T05:06:37Z","members":[{"user_id":"u-dana","display_name":"다나",
         "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20497,"week_seconds":93997}}]}
        """), at: fetched.addingTimeInterval(97))
        store.boardFetchFinished("g-w", failedAt: nil)
        current = state(at: fetched.addingTimeInterval(97))
        #expect(current.kind == .working && current.refreshFailed == nil, "다시 받았는데 연결 끊김이 안 풀렸다")
    }

    @Test("지금 탭 스토어 loadDirectory: 받으면 받음 · 실패하면 실패 시각(받아 둔 목록은 그대로) · 함수가 없는 서버면 빈 목록으로 받음")
    func nowStoreLoadDirectory() async throws {
        let harness = PushHarness(label: "v1023-directory")
        defer { harness.tearDown() }
        harness.rpc.mutate { $0["app_user_directory"] = .networkFailure() }
        await harness.launchSignedIn()
        let now = harness.model.now
        // 들어올 때의 새로고침(디렉터리 포함)이 끝난 뒤에 잰다 — 그 실패는 실패 시각을 세우지 않는다(프로필이 부른 받기만 센다).
        #expect(await baseWaitUntil { now.hasFinishedRefreshAttempt })
        #expect(now.directoryFailedAt == nil && !now.hasLoadedDirectory)
        now.loadDirectory()
        #expect(await baseWaitUntil { !now.isLoadingDirectory && now.directoryFailedAt != nil }, "실패 시각이 안 섰다")
        #expect(!now.hasLoadedDirectory)
        harness.rpc.mutate {
            $0["app_user_directory"] = .json(#"[{"user_id":"u-dana","display_name":"다나","is_working":true,"message_capable":true,"team_ids":["g-w"]}]"#)
        }
        now.loadDirectory()
        #expect(await baseWaitUntil { now.hasLoadedDirectory && !now.isLoadingDirectory }, "다시 받기가 안 됐다")
        #expect(now.directoryFailedAt == nil && now.directory.first?.teamIds == ["g-w"])
    }

    @Test("GroupsSync.applyDetail 이 화면 스토어에도 보드를 넣는다")
    func syncAppliesBoard() async throws {
        let harness = PushHarness(label: "v1023-profile")
        defer { harness.tearDown() }
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(#"{"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true},"release":{"terms_version":"2026-12-01"},"me":{"age_confirmed":true,"terms_version":"2026-12-01"}}"#)
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
        }
        await harness.launchSignedIn()
        await harness.model.session.pendingBootstrap?.value
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        #expect(await baseWaitUntil { groups.items.contains { $0.id == "g-w" } }, "전제: 내 그룹 목록")
        sync.applyDetail("g-w", board: Self.decode(GroupBoard.self, V1020GroupsSyncTests.board), ranking: nil, requests: nil)
        #expect(groups.boardMember("g-w", userID: "u-dana")?.displayName == "다나", "applyDetail 이 groups.boards 를 채우지 않았다")
    }

    // MARK: 소스 계약(주석을 걷고 본다)

    @Test("소스 계약: 프로필은 서버를 부르지 않고 · 사진을 넘기고 · 차단 확인 · 해제 확인이 한 곳씩 · 대결 · 콕 보내기가 없고 · 반쯤/꽉 · 토스트")
    func profileSourceContract() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupPersonSheet.swift")
        let rules = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupProfileRules.swift")
        for code in [sheet, rules] {
            #expect(!code.contains("context.service") && !code.contains("rpc"), "프로필이 새 서버 호출을 한다")
            for word in ["sendPoke", "poke_user", "challenge", "Duel", "duel"] {
                #expect(!code.contains(word), "대결 · 콕 보내기가 들어왔다: \(word)")
            }
        }
        #expect(!rules.contains("#if os(iOS)"), "판정이 iOS 안에 있어 맥 swift test 가 못 잰다")
        #expect(sheet.contains("PersonAvatar(") && sheet.contains("url: state.photoURL"), "프로필 얼굴이 사진을 안 받는다")
        #expect(sheet.components(separatedBy: "MessagesBlockConfirmSheet(").count - 1 == 1)
        #expect(sheet.components(separatedBy: "AingConfirmSheet(").count - 1 == 1, "차단 해제가 확인을 안 지난다")
        #expect(sheet.components(separatedBy: "blockPeer(").count - 1 == 1)
        #expect(sheet.contains("presentationDetents(") && sheet.contains("[.medium, .large]"))
        // 덧붙임 4: '신고만'이 받아지면 프로필까지 닫고 연 화면이 '신고를 받았어요'를 띄운다(프로필 위 토스트가 아니다) · 1:1 머리면 대화 화면 한 줄.
        #expect(!sheet.contains(".groupToast(groups)"), "프로필이 신고 토스트를 제 위에 띄운다(닫히면서 사라진다)")
        #expect(sheet.contains("if mode == .reportAndBlock { block() } else { reported() }"))
        #expect(sheet.contains("messages?.noteProfileReported(text)"))
        #expect(sheet.contains("LoadFailureRow(GroupsText.profileLoadFailed)"), "받기 실패 줄이 없다")
        #expect(sheet.contains("!groups.boardFetching.contains(id)"), "받기가 떠 있는데 또 부른다")
        #expect(sheet.contains("\\($0)#\\(tick.timeIntervalSince1970)"), "다시 받기가 1분 틱이 아니라 다시 그릴 때마다의 시각에 걸렸다")
        #expect(sheet.contains(".lineLimit(1).minimumScaleFactor(0.5)"), "칸 값이 큰 글자에서 잘린다")
        #expect(!sheet.contains("GroupSheetChrome("), "프로필에 제목 막대가 있다(시안은 끌개 + ⋯)")
        #expect(sheet.contains("guard router.selectedTab == .me else { return }"), "탭 떠나기가 막혀도 나 탭 경로를 바꾼다")
    }

    @Test("소스 계약: 입구 일곱 — 그룹 화면 순위(내 줄 포함) · 멤버 줄(⋯ 밖 · 넘기기 모드엔 끔) · 지금 탭 우리 팀 · 명단 · 순위 탭 · 대화방 사진 · 1:1 머리")
    func entriesWired() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/\(path)").filter { !$0.isWhitespace }
        }
        let home = try code("Groups/GroupHomeViews.swift")
        #expect(home.contains(".profileTap{person=profileKey(row)}"), "그룹 화면 순위 줄이 프로필을 안 연다")
        #expect(!home.contains("$0.id==id&&!$0.isMe"), "디버그 훅이 내 줄을 빼고 연다")
        #expect(home.contains(".profileTap(picksNewOwner?nil:{"), "멤버 줄 — 넘기기 모드에서 프로필이 뜬다")
        let now = try code("Now/NowTab.swift")
        #expect(now.contains(".environment(\\.openPersonProfile,store.context.links.groups?.isVisible==true?{profile=$0}:nil)"))
        // 〔B1〕 지금 탭 근무 중은 얼굴 줄 — 같은 팀 얼굴만 프로필(문이 열렸을 때), 다른 팀 얼굴은 대화.
        #expect(now.contains("NowWorkingFaces.tap(isTeammate:person.isTeammate,canOpenProfile:openProfile!=nil)"))
        #expect(NowWorkingFaces.tap(isTeammate: false, canOpenProfile: true) == .talk, "다른 팀 얼굴까지 프로필이 된다")
        let roster = try code("Now/NowTeamRosterScreen.swift")
        #expect(roster.contains(".profileTap(profileAction(row))") && roster.contains(".groupToast(store.context.links.groups)"))
        let ranking = try code("Groups/GroupRankingViews.swift")
        #expect(ranking.contains("origin:.rankings"))
        let tab = try code("Rankings/RankingsTab.swift")
        #expect(tab.contains("GroupPersonRankingSection(groups:groups,groupID:id,router:router,messages:store.context.links.messages"))
        #expect(tab.contains(".groupToast(groups)"))
        let chat = try code("Groups/GroupChatViews.swift")
        #expect(chat.contains("origin:.groupChat"))
        #expect(chat.contains(".lineLimit(1).profileTap(onOpenSender)"), "덧붙임 5: 대화방 별명 글자가 프로필 입구가 아니다")
        // 〔1.0.25〕 넘기고 나가기 — leavesAfter 가 더해졌다(V1025TransferAndLeaveTests).
        #expect(chat.contains("GroupMembersView(groups:groups,router:router,groupID:groupID,picksNewOwner:picksNewOwner,leavesAfter:leavesAfter,now:now,messages:messages)"))
        let conversation = try code("Messages/MessagesConversationView.swift")
        #expect(conversation.components(separatedBy: ".profileTap(profileOpener(header))").count - 1 == 2, "1:1 머리 얼굴 · 이름표가 둘 다 입구가 아니다")
        #expect(conversation.contains("guardheader.avatarName!=nil,store.context.links.groups?.isVisible==true,store.readOnlyBlock(for:peerID)!=.peerDeletedelse{returnnil}"))
        #expect(conversation.contains("if blockedFromProfile{dismiss()}".filter { !$0.isWhitespace }))
    }
}
