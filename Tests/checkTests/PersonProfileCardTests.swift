import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 사람 프로필 카드(맥 팝업 안 덮개 — 2026-12-05 · #d_ORa7uVpFoKEK · 인계 `.claude/profile-1205/handoff-mac.md`).
// ① 규칙 표(순수) ② 스토어(가짜 서버 — 밖으로 안 나간다) ③ 그림(누르는 자리를 단추로 감싸도 1px 도 안 바뀐다 · 카드가 팝업 높이를 안 바꾼다)
// ④ 소스 계약(주석을 걷고 센다).

private typealias F = GroupScreensFixture
private typealias Reply = GroupStoreStubProtocol.Reply

private enum PP {
    /// 2026-11-26 12:00 KST(목요일) — 자정 · 주 경계에서 멀리 둔 고정 시각.
    static let now = ISO8601DateFormatter().date(from: "2026-11-26T03:00:00Z")!
    static let seojun = "00000000-0000-0000-0000-0000000000c3"
    static let stranger = "00000000-0000-0000-0000-0000000000c4"

    static func dirRow(_ id: String, _ name: String, working: Bool = false, focus: Bool = false, center: String? = nil,
                       status: String? = nil, teams: [String]?) -> String {
        let teamsJSON = teams.map { "[" + $0.map { "\"\($0)\"" }.joined(separator: ",") + "]" } ?? "null"
        let teamsField = teams == nil ? "" : #","team_ids":\#(teamsJSON)"#
        return #"{"user_id":"\#(id)","display_name":"\#(name)","avatar_url":null,"is_working":\#(working),"can_receive_message":true,"center":\#(center.map { "\"\($0)\"" } ?? "null"),"status_message":\#(status.map { "\"\($0)\"" } ?? "null"),"focus_mode":\#(focus)\#(teamsField)}"#
    }

    static func directory(_ rows: [String]) -> String { "[" + rows.joined(separator: ",") + "]" }

    static func ranking(_ rows: [(String, String, Int, Int?)]) -> String {
        let items = rows.map { id, name, seconds, rank in
            #"{"user_id":"\#(id)","display_name":"\#(name)","week_seconds":\#(seconds),"rank":\#(rank.map(String.init) ?? "null")}"#
        }
        return #"{"status":"ok","week_start":"2026-11-23","rows":[\#(items.joined(separator: ","))]}"#
    }

    static let mine = F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"), F.row(F.teamB, "코테 모임", role: "member", goal: 20)])

    static func teamBBoard() -> String {
        F.boardJSON(F.teamB, name: "코테 모임", goal: 20, myRole: "member", now: now, members: [
            F.boardMember(F.me, "예성", role: "member", today: 0, week: 3_600),
            F.boardMember(seojun, "서준", role: "owner", working: true, since: now.addingTimeInterval(-1_800), today: 5_400, week: 36_000),
        ])
    }

    /// 기본 가짜 서버 — 목록 · 보드(그룹별) · 순위(그룹별) · 신고. `report` 로 신고 답을 바꾼다.
    static func handler(directory: String, report: String = #"{"status":"ok","report_id":"r1"}"#,
                        blocks: String = "[]") -> GroupStoreStubProtocol.Handler {
        { call, _ in
            switch call.rpc {
            case "app_user_directory": return Reply(body: directory)
            case "team_status_board":
                return (call.json["p_team_id"] as? String) == F.teamB
                    ? Reply(body: teamBBoard()) : Reply(body: F.studyBoard(now: now, myRole: "owner"))
            case "team_person_ranking":
                return (call.json["p_team_id"] as? String) == F.teamB
                    ? Reply(body: ranking([(seojun, "서준", 36_000, 1), (F.me, "예성", 3_600, 2)]))
                    : Reply(body: ranking([(F.minji, "민지", 108_000, 1), (F.me, "예성", 61_200, 2), (F.seoyeon, "하은", 52_000, 3)]))
            case "report_target": return Reply(body: report)
            case "list_blocks": return Reply(body: blocks)
            // 팝업 그림의 `.task`(세션 살리기)가 목록을 다시 받는다 — 없으면 고른 그룹이 비어 카드가 '모름'으로 바뀐다.
            case "team_mine": return Reply(body: mine)
            default: return nil
            }
        }
    }

    static let standardDirectory = directory([
        dirRow(F.minji, "민지", working: true, center: "seoul", status: "오늘은 디자인 마감", teams: [F.teamA]),
        dirRow(F.junho, "준호", working: true, teams: [F.teamA]),
        dirRow(seojun, "서준", working: true, teams: [F.teamB]),
    ])
}

@MainActor private func profileStore(_ host: String, directory: String = PP.standardDirectory,
                                     report: String = #"{"status":"ok","report_id":"r1"}"#, blocks: String = "[]",
                                     function: String = #function) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true), function: function,
                                 handler: PP.handler(directory: directory, report: report, blocks: blocks))
    groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
    return store
}

@MainActor private func stop(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

@MainActor private func settle(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<400 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

/// 카드를 열고 목록 · 순위가 올 때까지 기다린다.
@MainActor private func open(_ store: WorkTimerStore, _ id: String, at anchor: PersonProfileAnchor,
                             seed: PersonProfileSeed = PersonProfileSeed()) async -> Bool {
    guard store.openPersonProfile(userID: id, at: anchor, seed: seed) else { return false }
    return await settle {
        guard let profile = store.personProfile else { return false }
        return profile.directoryFresh && (profile.rankingRequested == nil || profile.rankingLoaded)
            && (profile.basisBoardRequested == nil || profile.basisBoard != nil || profile.basisBoardFailed)
    }
}

// MARK: - ① 규칙 표

@Suite("사람 프로필 카드 — 규칙")
struct PersonProfileRulesTests {
    private func facts(_ edit: (inout PersonProfileRules.Facts) -> Void) -> PersonProfileRules.Facts {
        var value = PersonProfileRules.Facts()
        edit(&value)
        return value
    }

    @Test("모양 — 위에서부터 먼저 맞는 것(나 > 차단 > 보드(정지/같은 그룹) > 1:1 읽기만 > 모름 > 같은 그룹 아님)")
    func shapeTable() {
        #expect(PersonProfileRules.shape(facts { $0.isMe = true; $0.isBlocked = true }) == .me)
        #expect(PersonProfileRules.shape(facts { $0.isBlocked = true; $0.onBasisBoard = true; $0.suspended = true }) == .blocked)
        #expect(PersonProfileRules.shape(facts { $0.onBasisBoard = true; $0.suspended = true }) == .suspended)
        #expect(PersonProfileRules.shape(facts { $0.onBasisBoard = true; $0.readOnlyPeer = true }) == .peer, "보드에 있으면 보드가 이긴다")
        #expect(PersonProfileRules.shape(facts { $0.readOnlyPeer = true }) == .notPeer)
        // '모름' 갈래 — 목록 전 · 그룹 모드 아님 · team_ids 없음은 '같은 그룹 아님'으로 접지 않는다.
        #expect(PersonProfileRules.shape(facts { $0.groupMode = true }) == .unknown)
        #expect(PersonProfileRules.shape(facts { $0.directoryFresh = true }) == .unknown, "legacy(그룹 모드 아님)")
        #expect(PersonProfileRules.shape(facts { $0.directoryFresh = true; $0.groupMode = true; $0.inDirectory = true }) == .unknown)
        #expect(PersonProfileRules.shape(facts { $0.directoryFresh = true; $0.groupMode = true }) == .notPeer)
        #expect(PersonProfileRules.shape(facts {
            $0.directoryFresh = true; $0.groupMode = true; $0.inDirectory = true; $0.sharesGroupInDirectory = false
        }) == .notPeer)
        #expect(PersonProfileRules.shape(facts {
            $0.directoryFresh = true; $0.groupMode = true; $0.inDirectory = true; $0.sharesGroupInDirectory = true
        }) == .peer)
    }

    @Test("시간 글 — 폰 GroupsRules.hoursMinutes 와 같은 글")
    func hoursText() {
        #expect(PersonProfileRules.hoursMinutes(0) == "0분")
        #expect(PersonProfileRules.hoursMinutes(59) == "0분")
        #expect(PersonProfileRules.hoursMinutes(45 * 60) == "45분")
        #expect(PersonProfileRules.hoursMinutes(3 * 3_600) == "3시간")
        #expect(PersonProfileRules.hoursMinutes(5 * 3_600 + 40 * 60 + 30) == "5시간 40분")
        #expect(PersonProfileRules.hoursMinutes(-10) == "0분")
        for seconds in [0, 61, 2_700, 3_600, 20_400, 100_000] {
            #expect(PersonProfileRules.hoursMinutes(seconds) == MissionProgress.hoursText(seconds),
                    "코어의 같은 식(MissionProgress.hoursText)과 갈렸다: \(seconds)")
        }
    }

    @Test("오늘 근무 초 — 닫힌 몫은 받은 날이 오늘일 때만 · 열린 몫은 오늘 0시부터 · 끊긴 신호는 멈춘다(폰 NowTimeMath 와 같은 식)")
    func todaySeconds() {
        let now = PP.now                                       // 12:00 KST
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: now)  // 00:00 KST
        // 오늘 받은 값 + 열린 세션.
        #expect(PersonProfileRules.todaySeconds(closedToday: 1_000, fetchedAt: now.addingTimeInterval(-60),
                                                openSince: now.addingTimeInterval(-600), openEnd: nil, now: now) == 1_600)
        // 어제 받은 닫힌 몫은 버린다.
        #expect(PersonProfileRules.todaySeconds(closedToday: 9_999, fetchedAt: dayStart.addingTimeInterval(-60),
                                                openSince: nil, openEnd: nil, now: now) == 0)
        // 자정을 넘긴 세션은 오늘 0시부터만 센다.
        #expect(PersonProfileRules.todaySeconds(closedToday: 0, fetchedAt: now, openSince: dayStart.addingTimeInterval(-3_600),
                                                openEnd: nil, now: now) == Int(now.timeIntervalSince(dayStart)))
        // 끊긴 신호는 openEnd 에서 멈춘다.
        #expect(PersonProfileRules.todaySeconds(closedToday: 100, fetchedAt: now, openSince: now.addingTimeInterval(-3_000),
                                                openEnd: now.addingTimeInterval(-1_000), now: now) == 2_100)
    }

    @Test("순위 — 서버 rank(동점 같은 등수), 없으면 차례 · 'N명 중' = 줄 수 · 줄에 없으면 nil")
    func rank() {
        let page = F.decode(PersonRankPage.self, PP.ranking([("a", "가", 10, 1), ("b", "나", 5, 2), ("c", "다", 5, 2), ("d", "라", 1, nil)]))
        let rows = page.rows ?? []
        #expect(PersonProfileRules.rank(rows: rows, userID: "c") == PersonProfileRank(rank: 2, of: 4))
        #expect(PersonProfileRules.rank(rows: rows, userID: "d") == PersonProfileRank(rank: 4, of: 4))
        #expect(PersonProfileRules.rank(rows: rows, userID: "z") == nil)
        #expect(PersonProfileRules.rank(rows: nil, userID: "a") == nil)
    }

    @Test("··· 항목 — 나 없음 · 차단은 해제 하나 · 정지/같은 그룹 아님은 차단 하나 · 신고 함수가 없으면 차단만")
    func menuEntries() {
        #expect(PersonProfileRules.menuEntries(.me, reportsAllowed: true).isEmpty)
        #expect(PersonProfileRules.menuEntries(.blocked, reportsAllowed: true) == [.unblock])
        #expect(PersonProfileRules.menuEntries(.suspended, reportsAllowed: true) == [.block])
        #expect(PersonProfileRules.menuEntries(.notPeer, reportsAllowed: true) == [.block])
        #expect(PersonProfileRules.menuEntries(.peer, reportsAllowed: true) == [.report, .reportAndBlock, .block])
        #expect(PersonProfileRules.menuEntries(.unknown, reportsAllowed: true) == [.report, .reportAndBlock, .block])
        #expect(PersonProfileRules.menuEntries(.peer, reportsAllowed: false) == [.block])
        // 팝업 줄 — 신고 두 항목은 사유 넷을 하위 메뉴로(사유 순서 = ContentReportReason.allCases).
        let rows = PersonProfileMenuPopup.rows([.report, .reportAndBlock, .block])
        #expect(rows.map(\.title) == ["신고", "신고하고 차단", "차단"])
        #expect(rows[0].children.map(\.title) == ContentReportReason.allCases.map(\.label))
        #expect(rows[1].children.map(\.choice) == ContentReportReason.allCases.map { .reportAndBlock($0) })
        #expect(rows[2].children.isEmpty && rows[2].choice == .block)
        #expect(PersonProfileMenuPopup.rows([.unblock]).first?.title == BlockReportText.unblockAction)
    }

    @Test("같이 있는 그룹 · 기준 그룹")
    func sharedAndBasis() {
        let order = ["A", "B", "C"]
        #expect(PersonProfileRules.sharedGroupIDs(isMe: true, directoryTeamIDs: nil, directoryKnown: false, boardTeamIDs: [], myGroupOrder: order) == order)
        #expect(PersonProfileRules.sharedGroupIDs(isMe: false, directoryTeamIDs: nil, directoryKnown: false, boardTeamIDs: [], myGroupOrder: order) == nil)
        #expect(PersonProfileRules.sharedGroupIDs(isMe: false, directoryTeamIDs: ["C", "X"], directoryKnown: true, boardTeamIDs: ["A"], myGroupOrder: order) == ["A", "C"])
        #expect(PersonProfileRules.sharedGroupIDs(isMe: false, directoryTeamIDs: ["C"], directoryKnown: false, boardTeamIDs: ["A"], myGroupOrder: order) == ["A"],
                "목록을 새로 받기 전에는 목록 값을 섞지 않는다")
        // 기준 그룹: 홈 · 그룹 화면은 고른 그룹, 콕 · 1:1 머리는 겹치면 고른 그룹 · 아니면 겹치는 첫 그룹.
        #expect(PersonProfileRules.basisTeamID(anchor: .screen(.home), isMe: false, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: ["B"]) == "A")
        #expect(PersonProfileRules.basisTeamID(anchor: .screen(.poke), isMe: false, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: ["B", "C"]) == "B")
        #expect(PersonProfileRules.basisTeamID(anchor: .screen(.poke), isMe: false, currentTeamID: "A", onCurrentRoster: true, sharedOrdered: nil) == "A")
        #expect(PersonProfileRules.basisTeamID(anchor: .messageHeader(peerID: "x"), isMe: false, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: nil) == nil)
    }

    @Test("Esc — 보조키 없는 Esc · 카드가 보임 · 팝업 창일 때만 삼킨다")
    func escapeGate() {
        typealias M = PersonProfileEscapeMonitor
        #expect(M.shouldHandle(keyCode: 53, flags: [], cardVisible: true, isPopoverWindow: true))
        #expect(!M.shouldHandle(keyCode: 53, flags: [], cardVisible: false, isPopoverWindow: true))
        #expect(!M.shouldHandle(keyCode: 53, flags: [], cardVisible: true, isPopoverWindow: false), "다른 창(설정 · 게임)의 Esc")
        #expect(!M.shouldHandle(keyCode: 53, flags: [.command], cardVisible: true, isPopoverWindow: true))
        #expect(!M.shouldHandle(keyCode: 36, flags: [], cardVisible: true, isPopoverWindow: true))
        #expect(M.shouldHandle(keyCode: 53, flags: [.capsLock, .numericPad], cardVisible: true, isPopoverWindow: true))
    }

    @MainActor
    @Test("카드 치수 — 본문 열 폭에서 양옆 6 · 내용 폭 280 · 최대 380 · 카드 안 시트 본문 상한 280/235")
    func layout() {
        #expect(PersonProfileLayout.cardWidth == CheckMenuView.contentColumnWidth - 12)
        #expect(PersonProfileLayout.contentWidth == 280)
        #expect(PersonProfileLayout.cardCap(columnHeight: 1_000) == 380)
        #expect(PersonProfileLayout.cardCap(columnHeight: 408) == 380)
        #expect(PersonProfileLayout.sheetBodyCap(cardCap: 380, hasFooterNotice: false) == 280)
        #expect(PersonProfileLayout.sheetBodyCap(cardCap: 380, hasFooterNotice: true) == 235)
    }
}

// MARK: - ② 스토어

@Suite("사람 프로필 카드 — 스토어", .serialized)
@MainActor
struct PersonProfileStoreTests {
    @Test("홈에서 그룹원 — 역할 · 센터 · 상태 · 근무 · 오늘 · 이번 주 · 순위 · 같이 있는 그룹 · 콕 사유는 콕 목록과 같은 함수")
    func homePeerCard() async throws {
        let host = "profile-home-peer"
        let store = profileStore(host)
        defer { stop(store) }
        #expect(await open(store, F.minji, at: .screen(.home)))
        let card = try #require(store.personProfileCard)
        #expect(card.shape == .peer && card.name == "민지" && card.role == .deputy)
        #expect(card.center == CenterLabel.display("seoul") && card.statusMessage == "오늘은 디자인 마감")
        #expect(card.showsWork && card.showsMessage && card.basisCaption == "아잉 스터디 기준")
        #expect(card.rank == PersonProfileRank(rank: 1, of: 3))
        #expect(card.sharedGroupNames == ["아잉 스터디"])
        #expect(card.menu == [.report, .reportAndBlock, .block])
        let entry = try #require(store.pokeDirectory.first { $0.userID == F.minji })
        let reason = try #require(PokeDirectoryRowView.pokeBlockedReason(canPoke: store.snapshot.isWorking,
                                                                          isMyselfFocused: store.focusMode, entry: entry))
        #expect(card.poke == .blocked(reason), "내가 근무 중이 아니면 콕 목록 행과 같은 사유로 흐리다")
        // 시간 — 보드 시각 1분 뒤: 오늘 = 닫힌 몫(9000 − 7300) + 7360 · 이번 주 = (108000 − 7300) + 7360.
        let work = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(60)))
        #expect(work.line == .working(seconds: 7_360))
        #expect(work.todaySeconds == 9_060 && work.weekSeconds == 108_060)
        #expect(work.goalFraction != nil)
        // 요청은 이미 있는 읽기 함수뿐이다(새 서버 함수 없음) — 고른 그룹이라 보드는 다시 안 받는다.
        let rpcs = Set(GroupStoreStubProtocol.rpcs(host: host))
        #expect(rpcs.isSubset(of: ["app_user_directory", "team_person_ranking", "list_blocks"]), "\(rpcs)")
    }

    @Test("근무 숨김 · 오래된 신호 · 나")
    func hiddenStaleAndMe() async throws {
        let store = profileStore("profile-hidden-stale")
        defer { stop(store) }
        #expect(await open(store, F.haneul, at: .screen(.home)))
        #expect(store.personProfileCard?.showsWork == false, "근무 비공개 줄의 근무 칸을 지어냈다")
        #expect(store.personProfileWork(now: PP.now) == nil)
        #expect(await open(store, F.junho, at: .screen(.home)))
        let stale = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(600)))
        let later = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(1_200)))
        #expect(stale.line == .stale && stale.todaySeconds == later.todaySeconds, "끊긴 신호인데 오늘 값이 계속 올랐다")
        #expect(store.openPersonProfile(userID: F.me, at: .screen(.home)))
        let me = try #require(store.personProfileCard)
        #expect(me.shape == .me && me.menu.isEmpty && me.poke == .hidden && !me.showsMessage)
        #expect(me.sharedGroupNames == ["아잉 스터디", "코테 모임"])
    }

    @Test("다른 그룹 기준 — 콕 목록에서 연 다른 그룹 사람은 그 그룹 보드 · 순위를 한 번씩 받는다(스토어 보드는 그대로)")
    func otherGroupBasis() async throws {
        let host = "profile-other-group"
        let store = profileStore(host)
        defer { stop(store) }
        store.togglePokePanel()
        #expect(await open(store, PP.seojun, at: .screen(.poke), seed: PersonProfileSeed(name: "서준")))
        let card = try #require(store.personProfileCard)
        #expect(card.shape == .peer && card.basisCaption == "코테 모임 기준" && card.role == .owner)
        #expect(card.sharedGroupNames == ["코테 모임"])
        #expect(card.rank == PersonProfileRank(rank: 1, of: 2))
        let work = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(60)))
        #expect(work.line == .working(seconds: 1_860))
        #expect(work.todaySeconds == 5_460 && work.weekSeconds == 36_060)
        #expect(store.groupState.board?.team?.teamId == F.teamA, "카드가 스토어 보드를 바꿨다")
        let boards = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_status_board" }
        #expect(boards.count == 1 && boards.first?.json["p_team_id"] as? String == F.teamB)
        let ranks = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_person_ranking" }
        #expect(ranks.count == 1 && ranks.first?.json["p_team_id"] as? String == F.teamB)
    }

    @Test("같은 그룹 아님 · 모름 · 차단한 사람")
    func notPeerUnknownBlocked() async throws {
        let directory = PP.directory([
            PP.dirRow(F.minji, "민지", teams: [F.teamA]),
            PP.dirRow(PP.stranger, "낯선이", teams: ["f0000000-0000-0000-0000-00000000000f"]),
            PP.dirRow(PP.seojun, "서준", teams: nil),
        ])
        let store = profileStore("profile-shapes", directory: directory,
                                 blocks: #"[{"user_id":"\#(F.minji)","display_name":"민지"}]"#)
        defer { stop(store) }
        store.togglePokePanel()
        #expect(await open(store, PP.stranger, at: .screen(.poke)))
        var card = try #require(store.personProfileCard)
        #expect(card.shape == .notPeer && card.menu == [.block] && !card.showsMessage && card.poke == .hidden && !card.showsWork)
        #expect(card.sharedGroupNames.isEmpty)
        #expect(await open(store, PP.seojun, at: .screen(.poke)))
        card = try #require(store.personProfileCard)
        #expect(card.shape == .unknown && card.showsMessage && !card.showsWork && card.sharedGroupNames.isEmpty,
                "team_ids 를 모르는 사람을 '같은 그룹 아님'으로 접었다")
        #expect(await open(store, F.minji, at: .screen(.poke)))
        _ = await settle { store.blocksLoaded }
        card = try #require(store.personProfileCard)
        #expect(card.shape == .blocked && card.menu == [.unblock] && !card.showsMessage && card.poke == .hidden)
    }

    @Test("열지 않는 길 — 빈 id · 탈퇴한 상대 · 로그아웃")
    func refusesToOpen() {
        let store = profileStore("profile-refuse")
        defer { stop(store) }
        #expect(!store.openPersonProfile(userID: "", at: .screen(.home)))
        store.messageHistory = [MessageHistoryEntry(id: "m1", peerUserID: F.junho, peerName: "탈퇴한 사용자", peerAvatarURL: nil,
                                                    body: "안녕", createdAt: PP.now, isMine: false, peerDeleted: true)]
        #expect(!store.openPersonProfile(userID: F.junho, at: .messageHeader(peerID: F.junho)))
        #expect(store.personProfile == nil)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        store.pokeDirectoryTeamIDs = [F.minji: [F.teamA]]
        store.clearPersistedSession()
        #expect(store.personProfile == nil && store.pokeDirectoryTeamIDs.isEmpty, "로그아웃이 카드 · 함께 든 그룹을 남겼다")
    }

    @Test("닫히는 길 — 화면 열쇠(레일 · 그룹 바꾸기) · 팝업 닫기 · ✕/Esc/막 순서(보내는 중 → 시트 → 확인 줄 → 카드)")
    func closePaths() async throws {
        let store = profileStore("profile-close")
        defer { stop(store) }
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.visiblePersonProfile != nil)
        store.togglePokePanel()   // 레일로 다른 화면
        #expect(store.visiblePersonProfile == nil, "화면이 바뀌었는데 카드가 그려진다")
        store.reconcilePersonProfileWithScreen()
        #expect(store.personProfile == nil)

        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.poke)))
        store.currentTeamID = F.teamB   // 그룹 바꾸기
        #expect(store.visiblePersonProfile == nil)
        store.currentTeamID = F.teamA
        store.reconcilePersonProfileWithScreen()

        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.poke)))
        store.setMenuPresented(false)
        #expect(store.personProfile == nil, "팝업을 닫았는데 카드가 남았다")
        store.isMenuPresented = true

        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.poke)))
        store.personProfileBlock()
        #expect(store.blockReportSheet(on: .profile) != nil)
        #expect(store.dismissPersonProfileByUser() && store.blockReportSheet(on: .profile) == nil && store.personProfile != nil,
                "시트가 떠 있으면 시트만 닫아야 한다")
        store.personProfileAskUnblock()
        #expect(store.dismissPersonProfileByUser() && store.personProfile?.confirmingUnblock == false && store.personProfile != nil)
        store.groupReport.sending = true
        #expect(store.dismissPersonProfileByUser() && store.personProfile != nil, "보내는 중에 카드가 닫혔다")
        store.groupReport.sending = false
        #expect(store.dismissPersonProfileByUser() && store.personProfile == nil)
        #expect(!store.dismissPersonProfileByUser(), "카드가 없으면 Esc 를 삼키지 않는다")
    }

    @Test("[메시지 보내기] → [뒤로] — 홈 · 콕 목록 · 그룹 설정 · 1:1 머리(카드만 닫힘)")
    func messageAndBack() async throws {
        let store = profileStore("profile-message-back")
        defer { stop(store) }
        // 콕 목록에서.
        store.togglePokePanel()
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.poke)))
        store.personProfileSendMessage()
        #expect(store.personProfile == nil && store.isMessagePanelVisible && store.messagePanelOrigin == .profile(.poke))
        store.backFromMessagePanel()
        #expect(store.isPokePanelVisible && !store.isMessagePanelVisible)
        // 그룹 설정에서.
        store.openGroupPanel(.settings)
        #expect(store.isGroupPanelVisible)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(store.personProfileCurrentGroupReturn)))
        store.personProfileSendMessage()
        #expect(store.messagePanelOrigin == .profile(.group(.settings, teamID: F.teamA, returnsToPoke: false)))
        store.backFromMessagePanel()
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .settings && !store.isMessagePanelVisible)
        // 홈에서 — [뒤로]는 홈.
        store.closeGroupPanel()
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        store.personProfileSendMessage()
        store.backFromMessagePanel()
        #expect(!store.isPokePanelVisible && !store.isGroupPanelVisible && !store.isMessagePanelVisible)
        // 다른 길(레일)은 지금처럼 closeMessagePanel — 그룹 화면을 되살리지 않는다.
        store.openGroupPanel(.settings)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(store.personProfileCurrentGroupReturn)))
        store.personProfileSendMessage()
        store.closeMessagePanel()
        #expect(!store.isGroupPanelVisible && store.messagePanelOrigin == .poke)
        // 1:1 머리 — 카드만 닫는다(이미 그 대화다).
        store.openMessagePanel(peer: F.minji)
        let origin = store.messagePanelOrigin
        #expect(store.openPersonProfile(userID: F.minji, at: .messageHeader(peerID: F.minji)))
        store.personProfileSendMessage()
        #expect(store.personProfile == nil && store.isMessagePanelVisible && store.messagePanelOrigin == origin)
    }

    @Test("[콕 찌르기] — 콕 목록에 남은 앞 실패는 안 보이고, 이 카드에서 누른 결과만 · 닫으면 지운다")
    func pokeNoticeBelongsToCard() throws {
        let store = profileStore("profile-poke-notice")
        defer { stop(store) }
        store.pokeNotice = "앞서 콕 목록에서 실패한 문구"
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.personProfileCard?.notice == nil, "콕 목록에 남은 문구가 카드에 떴다")
        store.personProfilePoke()   // 내가 근무 중이 아니라 클라 선게이트가 사유를 남긴다(요청 없음)
        let notice = try #require(store.personProfileCard?.notice)
        #expect(notice.isError && notice.text == store.pokeNotice)
        store.closePersonProfile()
        #expect(store.pokeNotice == nil)
    }

    @Test("신고 — report_target('profile') · 사람만 · 결과는 아래 줄 · [신고하고 차단]은 ok 뒤에만 차단 확인")
    func reportPaths() async throws {
        let host = "profile-report"
        let store = profileStore(host)
        defer { stop(store) }
        store.groupReport.noticeSeconds = 60
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        let sent = await store.sendProfileReport(reason: .harassment, thenBlock: false)?.value
        #expect(sent == true)
        let body = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "report_target" }?.json ?? [:]
        #expect(body["p_kind"] as? String == "profile" && body["p_target_user"] as? String == F.minji)
        #expect(body["p_reason"] as? String == "harassment" && body["p_ref"] == nil && body["p_team_id"] == nil)
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.sent, isError: false))
        #expect(store.blockReportSheet(on: .profile) == nil)
        _ = await store.sendProfileReport(reason: .spam, thenBlock: true)?.value
        #expect(store.blockReportSheet(on: .profile) != nil, "신고가 ok 인데 차단 확인이 안 섰다")
        #expect(store.personProfile != nil)
    }

    @Test("신고 한도 — rate_limit 은 '오늘은 더' 문구 · 차단 확인으로 넘어가지 않는다 · 1:1 머리 카드의 차단은 대화 자리로")
    func reportRateLimitAndHeaderBlock() async throws {
        let store = profileStore("profile-report-limit", report: #"{"status":"rate_limit","code":"REPORT_RATE_LIMIT"}"#)
        defer { stop(store) }
        store.groupReport.noticeSeconds = 60
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        let ok = await store.sendProfileReport(reason: .spam, thenBlock: true)?.value
        #expect(ok == false && store.blockReportSheet(on: .profile) == nil)
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.tooMany, isError: true))
        store.closePersonProfile()
        store.openMessagePanel(peer: F.minji)
        #expect(store.openPersonProfile(userID: F.minji, at: .messageHeader(peerID: F.minji)))
        store.personProfileBlock()
        #expect(store.personProfile == nil && store.blockReportSheet(on: .message) != nil && store.blockReportSheet(on: .profile) == nil)
    }
}

// MARK: - ③ 그림

@Suite("사람 프로필 카드 — 그림", .serialized)
@MainActor
struct PersonProfileRenderTests {
    /// 굳은 비트맵. 팝업 전체(`CheckMenuView`)는 **한 렌더러로** 거듭 굽는다 — `CheckRenderSettle` 처럼 장마다 새 렌더러를 만들면
    /// 앞 장의 `onDisappear` 가 `setMenuPresented(false)` 를 불러 카드가 닫힌다(팝업을 닫으면 카드도 닫힌다 — 인계 6-9, 의도한 동작).
    private func settled(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.fixedSize())
        renderer.scale = 2
        var last: Data?
        for pass in 1...6 {
            let tiff = try #require(renderer.nsImage?.tiffRepresentation)
            if pass >= 3, tiff == last { break }
            last = tiff
        }
        let data = try #require(last)
        return try #require(NSBitmapImageRep(data: data))
    }

    /// 두 그림이 픽셀까지 같은가(TIFF 머리 정보가 아니라 색을 비교한다).
    private func samePixels(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
        diffSummary(a, b) == nil
    }

    /// 다르면 '크기' 또는 '다른 픽셀 수 · 상자'를 말한다.
    private func diffSummary(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> String? {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else {
            return "크기 \(a.pixelsWide)x\(a.pixelsHigh) ≠ \(b.pixelsWide)x\(b.pixelsHigh)"
        }
        var count = 0, minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<a.pixelsHigh {
            for x in 0..<a.pixelsWide where a.colorAt(x: x, y: y) != b.colorAt(x: x, y: y) {
                count += 1; minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        return count == 0 ? nil : "\(count)px (\(minX),\(minY))-(\(maxX),\(maxY))"
    }

    private func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        try #require(CheckRenderSettle.bitmap(view.fixedSize(), scale: 2))
    }

    private func pixelHeight(_ view: some View) throws -> CGFloat {
        CGFloat(try bitmap(view).pixelsHigh) / 2
    }

    private func save(_ name: String, _ bitmap: NSBitmapImageRep) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHECK_PROFILE_RENDER_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("profile-\(name).png"))
    }

    /// 앞서 만든 팝업 그림의 `onDisappear`(팝업 닫힘)가 다 돈 뒤 다시 '열림'으로 둔다.
    private func reopenMenu(_ store: WorkTimerStore) async {
        for _ in 0..<5 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(20))
        store.isMenuPresented = true
    }

    private func row(_ content: some View) -> some View {
        content.frame(width: 292, height: CheckTheme.memberRowHeight).padding(8).background(CheckTheme.panel)
    }

    @Test("팀원 줄 · 콕 목록 줄 — 누르는 자리를 단추로 감싸도 1px 도 안 바뀐다")
    func entryRowsArePixelIdentical() throws {
        let plain = TeamMemberRow(name: "민지", userID: F.minji, presence: .activeWorking, primaryDetail: "2시간 3분 · 이번 주 30시간",
                                  secondaryDetail: nil, meetsWeeklyGoal: true, goalFraction: 0.62)
        var tappable = plain
        tappable.onOpenProfile = {}
        let plainA = try bitmap(row(plain)), plainB = try bitmap(row(tappable))
        #expect(diffSummary(plainA, plainB) == nil)
        try save("row-plain", plainA)
        try save("row-tappable", plainB)
        let hidden = TeamMemberRow(name: "하늘", userID: F.haneul, presence: .offWork, primaryDetail: GroupScreenCopy.hiddenWork,
                                   presenceLabelOverride: GroupScreenCopy.hiddenChip)
        var hiddenTappable = hidden
        hiddenTappable.onOpenProfile = {}
        #expect(diffSummary(try bitmap(row(hidden)), try bitmap(row(hiddenTappable))) == nil)

        let entry = PokeDirectoryEntry(userID: F.minji, name: "민지", avatarURL: nil, isWorking: true, canReceiveMessage: true,
                                       center: "서울", statusMessage: "오늘은 디자인 마감", isFocused: false)
        func pokeRow(_ open: (() -> Void)?) -> some View {
            var view = PokeDirectoryRowView(entry: entry, cooldownRemaining: { 0 }, canPoke: true, ultraBalance: 3,
                                            center: entry.center, onPoke: {}, onUltra: {})
            view.onOpenProfile = open
            return view.frame(width: 292, height: PokeDirectoryRowView.rowHeight(for: entry)).background(CheckTheme.panel)
        }
        #expect(diffSummary(try bitmap(pokeRow(nil)), try bitmap(pokeRow({}))) == nil)
    }

    @Test("카드 — 팝업 높이를 안 바꾼다 · 카드는 380 안 · 막은 본문 열만(레일은 그대로)")
    func cardOverlayKeepsPopoverHeight() async throws {
        let store = profileStore("profile-render")
        defer { stop(store) }
        let beforeBitmap = try settled(CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))
        await reopenMenu(store)
        #expect(await open(store, F.minji, at: .screen(.home)))
        store.displayNow = PP.now.addingTimeInterval(600)   // 검토 그림의 '몇 시간째'가 보드 시각 기준이 되게
        let withBitmap = try settled(CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true))
        #expect(withBitmap.pixelsHigh == beforeBitmap.pixelsHigh && withBitmap.pixelsWide == beforeBitmap.pixelsWide,
                "카드가 팝업 크기를 바꿨다(\(beforeBitmap.pixelsWide)x\(beforeBitmap.pixelsHigh) → \(withBitmap.pixelsWide)x\(withBitmap.pixelsHigh))")
        try save("home-card", withBitmap)
        // 레일 자리(오른쪽 끝 64 + 바깥 여백 12)는 그대로 — 막이 레일을 덮지 않는다.
        let railX = Int((CheckMenuView.mainWindowWidth - 12 - CheckMenuSideRail.width / 2) * 2)
        var railSame = 0, railTotal = 0
        for y in stride(from: 40, to: min(beforeBitmap.pixelsHigh, withBitmap.pixelsHigh) - 40, by: 20) {
            railTotal += 1
            if beforeBitmap.colorAt(x: railX, y: y) == withBitmap.colorAt(x: railX, y: y) { railSame += 1 }
        }
        #expect(railTotal > 0 && railSame == railTotal, "레일이 바뀌었다(\(railSame)/\(railTotal))")
        // 본문 열 위쪽 가운데(카드 위 22pt 띠)는 어두워졌다.
        let bodyX = Int((12 + CheckMenuView.contentColumnWidth / 2) * 2)
        let bodyY = Int((12 + 10) * 2)
        let darker = (beforeBitmap.colorAt(x: bodyX, y: bodyY)?.brightnessComponent ?? 0)
            > (withBitmap.colorAt(x: bodyX, y: bodyY)?.brightnessComponent ?? 1)
        #expect(darker, "본문 열 위에 막이 없다")
        #expect(store.personProfile != nil)

        // 카드 한 장의 높이 — 예산 380 안.
        let card = try #require(store.personProfileCard)
        let cardHeight = try pixelHeight(PersonProfileCardView(store: store, card: card, clipsInsteadOfScrolling: true)
            .appUserAvatarCharacters(from: store))
        #expect(cardHeight <= PersonProfileLayout.maxCardHeight, "카드 \(cardHeight)pt")

        // 차단 확인 시트도 카드 자리에서 잘리지 않는다.
        store.personProfileBlock()
        let sheetCard = try #require(store.personProfileCard)
        let sheetHeight = try pixelHeight(PersonProfileCardView(store: store, card: sheetCard, clipsInsteadOfScrolling: true,
                                                                rendersPlainTextEditor: true))
        #expect(sheetHeight <= PersonProfileLayout.maxCardHeight, "시트 카드 \(sheetHeight)pt")
        try save("home-card-block-sheet", try settled(CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)))
    }

    @Test("모양별 카드 그림(검토용 — CHECK_PROFILE_RENDER_DIR 이 있을 때만 파일)")
    func shapesForReview() async throws {
        let directory = PP.directory([
            PP.dirRow(F.minji, "민지", working: true, center: "seoul", status: "오늘은 디자인 마감", teams: [F.teamA, F.teamB]),
            PP.dirRow(PP.seojun, "서준", working: true, teams: [F.teamB]),
            PP.dirRow(PP.stranger, "낯선이", teams: ["f0000000-0000-0000-0000-00000000000f"]),
        ])
        let store = profileStore("profile-render-shapes", directory: directory)
        defer { stop(store) }
        for (name, id, anchor) in [("peer-poke", F.minji, PersonProfileAnchor.screen(.poke)),
                                   ("other-group", PP.seojun, .screen(.poke)),
                                   ("not-peer", PP.stranger, .screen(.poke)),
                                   ("me", F.me, .screen(.poke)),
                                   ("hidden", F.haneul, .screen(.poke))] {
            await reopenMenu(store)
            if !store.isPokePanelVisible { store.togglePokePanel() }
            #expect(await open(store, id, at: anchor))
            let card = try #require(store.personProfileCard)
            store.displayNow = PP.now.addingTimeInterval(600)
            let view = PersonProfileCardView(store: store, card: card, clipsInsteadOfScrolling: true)
                .appUserAvatarCharacters(from: store)
            #expect(try pixelHeight(view) <= PersonProfileLayout.maxCardHeight, "\(name)")
            try save(name, try settled(CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)))
        }
    }
}

// MARK: - ④ 소스 계약

@Suite("사람 프로필 카드 — 소스 계약")
struct PersonProfileSourceContractTests {
    private static func source(_ file: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Sources/check/\(file)"), encoding: .utf8)
        return profileCodeStrippingComments(text)
    }

    @Test("카드 화면 — onTapGesture · SwiftUI Menu · .help 없음 · 시계는 잎 안에서만")
    func cardViewContracts() throws {
        let card = try Self.source("CheckPersonProfileCard.swift")
        #expect(!card.contains("onTapGesture"), "첫 클릭이 닿지 않는 제스처")
        #expect(card.range(of: #"(?<![A-Za-z])Menu\s*[({]"#, options: .regularExpression) == nil, "ImageRenderer 가 못 그리는 SwiftUI Menu")
        #expect(!card.contains(".help("), "툴팁은 .checkTooltip")
        for line in card.split(separator: "\n") where line.contains("menuClockNow") {
            #expect(line.contains("MenuClockLeaf(read:"), "시계를 잎 밖에서 읽었다: \(line)")
        }
    }

    @Test("스토어 — closePokePanel 을 부르지 않는다(이미 뜬 메시지 소비) · 새 서버 함수 없음")
    func storeContracts() throws {
        let store = try Self.source("WorkTimerStorePersonProfile.swift")
        #expect(!store.contains("closePokePanel("))
        #expect(!store.contains("/rest/v1/"), "새 서버 경로")
        let rules = try Self.source("PersonProfileRules.swift")
        #expect(!rules.contains("WorkTimerStore"), "규칙 파일이 스토어를 안다")
    }

    @Test("대화 [뒤로]만 backFromMessagePanel — 다른 길은 closeMessagePanel 그대로")
    func backOnlyFromMessageBack() throws {
        let menu = try Self.source("CheckMenuView.swift")
        #expect(menu.components(separatedBy: "backFromMessagePanel()").count - 1 == 1)
        let blocks = try Self.source("WorkTimerStoreBlocks.swift")
        #expect(!blocks.contains("backFromMessagePanel"))
    }
}

/// 주석을 걷은 소스(`CheckMenuRenderTests.swiftCodeStrippingComments` 와 같은 식 — 그쪽은 파일 전용이라 옮겨 둔다).
private func profileCodeStrippingComments(_ source: String) -> String {
    var output = ""
    var inBlock = false
    for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
        var rest = Substring(line)
        var kept = ""
        while !rest.isEmpty {
            if inBlock {
                if let close = rest.range(of: "*/") {
                    rest = rest[close.upperBound...]
                    inBlock = false
                } else {
                    rest = ""
                }
                continue
            }
            let lineComment = rest.range(of: "//")
            let blockComment = rest.range(of: "/*")
            if let block = blockComment, lineComment.map({ block.lowerBound < $0.lowerBound }) ?? true {
                kept += rest[..<block.lowerBound]
                rest = rest[block.upperBound...]
                inBlock = true
                continue
            }
            if let comment = lineComment {
                kept += rest[..<comment.lowerBound]
                rest = ""
                continue
            }
            kept += rest
            rest = ""
        }
        output += kept + "\n"
    }
    return output
}

