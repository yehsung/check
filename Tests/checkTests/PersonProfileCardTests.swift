import AppKit
import CheckRenderTestSupport
import Foundation
import Observation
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

    /// 시험 도중 바꾸는 가짜 서버 스위치 — 실패시킬 RPC(500) · 목록 본문 바꾸기. 스텁 처리기가 다른 스레드에서 읽어 자물쇠를 건다.
    final class Faults: @unchecked Sendable {
        private let lock = NSLock()
        private var failing: Set<String> = []
        private var directoryOverride: String?

        func fail(_ rpcs: String...) { lock.withLock { failing.formUnion(rpcs) } }
        func heal(_ rpcs: String...) { lock.withLock { failing.subtract(rpcs) } }
        func setDirectory(_ body: String) { lock.withLock { directoryOverride = body } }
        func isFailing(_ rpc: String) -> Bool { lock.withLock { failing.contains(rpc) } }
        var directory: String? { lock.withLock { directoryOverride } }
    }

    /// 기본 가짜 서버 — 목록 · 보드(그룹별) · 순위(그룹별) · 신고 · 차단/해제. `report` 로 신고 답을, `faults` 로 실패를 바꾼다.
    static func handler(directory: String, report: String = #"{"status":"ok","report_id":"r1"}"#,
                        blocks: String = "[]", faults: Faults? = nil, boardA: String? = nil) -> GroupStoreStubProtocol.Handler {
        { call, _ in
            if let faults, faults.isFailing(call.rpc) { return Reply(status: 500, body: #"{"message":"boom"}"#) }
            switch call.rpc {
            case "app_user_directory": return Reply(body: faults?.directory ?? directory)
            case "team_status_board":
                return (call.json["p_team_id"] as? String) == F.teamB
                    ? Reply(body: teamBBoard()) : Reply(body: boardA ?? F.studyBoard(now: now, myRole: "owner"))
            case "team_person_ranking":
                return (call.json["p_team_id"] as? String) == F.teamB
                    ? Reply(body: ranking([(seojun, "서준", 36_000, 1), (F.me, "예성", 3_600, 2)]))
                    : Reply(body: ranking([(F.minji, "민지", 108_000, 1), (F.me, "예성", 61_200, 2), (F.seoyeon, "하은", 52_000, 3)]))
            case "report_target": return Reply(body: report)
            case "list_blocks": return Reply(body: blocks)
            case "block_user", "unblock_user": return Reply(status: 204, body: "")
            // 그룹 대화방(대화방 얼굴에서 연 카드 — 덧붙임 T-4). 없으면 '대화방 없음'으로 그룹 화면이 닫힌다.
            case "team_chat_page": return Reply(body: #"{"status":"ok","items":[],"next":null}"#)
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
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
                                     faults: PP.Faults? = nil, boardA: String? = nil, function: String = #function) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true), function: function,
                                 handler: PP.handler(directory: directory, report: report, blocks: blocks, faults: faults, boardA: boardA))
    groupScreenSeed(store, mine: PP.mine, board: boardA ?? F.studyBoard(now: PP.now, myRole: "owner"))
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
        return profile.directoryOutcome != .loading && (profile.rankingRequested == nil || profile.rankingLoaded)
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
        // '모름' 갈래 — 목록 받는 중 · 실패 · 그룹 모드 아님은 '같은 그룹 아님'으로 접지 않는다(덧붙임 M-4).
        #expect(PersonProfileRules.shape(facts { $0.groupMode = true }) == .unknown, "받는 중 · 실패")
        #expect(PersonProfileRules.shape(facts { $0.groupMode = true; $0.inDirectory = true }) == .unknown, "실패한 받기의 옛 목록")
        #expect(PersonProfileRules.shape(facts { $0.directoryOK = true }) == .unknown, "legacy(그룹 모드 아님)")
        // 성공한 목록에 있으면 같은 그룹이다(그룹 모드의 목록은 같은 그룹만 준다 — 덧붙임 M-7). 없으면 아님.
        #expect(PersonProfileRules.shape(facts { $0.directoryOK = true; $0.groupMode = true; $0.inDirectory = true }) == .peer)
        #expect(PersonProfileRules.shape(facts { $0.directoryOK = true; $0.groupMode = true }) == .notPeer)
    }

    @Test("메시지 단추 · 상태 메시지 · 근무 칸 자리 · 1분 안 글(덧붙임 M-3 · M-5 · M-6 · M-7)")
    func addendumRules() {
        let header = PersonProfileAnchor.messageHeader(peerID: "x")
        #expect(PersonProfileRules.showsMessage(.notPeer, anchor: header), "1:1 머리에서 연 '같은 그룹 아님'은 메시지 단추(카드만 닫힘)")
        #expect(!PersonProfileRules.showsMessage(.notPeer, anchor: .screen(.poke)))
        #expect(PersonProfileRules.showsMessage(.peer, anchor: .screen(.home)) && PersonProfileRules.showsMessage(.unknown, anchor: .screen(.poke)))
        for shape in [PersonProfileShape.me, .blocked, .suspended] {
            #expect(!PersonProfileRules.showsMessage(shape, anchor: header))
        }
        // 상태 메시지: 근무를 숨긴 남은 받은 목록에 있을 때만.
        #expect(!PersonProfileRules.showsStatusMessage(isMe: false, workHidden: true, inFreshDirectory: false))
        #expect(PersonProfileRules.showsStatusMessage(isMe: false, workHidden: true, inFreshDirectory: true))
        #expect(PersonProfileRules.showsStatusMessage(isMe: false, workHidden: false, inFreshDirectory: false))
        #expect(PersonProfileRules.showsStatusMessage(isMe: true, workHidden: true, inFreshDirectory: false))
        // 근무 칸 자리 — 기준선(.shown)과 한 칸씩만 다르게.
        func state(_ shape: PersonProfileShape = .peer, group: Bool = true, available: Bool = true, hidden: Bool = false,
                   basisKnown: Bool = true, basisFailed: Bool = false,
                   directory: PersonProfileDirectoryOutcome = .ok, refreshing: Bool = false,
                   boardPresent: Bool = false) -> PersonProfileWorkState {
            PersonProfileRules.workState(shape: shape, groupMode: group, workAvailable: available, workHidden: hidden,
                                         basisKnown: basisKnown, basisFailed: basisFailed, directory: directory,
                                         refreshing: refreshing, basisBoardPresent: boardPresent)
        }
        #expect(state() == .shown)
        #expect(state(refreshing: true) == .loading, "열 때 낡은 보드를 새로 받는 중인데 값을 보였다(세 기기 표준)")
        #expect(state(hidden: true, refreshing: true) == .loading)
        #expect(state(.notPeer, refreshing: true) == .hidden)
        #expect(state(available: false) == .loading, "기준 보드가 아직 없다")
        #expect(state(available: false, boardPresent: true) == .hidden,
                "기준 보드가 왔는데 그 사람 줄이 없다(그 그룹을 나갔다) — 카드를 닫을 때까지 '불러오는 중'에 멈췄다(검토 H-2)")
        #expect(state(available: false, refreshing: true, boardPresent: true) == .loading)
        #expect(state(available: false, basisFailed: true, boardPresent: true) == .failed)
        #expect(state(available: false, hidden: true) == .hidden, "근무 숨김")
        #expect(state(available: false, basisFailed: true) == .failed)
        #expect(state(available: false, basisKnown: false, directory: .loading) == .loading)
        #expect(state(available: false, basisKnown: false, directory: .failed) == .failed)
        #expect(state(available: false, basisKnown: false) == .hidden, "목록이 왔는데 겹치는 그룹을 모른다")
        #expect(state(.unknown, available: false, directory: .loading) == .loading)
        #expect(state(.unknown, available: false, directory: .failed) == .failed)
        #expect(state(.unknown, group: false, available: false, directory: .failed) == .hidden, "legacy")
        #expect(state(.notPeer, available: false) == .hidden && state(.blocked) == .hidden)
        // 셋째 판 decl-08: 근무 줄은 '근무 중'만('방금 시작했어요' · 'N분째'는 콕 목록 · 그룹 카드 줄에 있다). 타일의 0분은 그대로.
        #expect(PersonProfileCopy.working == "근무 중")
        #expect(PersonProfileCopy.rankValue(1, of: 3) == "1위 · 3명")
        #expect(PersonProfileRules.hoursMinutes(59) == "0분")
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
        // 기준 그룹: 홈은 고른 그룹. 그룹 화면(명단 · 대화방) · 콕 · 1:1 머리는 겹치면 고른 그룹 · 아니면 겹치는 첫 그룹(12-06 검토 H-2 —
        // 대화방 옛 글에는 고른 그룹을 나간 사람도 있다).
        #expect(PersonProfileRules.basisTeamID(anchor: .screen(.home), isMe: false, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: ["B"]) == "A")
        let chat = PersonProfileAnchor.screen(.group(.chat, teamID: "A", returnsToPoke: false))
        #expect(PersonProfileRules.basisTeamID(anchor: chat, isMe: false, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: ["B"]) == "B",
                "대화방의 나간 사람을 고른 그룹 기준으로 셌다")
        #expect(PersonProfileRules.basisTeamID(anchor: chat, isMe: false, currentTeamID: "A", onCurrentRoster: true, sharedOrdered: ["B"]) == "A")
        #expect(PersonProfileRules.basisTeamID(anchor: chat, isMe: true, currentTeamID: "A", onCurrentRoster: false, sharedOrdered: nil) == "A")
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
        #expect(card.workState == .shown && !card.showsRetryRow && card.showsMessage && card.basisCaption == "아잉 스터디 기준")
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
        #expect(store.personProfileCard?.workState == .hidden, "근무 비공개 줄의 근무 칸을 지어냈다")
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

    @Test("다른 그룹 기준 — 열려 있는 동안 60초마다 다시 받고, 다시 받기가 실패하면 저절로 거듭 부르지 않고 [다시 시도]만 · 90초 뒤 '연결 끊김'에서 멈춘다(덧붙임 M-2 · 세 기기 표준)")
    func otherGroupBasisRefreshes() async throws {
        let host = "profile-other-refresh"
        let faults = PP.Faults()
        let store = profileStore(host, faults: faults)
        defer { stop(store) }
        var clockNow = PP.now
        store.clock = { clockNow }
        store.togglePokePanel()
        #expect(await open(store, PP.seojun, at: .screen(.poke), seed: PersonProfileSeed(name: "서준")))
        #expect(store.personProfile?.basisBoardReceivedAt == PP.now)
        func boardCalls() -> Int { GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_status_board" }.count }
        // 받은 직후 박자는 건너뛴다(5초 여유 — 30초 루프에서 실제 간격 60초 안팎).
        clockNow = PP.now.addingTimeInterval(54)
        store.refreshPersonProfileBasisIfDue()
        #expect(boardCalls() == 1, "60초 박자 전에 다시 받았다")
        clockNow = PP.now.addingTimeInterval(61)
        store.refreshPersonProfileBasisIfDue()
        #expect(await settle { boardCalls() == 2 && store.personProfile?.basisBoardLoading == false })
        let second = try #require(store.personProfile?.basisBoardReceivedAt)
        #expect(second == PP.now.addingTimeInterval(61))
        #expect(store.personProfileCard?.showsRetryRow == false)
        // 다시 받기가 실패한다 — 받은 값은 그대로 두고 타일 아래 실패 줄 + [다시 시도].
        faults.fail("team_status_board")
        clockNow = second.addingTimeInterval(61)
        store.refreshPersonProfileBasisIfDue()
        #expect(await settle { boardCalls() == 3 && store.personProfile?.basisBoardLoading == false })
        #expect(store.personProfile?.basisBoard != nil && store.personProfile?.basisBoardFailed == false)
        var card = try #require(store.personProfileCard)
        #expect(card.workState == .shown && card.showsRetryRow, "다시 받기 실패에 실패 줄이 없다")
        // 실패 뒤에는 30초 루프가 몇 번을 돌아도 저절로 다시 부르지 않는다(안드로이드의 실패 고리 — 세 기기 표준).
        // (요청은 Task 로 나가 가짜 서버에 늦게 닿는다 — '받는 중' 깃발을 바로 보고, 잠깐 기다린 뒤 센다.)
        for extra in [30.0, 61, 200, 900] {
            clockNow = second.addingTimeInterval(61 + extra)
            store.refreshPersonProfileBasisIfDue()
            #expect(store.personProfile?.basisBoardLoading == false, "\(extra)초: 실패 뒤 [다시 시도] 없이 다시 불렀다")
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(boardCalls() == 3, "실패 뒤 [다시 시도] 없이 다시 불렀다")
        let fresh = try #require(store.personProfileWork(now: second.addingTimeInterval(90)))
        #expect(fresh.line == .working(seconds: Int(second.addingTimeInterval(90).timeIntervalSince(PP.now.addingTimeInterval(-1_800)))))
        let aged = try #require(store.personProfileWork(now: second.addingTimeInterval(91)))
        let later = try #require(store.personProfileWork(now: second.addingTimeInterval(600)))
        #expect(aged.line == .stale && later.line == .stale)
        #expect(aged.todaySeconds == later.todaySeconds && aged.weekSeconds == later.weekSeconds, "끊긴 줄의 오늘 · 이번 주가 계속 자랐다")
        #expect(aged.todaySeconds == 5_400, "보드 시각(서버 now)에 멈춘다: 닫힌 3600 + 열린 1800")
        // [다시 시도] — 값은 그대로 둔 채 한 번 부르고, 성공하면 실패 줄이 걷히고 다시 근무 중.
        faults.heal("team_status_board")
        clockNow = second.addingTimeInterval(700)
        store.retryPersonProfile()
        #expect(store.personProfileCard?.workState == .shown, "다시 시도하는 동안 값을 걷었다(깜박임)")
        #expect(await settle { boardCalls() == 4 && store.personProfile?.basisBoardReceivedAt == second.addingTimeInterval(700) })
        card = try #require(store.personProfileCard)
        #expect(!card.showsRetryRow)
        let back = try #require(store.personProfileWork(now: second.addingTimeInterval(710)))
        #expect(back.line != .stale)
        // 성공했으니 60초 박자가 다시 돈다.
        clockNow = second.addingTimeInterval(700 + 61)
        store.refreshPersonProfileBasisIfDue()
        #expect(await settle { boardCalls() == 5 })
    }

    @Test("홈 줄 — 받기가 실패해 보드가 90초 넘게 묵으면 남의 근무 중 줄은 '연결 끊김'(근무 중 수에서 빠짐 · 오늘 · 이번 주 멈춤) · 내 줄은 그대로 · 카드와 같은 판정(결재 #d_BkiIxCt8zPeQ)")
    func homeRowsShareStaleJudgement() async throws {
        let host = "profile-home-stale"
        let faults = PP.Faults()
        let store = profileStore(host, faults: faults)
        defer { stop(store) }
        var clockNow = PP.now
        store.clock = { clockNow }
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
        #expect(store.groupBoardReceivedAt == PP.now)
        // 끊김 흉내: 30초 박자의 받기가 실패한다 — 보드는 그대로(받은 시각도 그대로).
        faults.fail("work_tick_v2", "team_status_board")
        clockNow = PP.now.addingTimeInterval(60)
        await store.refreshTeamStatus()
        #expect(store.groupBoardReceivedAt == PP.now, "실패한 받기가 받은 시각을 찍었다")
        let minji = try #require(store.teamMembers.first { $0.id == F.minji })
        let me = try #require(store.teamMembers.first { $0.id == F.me })
        func working(_ at: TimeInterval) -> [String] {
            store.teamMembers.filter { store.displayPresence(of: $0, now: PP.now.addingTimeInterval(at)) == .activeWorking }.map(\.id).sorted()
        }
        // 90초까지는 지금처럼(준호는 서버가 준 stale 이라 처음부터 빠진다).
        #expect(working(90) == [F.me, F.minji].sorted())
        #expect(store.groupRowOverlay(for: F.minji, now: PP.now.addingTimeInterval(90))?.stale == false)
        // 91초 — 민지는 '연결 끊김'(홈 줄의 '신호가 끊긴 지 좀 됐어요' · 근무 중 수에서 빠짐). 내 줄은 내 시계라 그대로.
        #expect(working(91) == [F.me], "받기가 실패하는 동안 근무를 끝냈을 수 있는 사람을 '근무 중'으로 셌다")
        #expect(store.groupRowOverlay(for: F.minji, now: PP.now.addingTimeInterval(91))?.stale == true)
        #expect(store.groupRowOverlay(for: F.me, now: PP.now.addingTimeInterval(91))?.stale == false)
        if case .staleWorking(let frozen) = store.displayPresence(of: minji, now: PP.now.addingTimeInterval(600)) {
            #expect(frozen == 7_300, "끊긴 줄의 '현재' 시간이 보드 시각에 멈추지 않았다")
        } else {
            Issue.record("600초 뒤 민지가 끊김이 아니다")
        }
        #expect(store.displayTodaySeconds(of: minji, now: PP.now.addingTimeInterval(91)) == 9_000)
        #expect(store.displayTodaySeconds(of: minji, now: PP.now.addingTimeInterval(600)) == 9_000, "끊긴 동안 오늘 시간이 부풀었다")
        #expect(store.displayWeeklySeconds(of: minji, now: PP.now.addingTimeInterval(600)) == 108_000, "끊긴 동안 이번 주가 부풀었다")
        #expect(store.displayPresence(of: me, now: PP.now.addingTimeInterval(600)) == .activeWorking)
        // 카드와 홈 줄이 같은 사람에 대해 같은 말을 한다(같은 시각마다 줄 · 오늘 · 이번 주).
        clockNow = PP.now
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        for at in [30.0, 90, 91, 600] {
            let now = PP.now.addingTimeInterval(at)
            let card = try #require(store.personProfileWork(now: now))
            let homeStale: Bool = { if case .staleWorking = store.displayPresence(of: minji, now: now) { return true } else { return false } }()
            #expect((card.line == .stale) == homeStale, "\(at)초: 카드와 홈 줄의 끊김이 다르다")
            #expect(card.todaySeconds == store.displayTodaySeconds(of: minji, now: now), "\(at)초: 오늘이 다르다")
            #expect(card.weekSeconds == store.displayWeeklySeconds(of: minji, now: now), "\(at)초: 이번 주가 다르다")
        }
        store.closePersonProfile()
        // 받기가 다시 성공하면 새 시각으로 근무 중.
        faults.heal("work_tick_v2", "team_status_board")
        clockNow = PP.now.addingTimeInterval(600)
        await store.refreshTeamStatus()
        #expect(store.groupBoardReceivedAt == PP.now.addingTimeInterval(600))
        #expect(working(620).contains(F.minji))
    }

    @Test("고른 그룹 기준 카드 — 열 때 보드가 60초보다 오래됐으면 새로 받을 때까지 '불러오는 중' · 실패면 홈 줄과 같은 값 + [다시 시도](저절로 안 부름) · 다시 시도는 값을 두고(세 기기 표준)")
    func currentBoardOldOnOpenLoads() async throws {
        let host = "profile-current-old"
        let faults = PP.Faults()
        let store = profileStore(host, faults: faults)
        defer { stop(store) }
        var clockNow = PP.now
        store.clock = { clockNow }
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
        func fetches() -> Int {
            GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_status_board" || $0.rpc == "work_tick_v2" }.count
        }
        // 60초 안의 보드 — 새로 받지 않고 바로 값.
        clockNow = PP.now.addingTimeInterval(59)
        let before = fetches()
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.personProfileCard?.workState == .shown)
        #expect(fetches() == before)
        store.closePersonProfile()
        // 120초 묵은 보드 — 여는 순간 '불러오는 중', 받으면 값.
        clockNow = PP.now.addingTimeInterval(120)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.personProfileCard?.workState == .loading, "낡은 근무 시간을 먼저 보였다")
        #expect(await settle { store.personProfile?.currentBoardRefreshing == false })
        #expect(store.groupBoardReceivedAt == PP.now.addingTimeInterval(120))
        var card = try #require(store.personProfileCard)
        #expect(card.workState == .shown && !card.showsRetryRow)
        store.closePersonProfile()
        // 받기가 실패하는 동안 300초 묵은 보드로 연다 — 받는 동안 '불러오는 중', 실패하면 홈 줄과 같은 값('연결 끊김') + 실패 줄.
        faults.fail("work_tick_v2", "team_status_board")
        clockNow = PP.now.addingTimeInterval(420)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.personProfileCard?.workState == .loading)
        #expect(await settle { store.personProfile?.currentBoardRefreshing == false })
        card = try #require(store.personProfileCard)
        #expect(card.workState == .shown && card.showsRetryRow, "실패했는데 [다시 시도]가 없다")
        let work = try #require(store.personProfileWork(now: clockNow))
        let minji = try #require(store.teamMembers.first { $0.id == F.minji })
        #expect(work.line == .stale && store.groupRowOverlay(for: F.minji, now: clockNow)?.stale == true, "카드와 홈 줄이 다르다")
        #expect(work.todaySeconds == store.displayTodaySeconds(of: minji, now: clockNow))
        // 저절로 거듭 부르지 않는다 — 카드가 열려 있는 채 시간이 흘러도 카드 몫의 요청은 없다.
        let afterFail = fetches()
        clockNow = PP.now.addingTimeInterval(900)
        store.refreshPersonProfileBasisIfDue()
        _ = store.personProfileCard
        _ = store.personProfileWork(now: clockNow)
        store.loadPersonProfileBasis()
        #expect(store.personProfile?.currentBoardRefreshing == false)
        try await Task.sleep(for: .milliseconds(100))
        #expect(fetches() == afterFail, "실패 뒤 카드가 저절로 다시 불렀다")
        // [다시 시도] — 값을 걷지 않고(깜박임 없음) 한 번 부른다. 성공하면 실패 줄이 걷히고 근무 중.
        faults.heal("work_tick_v2", "team_status_board")
        store.retryPersonProfile()
        #expect(store.personProfileCard?.workState == .shown, "다시 시도가 값을 걷었다")
        #expect(await settle { store.personProfile?.currentBoardRefreshing == false && store.personProfile?.currentBoardFailedAt == nil
            && store.groupBoardReceivedAt == PP.now.addingTimeInterval(900) })
        card = try #require(store.personProfileCard)
        #expect(!card.showsRetryRow)
        #expect(try #require(store.personProfileWork(now: clockNow)).line != .stale)
        // 내 카드는 내 시계 — 오래된 보드여도 '불러오는 중'으로 막지 않는다.
        store.closePersonProfile()
        clockNow = PP.now.addingTimeInterval(2_000)
        #expect(store.openPersonProfile(userID: F.me, at: .screen(.home)))
        #expect(store.personProfileCard?.workState == .shown)
    }

    @Test("고른 그룹 보드 — 받기가 실패한 채 받은 지 90초가 넘으면 남의 근무 중 줄은 '연결 끊김'(오늘 · 이번 주 멈춤) · 내 줄은 그대로 · 새 보드면 다시 근무 중(덧붙임 M-1)")
    func currentBoardAgesIntoStale() async throws {
        let faults = PP.Faults()
        let store = profileStore("profile-current-stale", faults: faults)
        defer { stop(store) }
        var clockNow = PP.now
        store.clock = { clockNow }
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
        #expect(store.groupBoardReceivedAt == PP.now, "보드를 받아들인 시각을 안 찍었다")
        #expect(await open(store, F.minji, at: .screen(.home)))
        // 받기 끊김 흉내 — 받은 뒤 30초 박자 하나가 새 보드 없이 끝났다(12-06 검토 H-1: 묵기만 한 보드는 끊김이 아니다 — quietBoardDoesNotFlicker).
        faults.fail("work_tick_v2", "team_status_board")
        clockNow = PP.now.addingTimeInterval(30)
        _ = await store.workTickIfPossible()
        #expect(store.groupBoardReceivedAt == PP.now && store.groupBoardMissedAt == clockNow)
        faults.heal("work_tick_v2", "team_status_board")
        let fresh = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(90)))
        #expect(fresh.line == .working(seconds: 7_390))
        let aged = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(91)))
        let later = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(600)))
        #expect(aged.line == .stale && later.line == .stale)
        #expect(aged.todaySeconds == 9_000 && later.todaySeconds == 9_000, "받기가 실패하는 동안 오늘 값이 부풀었다")
        #expect(aged.weekSeconds == later.weekSeconds && aged.weekSeconds == 108_000)
        // 내 줄은 내 시계 — 끊김으로 보지 않는다.
        #expect(store.openPersonProfile(userID: F.me, at: .screen(.home)))
        let me = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(600)))
        #expect(me.line != .stale)
        // 새 보드가 오면 다시 근무 중.
        #expect(await open(store, F.minji, at: .screen(.home)))
        clockNow = PP.now.addingTimeInterval(600)
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now.addingTimeInterval(600), myRole: "owner"))
        let renewed = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(620)))
        #expect(renewed.line == .working(seconds: 7_320))
        // 보드를 비우면 받은 시각도 지운다(그룹 → legacy).
        store.dropGroupListForLegacy()
        #expect(store.groupBoardReceivedAt == nil)
    }

    @Test("홈 줄 — 근무 밖 박자(약 300초)로 묵기만 한 보드는 '연결 끊김'이 아니다(팝업을 열 때 깜박이지 않는다) · 받기가 새 보드 없이 끝나면 그때 끊김 · 받기 시도조차 없이 근무 밖 박자 상한을 넘으면(잠에서 깸) 첫 받기 전 끊김(12-06 검토 H-1)")
    func quietBoardDoesNotFlicker() async throws {
        let faults = PP.Faults()
        let store = profileStore("profile-quiet-board", faults: faults)
        defer { stop(store) }
        var clockNow = PP.now
        store.clock = { clockNow }
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
        // 근무 밖 · 팝업 닫힘 — 30초 루프는 느린 박자(약 300초)로 돈다(시험 가게는 팝업이 열린 채로 시작한다).
        store.isMenuPresented = false
        #expect(store.startedAt == nil, "근무 중(시험 전제)")
        #expect(store.pendingItems.isEmpty && !store.refreshLoopIsFast, "느린 박자가 아니다(시험 전제)")
        let minji = try #require(store.teamMembers.first { $0.id == F.minji })
        func chip(_ now: Date) -> Int { store.teamMembers.filter { store.displayPresence(of: $0, now: now) == .activeWorking }.count }
        let working = chip(PP.now)
        #expect(working == 2)
        // ⓐ 받은 지 200초에 팝업을 연다 — 시계는 당겨지고(displayNow), 열 때 받기(.task 왕복)는 아직 안 닿았다.
        clockNow = PP.now.addingTimeInterval(200)
        store.setMenuPresented(true)
        #expect(store.displayNow == clockNow)
        #expect(store.displayPresence(of: minji, now: store.displayNow) == .activeWorking,
                "받기가 잘 되는데 팝업을 열자 근무 중인 동료가 '연결 끊김'으로 깜박였다")
        #expect(chip(store.displayNow) == working, "팝업을 열자 '근무 중 N명'이 잠깐 줄었다")
        // 느린 박자 상한(받은 지 410초)까지도 그대로.
        let ceiling = WorkTimerStore.groupBoardQuietCeilingSeconds
        #expect(ceiling == 410)
        #expect(store.groupRowOverlay(for: F.minji, now: PP.now.addingTimeInterval(ceiling))?.stale == false)
        // ⓑ 열 때 받기가 새 보드 없이 끝나면 — 그때 '연결 끊김'(근무 중 수에서 빠짐). 내 줄은 그대로.
        faults.fail("work_tick_v2", "team_status_board")
        await store.refreshTeamStatusOnDemand()
        #expect(store.groupBoardReceivedAt == PP.now && store.groupBoardMissedAt == clockNow)
        if case .staleWorking = store.displayPresence(of: minji, now: clockNow) {} else {
            Issue.record("열 때 받기가 실패했는데 '근무 중'으로 남았다")
        }
        #expect(chip(clockNow) == working - 1)
        #expect(store.groupRowOverlay(for: F.me, now: clockNow)?.stale == false)
        // 받기가 다시 되면 바로 근무 중 — 끊김 표시도 걷힌다.
        faults.heal("work_tick_v2", "team_status_board")
        await store.refreshTeamStatusOnDemand()
        #expect(store.groupBoardReceivedAt == clockNow && store.groupBoardMissedAt == nil)
        #expect(chip(clockNow) == working)
        // 30초 박자도 같다 — 성공한 박자는 끊김을 적지 않고, 새 보드 없이 끝난 박자는 적는다.
        store.setMenuPresented(false)
        clockNow = clockNow.addingTimeInterval(300)
        _ = await store.workTickIfPossible()
        #expect(store.groupBoardReceivedAt == clockNow && store.groupBoardMissedAt == nil)
        faults.fail("work_tick_v2", "team_status_board")
        clockNow = clockNow.addingTimeInterval(300)
        _ = await store.workTickIfPossible()
        #expect(store.groupBoardMissedAt == clockNow, "실패한 30초 박자가 끊김을 적지 않았다")
        #expect(store.groupRowOverlay(for: F.minji, now: clockNow)?.stale == true)
        // ⓒ 잠에서 깸 — 받은 뒤 받기 시도조차 없이 상한을 넘었다(루프가 멈춰 있었다). 첫 받기가 닿기 전까지 '연결 끊김'.
        faults.heal("work_tick_v2", "team_status_board")
        _ = await store.workTickIfPossible()
        let received = try #require(store.groupBoardReceivedAt)
        #expect(received == clockNow && store.groupBoardMissedAt == nil)
        #expect(store.groupRowOverlay(for: F.minji, now: received.addingTimeInterval(ceiling))?.stale == false)
        #expect(store.groupRowOverlay(for: F.minji, now: received.addingTimeInterval(ceiling + 1))?.stale == true)
        #expect(store.groupRowOverlay(for: F.minji, now: received.addingTimeInterval(500))?.stale == true,
                "잠에서 깬 뒤 첫 받기 전에 낡은 '근무 중'을 보였다")
        // 보드를 비우면(그룹 → legacy) 끊김 표시도 함께 걷힌다.
        faults.fail("work_tick_v2", "team_status_board")
        _ = await store.workTickIfPossible()
        #expect(store.groupBoardMissedAt != nil)
        store.dropGroupListForLegacy()
        #expect(store.groupBoardReceivedAt == nil && store.groupBoardMissedAt == nil)
    }

    @Test("홈 줄 — 팝업을 열자마자 닫아 열 때 받기가 취소돼도 '받기 끊김'으로 적지 않는다(다시 열 때 동료가 '연결 끊김'으로 깜박이지 않는다, 12-06 2차 검토 권장-1)")
    func cancelledFetchIsNotAMiss() async throws {
        // 열 때 받기(.task)가 서버에 닿은 사이 팝업이 닫힌다 — 가짜 서버가 받기 요청을 받는 순간 그 작업을 취소하고, 보드 없이 끝낸다.
        final class Closer: @unchecked Sendable {
            private let lock = NSLock()
            private var task: Task<Void, Never>?
            func arm(_ task: Task<Void, Never>) { lock.withLock { self.task = task } }
            func fire() { lock.withLock { task?.cancel() } }
        }
        let closer = Closer()
        let base = PP.handler(directory: PP.standardDirectory)
        let store = groupScreenStore("profile-quick-close", bootstrap: F.bootstrap(teamChat: true)) { call, index in
            if call.rpc == "work_tick_v2" || call.rpc == "team_status_board" {
                closer.fire()
                return GroupStoreStubProtocol.Reply(status: 500, body: #"{"message":"closed"}"#)
            }
            return base(call, index)
        }
        defer { stop(store) }
        // 보드는 PP.now 에 받았다(시계를 먼저 맞추고 넣는다) — 팝업을 연 것은 받은 지 200초.
        var clockNow = PP.now
        store.clock = { clockNow }
        groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
        #expect(store.groupBoardReceivedAt == PP.now)
        clockNow = PP.now.addingTimeInterval(200)
        let minji = try #require(store.teamMembers.first { $0.id == F.minji })
        func chip(_ now: Date) -> Int { store.teamMembers.filter { store.displayPresence(of: $0, now: now) == .activeWorking }.count }
        #expect(chip(clockNow) == 2)
        let quick = Task { await store.refreshTeamStatusOnDemand() }
        closer.arm(quick)
        await quick.value
        #expect(quick.isCancelled, "받기 작업이 취소되지 않았다(시험 전제)")
        #expect(GroupStoreStubProtocol.rpcs(host: "profile-quick-close").contains { $0 == "work_tick_v2" || $0 == "team_status_board" },
                "받기 요청이 나가지 않았다(시험 전제)")
        #expect(store.groupBoardReceivedAt == PP.now, "취소된 받기가 보드를 받았다(시험 전제)")
        #expect(store.groupBoardMissedAt == nil, "취소된 받기를 '받기 끊김'으로 적었다")
        // 다시 연다 — 받은 지 201초, 열 때 받기가 닿기 전에도 근무 중 그대로 · 칩 수 그대로.
        clockNow = PP.now.addingTimeInterval(201)
        #expect(store.displayPresence(of: minji, now: clockNow) == .activeWorking, "다시 열자 근무 중인 동료가 '연결 끊김'으로 깜박였다")
        #expect(chip(clockNow) == 2)
        // 대조군 — 취소가 아닌 실패(같은 가게 · 같은 길 · 같은 500)는 지금처럼 적는다.
        let faults = PP.Faults()
        faults.fail("work_tick_v2", "team_status_board")
        GroupStoreStubProtocol.register(host: "profile-quick-close", handler: PP.handler(directory: PP.standardDirectory, faults: faults))
        await store.refreshTeamStatusOnDemand()
        #expect(store.groupBoardMissedAt == clockNow, "취소가 아닌 실패도 적지 않게 됐다")
    }

    @Test("대화방 옛 글 얼굴 — 고른 그룹을 나갔지만 다른 그룹을 함께 쓰는 사람은 그 그룹 기준 · 기준 보드가 왔는데 그 사람 줄이 없으면 근무 칸을 뺀다('불러오는 중'에 멈추지 않는다, 12-06 검토 H-2)")
    func chatFaceOfLeaverDoesNotHang() async throws {
        // 서준: 아잉 스터디(고른 그룹)를 나갔고 코테 모임을 함께 쓴다(목록 team_ids=[B]). 낯선이: 목록은 아직 아잉 스터디라는데 보드에 줄이 없다.
        let directory = PP.directory([
            PP.dirRow(F.minji, "민지", working: true, teams: [F.teamA]),
            PP.dirRow(PP.seojun, "서준", working: true, teams: [F.teamB]),
            PP.dirRow(PP.stranger, "낯선이", teams: [F.teamA]),
        ])
        let store = profileStore("profile-chat-leaver", directory: directory)
        defer { stop(store) }
        await store.openGroupChatFromPoke(teamID: F.teamA)
        let chat = PersonProfileAnchor.screen(store.personProfileCurrentGroupReturn)
        #expect(store.groupBoardMember(PP.seojun) == nil && store.groupBoardMember(PP.stranger) == nil)
        #expect(await open(store, PP.seojun, at: chat, seed: PersonProfileSeed(name: "서준")))
        var card = try #require(store.personProfileCard)
        #expect(card.shape == .peer)
        #expect(card.workState == .shown, "나간 사람의 근무 칸이 '\(card.workState)'에 멈췄다")
        #expect(card.basisCaption == "코테 모임 기준")
        let work = try #require(store.personProfileWork(now: PP.now.addingTimeInterval(60)))
        #expect(work.line == .working(seconds: 1_860) && work.todaySeconds == 5_460 && work.weekSeconds == 36_060)
        // 목록은 아직 고른 그룹이라는데 보드에 줄이 없다 — 오지 않을 줄을 기다리지 않고 근무 칸을 뺀다.
        #expect(await open(store, PP.stranger, at: chat, seed: PersonProfileSeed(name: "낯선이")))
        card = try #require(store.personProfileCard)
        #expect(card.shape == .peer && card.workState == .hidden, "보드에 없는 사람의 근무 칸이 '\(card.workState)'에 멈췄다")
        try await Task.sleep(for: .milliseconds(50))
        #expect(store.personProfileCard?.workState == .hidden)
        // 고른 그룹 사람은 그대로 고른 그룹 기준.
        #expect(await open(store, F.minji, at: chat))
        card = try #require(store.personProfileCard)
        #expect(card.workState == .shown && card.basisCaption == "아잉 스터디 기준")
    }

    @Test("카드를 연 뒤 기준 그룹이 바뀌면(그 사람이 막 고른 그룹을 나감) 다음 박자에 새 기준 보드 · 순위를 한 번 부른다 — '불러오는 중'에 멈추지 않는다 · 실패면 [다시 시도]만 기다린다(12-06 2차 검토 F-1)")
    func basisChangeAfterOpenLoadsTheNewBasisOnce() async throws {
        final class BBoard: @unchecked Sendable {
            private let lock = NSLock()
            private var count = 0
            private var failing = false
            func hit() -> Bool { lock.withLock { count += 1; return failing } }
            func fail() { lock.withLock { failing = true } }
            var hits: Int { lock.withLock { count } }
        }
        // 서준이 아직 아잉 스터디 보드에 남아 있다(막 나감) — 목록은 이미 코테 모임만.
        let boardWithSeojun = F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "owner", now: PP.now, members: [
            F.boardMember(F.me, "예성", role: "owner", today: 0, week: 3_600),
            F.boardMember(F.minji, "민지", role: "deputy", working: true, since: PP.now.addingTimeInterval(-600), today: 1_800, week: 7_200),
            F.boardMember(PP.seojun, "서준", role: "member", working: true, since: PP.now.addingTimeInterval(-900), today: 900, week: 900),
        ])
        for failB in [false, true] {
            let counter = BBoard()
            if failB { counter.fail() }
            let base = PP.handler(directory: PP.standardDirectory, boardA: boardWithSeojun)
            let host = failB ? "profile-basis-change-fail" : "profile-basis-change"
            let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true), handler: { call, extra in
                if call.rpc == "team_status_board", (call.json["p_team_id"] as? String) == F.teamB, counter.hit() {
                    return Reply(status: 500, body: #"{"message":"boom"}"#)
                }
                return base(call, extra)
            })
            defer { stop(store) }
            groupScreenSeed(store, mine: PP.mine, board: boardWithSeojun)
            await store.openGroupChatFromPoke(teamID: F.teamA)
            let chat = PersonProfileAnchor.screen(store.personProfileCurrentGroupReturn)
            #expect(await open(store, PP.seojun, at: chat, seed: PersonProfileSeed(name: "서준")))
            #expect(store.personProfileCard?.basisCaption == "아잉 스터디 기준", "전제: 보드에 남아 있는 동안은 고른 그룹 기준")
            #expect(counter.hits == 0)
            // 새로 받은 아잉 스터디 보드에는 서준이 없다 → 기준이 코테 모임으로 바뀐다. 30초 박자가 부르는 자리.
            groupScreenSeed(store, mine: PP.mine, board: F.studyBoard(now: PP.now, myRole: "owner"))
            store.refreshPersonProfileBasisIfDue()
            #expect(await settle { store.personProfile.map { $0.basisBoard != nil || $0.basisBoardFailed } ?? false },
                    "기준이 바뀌었는데 새 기준 보드를 아무도 부르지 않는다")
            #expect(counter.hits == 1)
            let card = try #require(store.personProfileCard)
            if failB {
                // `.failed` 는 근무 칸 자리에 실패 줄 + [다시 시도](`PersonProfileLoadFailedRow`)를 그린다.
                #expect(card.workState == .failed, "새 기준 보드 받기가 실패했는데 실패 줄 · [다시 시도]가 없다: \(card.workState)")
            } else {
                #expect(card.workState == .shown, "새 기준인데 근무 칸이 '\(card.workState)'")
                #expect(card.basisCaption == "코테 모임 기준")
                #expect(await settle { store.personProfile?.rankingLoaded == true })
                #expect(store.personProfile?.rankingRequested == F.teamB)
                #expect(store.personProfile?.ranking?.rows?.contains { $0.id == PP.seojun } == true, "순위가 앞 기준(아잉 스터디) 그대로다")
            }
            // 다음 박자 — 같은 기준은 다시 부르지 않는다(실패면 [다시 시도]만 기다린다).
            store.refreshPersonProfileBasisIfDue()
            try await Task.sleep(for: .milliseconds(50))
            #expect(counter.hits == 1, "같은 기준 보드를 박자마다 또 부른다")
        }
    }

    @Test("카드 몸통은 시계를 읽지 않는다 — 시계(displayNow)를 60번 밀어도 카드 값은 다시 계산되지 않고 시계 잎만 60번 따라간다(인계 6-7 · 12-06 검토 S-1)")
    func cardBodyIgnoresClock() async throws {
        let store = profileStore("profile-clock-leaf")
        defer { stop(store) }
        store.togglePokePanel()
        for (id, anchor) in [(F.minji, PersonProfileAnchor.screen(.home)), (F.haneul, .screen(.home)), (PP.seojun, .screen(.poke))] {
            if anchor == .screen(.home), store.isPokePanelVisible { store.togglePokePanel() }
            if anchor == .screen(.poke), !store.isPokePanelVisible { store.togglePokePanel() }
            #expect(await open(store, id, at: anchor))
            #expect(store.personProfileCard != nil)
            let body = ObservationHits(), leaf = ObservationHits()
            for _ in 0..<60 {
                withObservationTracking { _ = store.personProfileCard } onChange: { body.hit() }
                withObservationTracking { _ = store.personProfileWork(now: store.displayNow) } onChange: { leaf.hit() }
                store.displayNow = store.displayNow.addingTimeInterval(1)
            }
            #expect(body.count == 0, "\(id): 시계가 한 칸 갈 때마다 카드 몸통이 다시 계산됐다(\(body.count)번)")
            #expect(leaf.count == 60, "\(id): 시계 잎이 시계를 따라가지 않았다(\(leaf.count)번)")
        }
    }

    @Test("다른 그룹 기준 카드 — 근무 밖이고 고른 그룹에 근무 중인 사람이 없어도 카드가 떠 있는 동안 초침이 돈다 · 닫으면 다시 선다(12-06 검토 S-2)")
    func tickerRunsWhileCardOpen() async throws {
        let quietBoard = F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "owner", now: PP.now, members: [
            F.boardMember(F.me, "예성", role: "owner", today: 0, week: 3_600),
            F.boardMember(F.minji, "민지", role: "deputy", today: 1_800, week: 7_200),
        ])
        let store = profileStore("profile-ticker")
        defer { stop(store) }
        groupScreenSeed(store, mine: PP.mine, board: quietBoard)
        store.togglePokePanel()
        store.setMenuPresented(true)
        #expect(store.startedAt == nil && !store.teamMembers.contains { $0.status == .working })
        #expect(store.tickerTask == nil, "근무 중인 사람이 없는데 초침이 돈다(시험 전제)")
        #expect(await open(store, PP.seojun, at: .screen(.poke), seed: PersonProfileSeed(name: "서준")))
        #expect(store.personProfileCard?.basisCaption == "코테 모임 기준")
        #expect(store.tickerTask != nil, "다른 그룹 카드가 떠 있는데 초침이 서 있다 — 근무 시간 · 끊김이 팝업을 연 시각에 멈춘다")
        store.closePersonProfile()
        #expect(store.tickerTask == nil, "카드를 닫았는데 카드 몫 초침이 남았다")
    }

    @Test("대화방 얼굴 단추 — 탈퇴 · 보낸 사람 없음 · 빈 id · 내 글은 단추가 아니다 · 남의 글은 대화방 자리에서 그 사람 카드를 연다(12-06 검토 S-3)")
    func chatProfileActionTable() async throws {
        let store = profileStore("profile-chat-action")
        defer { stop(store) }
        await store.openGroupChatFromPoke(teamID: F.teamA)
        func message(_ from: String?, deleted: Bool = false) -> GroupChatMessage {
            let card = from.map { #"{"user_id":"\#($0)","display_name":"민지","avatar_url":null,"character":"aing"}"# } ?? "null"
            return F.decode(GroupChatMessage.self, #"{"message_id":1,"from":\#(card),"from_deleted":\#(deleted),"body":"안녕"}"#)
        }
        #expect(GroupChatContent.profileAction(store: store, message: message(F.minji, deleted: true)) == nil, "탈퇴한 사람")
        #expect(GroupChatContent.profileAction(store: store, message: message(nil, deleted: true)) == nil, "보낸 사람 없음(탈퇴)")
        #expect(GroupChatContent.profileAction(store: store, message: message(nil)) == nil, "보낸 사람 없음")
        #expect(GroupChatContent.profileAction(store: store, message: message("")) == nil, "빈 id")
        #expect(GroupChatContent.profileAction(store: store, message: message(F.me)) == nil, "내 글")
        let open = try #require(GroupChatContent.profileAction(store: store, message: message(F.minji)), "남의 글 얼굴이 단추가 아니다")
        open()
        let profile = try #require(store.visiblePersonProfile, "얼굴을 눌렀는데 카드가 안 떴다")
        #expect(profile.userID == F.minji && profile.anchor == .screen(store.personProfileCurrentGroupReturn))
    }

    @Test("받는 중 · 받기 실패 · [다시 시도] — 다른 그룹 보드와 순위(덧붙임 M-3)")
    func loadingFailedRetry() async throws {
        let host = "profile-retry"
        let faults = PP.Faults()
        faults.fail("team_status_board")
        let store = profileStore(host, faults: faults)
        defer { stop(store) }
        store.togglePokePanel()
        #expect(store.openPersonProfile(userID: PP.seojun, at: .screen(.poke), seed: PersonProfileSeed(name: "서준")))
        #expect(store.personProfileCard?.workState == .loading, "받는 중인데 '불러오는 중'이 아니다")
        #expect(await settle { store.personProfile?.basisBoardFailed == true })
        // 고른 그룹이 아닌 그룹(코테 모임) 보드가 실패했다 — 근무 숨김과 갈라 실패 줄을 세운다.
        #expect(store.personProfileCard?.workState == .failed)
        faults.heal("team_status_board")
        store.retryPersonProfile()
        #expect(await settle { store.personProfileCard?.workState == .shown })
        #expect(GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_status_board" }.count == 2)

        // 순위만 실패 — 근무 칸은 보이고 그 아래 실패 줄. 다시 시도하면 순위가 선다.
        faults.fail("team_person_ranking")
        #expect(await open(store, F.minji, at: .screen(.poke)))
        var card = try #require(store.personProfileCard)
        #expect(card.workState == .shown && card.showsRetryRow && card.rank == nil)
        faults.heal("team_person_ranking")
        store.retryPersonProfile()
        #expect(await settle { store.personProfile?.rankingLoaded == true && store.personProfile?.rankingFailed == false })
        card = try #require(store.personProfileCard)
        #expect(!card.showsRetryRow && card.rank == PersonProfileRank(rank: 1, of: 3))
    }

    @Test("목록 받기 실패 — '같은 그룹 아님'으로 판정하지 않고 실패 줄 · 다시 시도해 성공하면 같은 그룹(덧붙임 M-4)")
    func directoryFailureIsNotNotPeer() async throws {
        let host = "profile-directory-fail"
        let faults = PP.Faults()
        faults.fail("app_user_directory")
        let store = profileStore(host, faults: faults)
        defer { stop(store) }
        store.openMessagePanel(peer: PP.stranger)
        #expect(await open(store, PP.stranger, at: .messageHeader(peerID: PP.stranger)))
        var card = try #require(store.personProfileCard)
        #expect(store.personProfile?.directoryOutcome == .failed)
        #expect(card.shape == .unknown && card.workState == .failed, "목록을 못 받았는데 '같은 그룹 아님'으로 접었다")
        #expect(card.menu.contains(.report) && card.showsMessage)
        faults.heal("app_user_directory")
        faults.setDirectory(PP.directory([PP.dirRow(PP.stranger, "소라", working: true, teams: [F.teamB])]))
        store.retryPersonProfile()
        #expect(await settle { store.personProfile?.directoryOutcome == .ok })
        card = try #require(store.personProfileCard)
        #expect(card.shape == .peer)
    }

    @Test("근무 숨김 사람의 상태 메시지 — 이 카드가 받은 목록에 있을 때만(덧붙임 M-5)")
    func hiddenStatusNeedsDirectory() async throws {
        let hiddenWithStatus = F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "owner", now: PP.now, members: [
            F.boardMember(F.me, "예성", role: "owner"),
            F.boardMember(F.haneul, "하늘", role: "member", visible: false)
                .replacingOccurrences(of: #""status_message":null"#, with: #""status_message":"X""#),
        ])
        let faults = PP.Faults()
        faults.fail("app_user_directory")
        let store = profileStore("profile-hidden-status", faults: faults)
        defer { stop(store) }
        groupScreenSeed(store, mine: PP.mine, board: hiddenWithStatus)
        #expect(store.openPersonProfile(userID: F.haneul, at: .screen(.home)))
        #expect(store.personProfileCard?.statusMessage == nil, "목록 받기 전에 숨긴 사람의 상태 메시지를 보였다")
        #expect(await settle { store.personProfile?.directoryOutcome == .failed })
        #expect(store.personProfileCard?.statusMessage == nil, "받기 실패인데 보였다")
        faults.heal("app_user_directory")
        #expect(await open(store, F.haneul, at: .screen(.home)))
        #expect(store.personProfileCard?.statusMessage == nil, "목록에 없는(나를 차단했을 수 있는) 사람의 상태 메시지를 보였다")
        faults.setDirectory(PP.directory([PP.dirRow(F.haneul, "하늘", teams: [F.teamA])]))
        #expect(await open(store, F.haneul, at: .screen(.home)))
        #expect(store.personProfileCard?.statusMessage == "X")
        #expect(store.personProfileCard?.workState == .hidden)
    }

    @Test("같은 그룹 아님(성공한 목록에 없음 · 메시지 단추는 1:1 머리만) · 목록에 있으면 같은 그룹 · 차단한 사람")
    func notPeerUnknownBlocked() async throws {
        let directory = PP.directory([
            PP.dirRow(F.minji, "민지", teams: [F.teamA]),
            PP.dirRow(PP.seojun, "서준", teams: nil),
        ])
        let store = profileStore("profile-shapes", directory: directory,
                                 blocks: #"[{"user_id":"\#(F.minji)","display_name":"민지"}]"#)
        defer { stop(store) }
        // 성공한 목록에 없는 사람을 1:1 머리에서 연다 — 같은 그룹 아님 · ⋯ 는 [차단]만 · 메시지 단추는 있다(카드만 닫힘).
        store.openMessagePanel(peer: PP.stranger)
        #expect(await open(store, PP.stranger, at: .messageHeader(peerID: PP.stranger)))
        var card = try #require(store.personProfileCard)
        #expect(card.shape == .notPeer && card.menu == [.block] && card.showsMessage && card.poke == .hidden && card.workState == .hidden)
        #expect(card.sharedGroupNames.isEmpty)
        store.personProfileSendMessage()
        #expect(store.personProfile == nil && store.isMessagePanelVisible && store.selectedMessagePeerID == PP.stranger)
        store.closeMessagePanel()
        // 콕 목록 자리에서 연 같은 사람은 메시지 단추가 없다.
        if !store.isPokePanelVisible { store.togglePokePanel() }
        #expect(await open(store, PP.stranger, at: .screen(.poke)))
        card = try #require(store.personProfileCard)
        #expect(card.shape == .notPeer && !card.showsMessage)
        // team_ids 를 모르는(옛 서버) 사람도 성공한 목록에 있으면 같은 그룹이다(덧붙임 M-7).
        #expect(await open(store, PP.seojun, at: .screen(.poke)))
        card = try #require(store.personProfileCard)
        #expect(card.shape == .peer && card.showsMessage && card.sharedGroupNames.isEmpty,
                "목록에 있는 사람을 '같은 그룹 아님' · '모름'으로 접었다")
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
        // 확인 → 차단: 카드는 '차단한 사람' · 패널(홈) 그대로 · ⋯ = [차단 해제].
        store.confirmBlockFromSheet()
        #expect(await settle { store.blockingPeerID == nil })
        var card = try #require(store.personProfileCard)
        #expect(card.shape == .blocked && card.menu == [.unblock] && card.notice == nil)
        #expect(!store.isPokePanelVisible && !store.isMessagePanelVisible)
        #expect(GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "block_user" && $0.json["p_user"] as? String == F.minji })
        // 차단 해제 ok → '차단한 사람'이 풀린다.
        store.personProfileAskUnblock()
        store.personProfileConfirmUnblock()
        #expect(await settle { !store.unblockingUserIDs.contains(F.minji) })
        card = try #require(store.personProfileCard)
        #expect(card.shape != .blocked && card.notice == nil)
    }

    @Test("차단 · 차단 해제 실패 — 차단 500 이면 사람이 되살아나고 그 카드에 빨간 줄 · 해제 500 이면 빨간 줄 · 차단 그대로(덧붙임 T-2)")
    func blockAndUnblockFailures() async throws {
        let faults = PP.Faults()
        faults.fail("block_user", "unblock_user")
        let store = profileStore("profile-block-fail", blocks: #"[{"user_id":"\#(F.junho)","display_name":"준호"}]"#, faults: faults)
        defer { stop(store) }
        #expect(await open(store, F.minji, at: .screen(.home)))
        store.personProfileBlock()
        store.confirmBlockFromSheet()
        #expect(await settle { store.blockingPeerID == nil })
        var card = try #require(store.personProfileCard)
        #expect(!store.blockHiddenPeerIDs.contains(F.minji) && card.shape == .peer, "차단이 실패했는데 사람을 걷은 채다")
        #expect(card.notice?.isError == true, "차단 실패 줄이 카드에 안 섰다")
        #expect(await open(store, F.junho, at: .screen(.home)))
        _ = await settle { store.blocksLoaded }
        #expect(store.personProfileCard?.shape == .blocked)
        store.personProfileAskUnblock()
        store.personProfileConfirmUnblock()
        #expect(await settle { !store.unblockingUserIDs.contains(F.junho) })
        card = try #require(store.personProfileCard)
        #expect(card.shape == .blocked && card.notice?.isError == true, "해제 실패인데 빨간 줄이 없거나 차단이 풀렸다")
    }

    @Test("다른 차단이 날아가는 중에 [차단하기] — 시트를 그대로 두고 '잠시 후 다시 해 주세요' 줄(덧붙임 2절 끝)")
    func blockWhileAnotherBlockIsFlying() async throws {
        let host = "profile-block-busy"
        let store = profileStore(host)
        defer { stop(store) }
        #expect(await open(store, F.minji, at: .screen(.home)))
        store.personProfileBlock()
        #expect(store.blockReportSheet(on: .profile) != nil)
        store.blockingPeerID = F.junho   // 다른 사람 차단이 도는 중
        store.confirmBlockFromSheet()
        #expect(store.blockReportSheet(on: .profile) != nil, "시트를 지우고 말없이 끝났다")
        #expect(store.blockReportNotice == BlockReportNotice(text: BlockFlowCopy.busy, isError: true, surface: .profile))
        #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "block_user" })
        store.blockingPeerID = nil
    }

    @Test("[신고하고 차단] 도중 팝업을 닫거나 레일을 누르면 — 차단은 하지 않고 '신고만 됐다' 빨간 알림(닫혔으면 다시 열 때)(덧붙임 M-8)")
    func reportThenBlockInterrupted() async throws {
        let host = "profile-report-interrupted"
        let store = profileStore(host)
        defer { stop(store) }
        store.groupReport.noticeSeconds = 60
        // 팝업을 닫는다.
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        let first = store.sendProfileReport(reason: .spam, thenBlock: true)
        store.setMenuPresented(false)
        #expect(await first?.value == true)
        #expect(store.groupReport.heldNotice == GroupReportNotice(text: GroupReportCopy.reportedNotBlocked, isError: true))
        #expect(store.blockReportSheet(on: .profile) == nil && store.blockReportSheet(on: .message) == nil)
        store.setMenuPresented(true)
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.reportedNotBlocked, isError: true))
        #expect(store.groupReport.heldNotice == nil)
        // 레일로 다른 화면 — 팝업은 열린 채.
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        let second = store.sendProfileReport(reason: .spam, thenBlock: true)
        store.togglePokePanel()
        store.reconcilePersonProfileWithScreen()
        #expect(await second?.value == true)
        #expect(store.groupReport.notice == GroupReportNotice(text: GroupReportCopy.reportedNotBlocked, isError: true))
        #expect(store.blockReportSheet(on: .profile) == nil)
        #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "block_user" }, "확인 없이 차단했다")
    }

    @Test("카드를 닫은 뒤 늦게 실패한 차단 — 다음 사람 카드에 빨간 줄을 남기지 않고 팝업 아래로(덧붙임 M-9)")
    func lateBlockFailureDoesNotLeak() async throws {
        let faults = PP.Faults()
        faults.fail("block_user")
        let store = profileStore("profile-late-block", faults: faults)
        defer { stop(store) }
        store.groupReport.noticeSeconds = 60
        #expect(await open(store, F.minji, at: .screen(.home)))
        store.personProfileBlock()
        store.confirmBlockFromSheet()
        store.closePersonProfile()
        #expect(store.openPersonProfile(userID: F.junho, at: .screen(.home)))
        #expect(await settle { store.blockingPeerID == nil })
        #expect(store.personProfileCard?.notice == nil, "앞 사람 차단 실패 줄이 다음 카드에 떴다")
        #expect(store.groupReport.notice?.isError == true)
        // 닫힌 동안 세워진 `.profile` 줄도 새 카드가 걷는다.
        store.closePersonProfile()
        store.blockReportNotice = BlockReportNotice(text: "남은 줄", isError: true, surface: .profile)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(.home)))
        #expect(store.personProfileCard?.notice == nil)
    }

    @Test("대화방 얼굴에서 연 카드 → [메시지 보내기] → [뒤로] — 대화방 · 콕 목록에서 연 방 표시가 되살아난다 · 그 사이 그룹이 바뀌면 홈(덧붙임 T-4)")
    func chatOriginBack() async throws {
        let store = profileStore("profile-chat-back")
        defer { stop(store) }
        await store.openGroupChatFromPoke(teamID: F.teamA)
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .chat && store.groupChat.returnsToPoke)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(store.personProfileCurrentGroupReturn)))
        store.personProfileSendMessage()
        #expect(store.isMessagePanelVisible && !store.isGroupPanelVisible)
        store.backFromMessagePanel()
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .chat && store.groupChat.returnsToPoke == true)
        // 그 사이 고른 그룹이 바뀌면 홈에 선다(되돌려 고르지 않는다).
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(store.personProfileCurrentGroupReturn)))
        store.personProfileSendMessage()
        store.currentTeamID = F.teamB
        store.backFromMessagePanel()
        #expect(!store.isGroupPanelVisible && !store.isMessagePanelVisible && store.currentTeamID == F.teamB)
        store.currentTeamID = F.teamA
        // 대화에서 그 사람을 차단하면(다른 길) 그룹 화면이 되살아나지 않는다.
        await store.openGroupChatFromPoke(teamID: F.teamA)
        #expect(store.openPersonProfile(userID: F.minji, at: .screen(store.personProfileCurrentGroupReturn)))
        store.personProfileSendMessage()
        store.openBlockConfirm(BlockReportTarget(peerID: F.minji, peerName: "민지"), surface: .message)
        store.confirmBlockFromSheet()
        #expect(!store.isGroupPanelVisible && !store.isMessagePanelVisible)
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

    /// 다르면 '크기' 또는 '다른 픽셀 수 · 상자 · 가장 큰 채널 차'를 말한다. `tolerance`: 채널당 이만큼까지는 같은 것으로 본다(0 = 바이트 동치).
    private func diffSummary(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, tolerance: Int = 0) -> String? {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else {
            return "크기 \(a.pixelsWide)x\(a.pixelsHigh) ≠ \(b.pixelsWide)x\(b.pixelsHigh)"
        }
        var count = 0, minX = Int.max, minY = Int.max, maxX = -1, maxY = -1, maxDelta = 0
        var pa = [Int](repeating: 0, count: 8), pb = [Int](repeating: 0, count: 8)
        for y in 0..<a.pixelsHigh {
            for x in 0..<a.pixelsWide {
                a.getPixel(&pa, atX: x, y: y)
                b.getPixel(&pb, atX: x, y: y)
                var delta = 0
                for c in 0..<min(a.samplesPerPixel, 8) { delta = max(delta, abs(pa[c] - pb[c])) }
                guard delta > tolerance else { continue }
                maxDelta = max(maxDelta, delta)
                count += 1; minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        return count == 0 ? nil : "\(count)px (\(minX),\(minY))-(\(maxX),\(maxY)) 최대 차 \(maxDelta)"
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
        // 이 시험만 쓰는 id — 앞 시험의 가짜 스토어가 남긴 캐릭터 받기가 두 그림 사이에 끼어들어 얼굴이 바뀌지 않게
        // (묶어 돌릴 때만 갈리던 까닭, 12-05).
        let rowUserID = "00000000-0000-0000-0000-0000000000e1"
        let plain = TeamMemberRow(name: "민지", userID: rowUserID, presence: .activeWorking, primaryDetail: "2시간 3분 · 이번 주 30시간",
                                  secondaryDetail: nil, meetsWeeklyGoal: true, goalFraction: 0.62)
        var tappable = plain
        tappable.onOpenProfile = {}
        // 채널당 2 까지는 같은 그림으로 본다 — 묶어 돌릴 때 ImageRenderer 가 서로 다른 두 뷰 나무를 굳힌 뒤에도 Δ≤2 디더링이 남는 일이 있다
        // (눈으로 같은 그림, 12-05 실측 · 메모 imagerenderer-first-two-renders-differ). 자리가 1pt 라도 밀리면 이 허용을 넘는다(아래 대조군).
        let tolerance = 2
        let plainA = try bitmap(row(plain)), plainB = try bitmap(row(tappable))
        let plainDiff = diffSummary(plainA, plainB, tolerance: tolerance)
        #expect(plainDiff == nil, "\(plainDiff ?? "")")
        // 대조군 — 1pt 밀린 줄은 허용을 넘어 '다름'으로 잡혀야 한다(같은 입력이면 영원히 초록인 비교를 막는다).
        #expect(diffSummary(plainA, try bitmap(row(plain.padding(.leading, 1).frame(width: 292, alignment: .leading))), tolerance: tolerance) != nil,
                "1pt 밀린 줄을 못 잡는 비교다")
        try save("row-plain", plainA)
        try save("row-tappable", plainB)
        // 내 줄(맥 0.4.5): 목표 막대까지 단추로 감싸도 그림은 그대로.
        let me = TeamMemberRow(name: "콕콕이", userID: "00000000-0000-0000-0000-0000000000e3", presence: .activeWorking,
                               primaryDetail: "1시간 · 이번 주 12시간", goalFraction: 0.3, isMe: true, onPickAvatar: { _ in })
        var meTappable = me
        meTappable.onOpenProfile = {}
        let meDiff = diffSummary(try bitmap(row(me)), try bitmap(row(meTappable)), tolerance: tolerance)
        #expect(meDiff == nil, "내 줄: \(meDiff ?? "")")
        let hidden = TeamMemberRow(name: "하늘", userID: "00000000-0000-0000-0000-0000000000e2", presence: .offWork, primaryDetail: GroupScreenCopy.hiddenWork,
                                   presenceLabelOverride: GroupScreenCopy.hiddenChip)
        var hiddenTappable = hidden
        hiddenTappable.onOpenProfile = {}
        #expect(diffSummary(try bitmap(row(hidden)), try bitmap(row(hiddenTappable)), tolerance: tolerance) == nil)

        let entry = PokeDirectoryEntry(userID: rowUserID, name: "민지", avatarURL: nil, isWorking: true, canReceiveMessage: true,
                                       center: "서울", statusMessage: "오늘은 디자인 마감", isFocused: false)
        func pokeRow(_ open: (() -> Void)?) -> some View {
            var view = PokeDirectoryRowView(entry: entry, cooldownRemaining: { 0 }, canPoke: true, ultraBalance: 3,
                                            center: entry.center, onPoke: {}, onUltra: {})
            view.onOpenProfile = open
            return view.frame(width: 292, height: PokeDirectoryRowView.rowHeight(for: entry)).background(CheckTheme.panel)
        }
        #expect(diffSummary(try bitmap(pokeRow(nil)), try bitmap(pokeRow({})), tolerance: tolerance) == nil)
    }

    // 셋째 판 decl-08(12-05 결정 구성 안에서 글만) — 없으면: '근무 중 · N분째' · '<그룹> 기준' 줄 · 둘째 줄 '3명 중'이 되살아나도 초록.
    @Test("셋째 판 decl-08 — 근무 줄 '근무 중'만 · '기준' 줄 없음(타일 말풍선) · 순위 '1위 · N명' · 어두운 · 밝은 같은 크기")
    func ux3Decl08Text() async throws {
        let store = profileStore("profile-ux3-decl08")
        defer { stop(store) }
        #expect(await open(store, F.minji, at: .screen(.home)))
        store.displayNow = PP.now.addingTimeInterval(600)
        let card = try #require(store.personProfileCard)
        let source = V0317ShopTests.stripped(try String(contentsOf: CheckCoreSourceLayout.macDirectory
            .appendingPathComponent("CheckPersonProfileCard.swift"), encoding: .utf8))
        #expect(!source.contains("Text(basis)"), "'<그룹> 기준' 줄이 카드에 남았다")
        #expect(source.contains(".checkTooltip(card.basisCaption ?? \"\")"), "기준 그룹 이름이 타일 말풍선으로 안 갔다")
        #expect(!source.contains("rankOf("), "순위 타일 둘째 줄('N명 중')이 남았다")
        var reps: [NSBitmapImageRep] = []
        for (name, scheme, appearance) in [("dark", ColorScheme.dark, NSAppearance.Name.darkAqua), ("light", .light, .aqua)] {
            var rep: NSBitmapImageRep?
            NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
                rep = CheckRenderSettle.bitmap(PersonProfileCardView(store: store, card: card, cap: 10_000, clipsInsteadOfScrolling: true)
                    .appUserAvatarCharacters(from: store).environment(\.colorScheme, scheme).fixedSize(), scale: 2)
            }
            let bitmap = try #require(rep)
            reps.append(bitmap)
            if let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"], !dir.isEmpty {
                try? bitmap.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("profile-card-decl08-\(name).png"))
            }
        }
        #expect(reps[0].pixelsWide == reps[1].pixelsWide && reps[0].pixelsHigh == reps[1].pixelsHigh)
        #expect(CGFloat(reps[0].pixelsHigh) / 2 <= PersonProfileLayout.maxCardHeight)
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

        // 카드 한 장의 **자연 높이**(상한을 풀고 잰다 — 상한 안에서 재면 넘쳐도 잘려서 늘 초록이다, 덧붙임 T-1) — 예산 380 안.
        let card = try #require(store.personProfileCard)
        let cardHeight = try pixelHeight(PersonProfileCardView(store: store, card: card, cap: 10_000, clipsInsteadOfScrolling: true)
            .appUserAvatarCharacters(from: store))
        #expect(cardHeight <= PersonProfileLayout.maxCardHeight, "카드 \(cardHeight)pt")
        // 가장 나쁜 경우(덧붙임 T-1): 두 줄 상태 메시지 + 칩 넷 + '<그룹> 기준' 줄 + 두 줄 알림.
        let worst = PersonProfileCardModel(
            userID: card.userID, anchor: card.anchor, name: "아주아주긴이름을가진사람입니다아주아주긴이름", avatarURL: nil,
            characterHint: card.characterHint, shape: .peer, role: .deputy, center: "서울", isFocused: true,
            statusMessage: "오늘은 디자인 마감이라 메시지 답이 늦어요. 급한 일은 전화 주세요. 내일 오전엔 회의가 있어요.",
            workState: .shown, showsRetryRow: false, basisCaption: PersonProfileCopy.basis("아주 긴 이름의 스터디 그룹"),
            rank: card.rank, rankLoading: false,
            sharedGroupNames: ["아주 긴 이름의 스터디 그룹", "코테 모임", "새벽 러너스", "주말 개발 모임"],
            poke: .ready, showsMessage: true, menu: card.menu,
            notice: ("콕 찌르기를 보내지 못했어요 · 잠시 후 다시 해 주세요. 계속 안 되면 앱을 다시 켜 주세요", true),
            confirmingUnblock: false, unblocking: false, isSending: false
        )
        let worstView = PersonProfileCardView(store: store, card: worst, cap: 10_000, clipsInsteadOfScrolling: true)
            .appUserAvatarCharacters(from: store)
        let worstHeight = try pixelHeight(worstView)
        try save("worst-case-natural", try bitmap(worstView))
        #expect(worstHeight <= PersonProfileLayout.maxCardHeight, "가장 나쁜 경우 카드 \(worstHeight)pt — 380 을 넘으면 스크롤로 밀린다")
        // 여기에 순위 실패 줄까지 겹치면 380 을 넘는다 — 그때는 카드가 늘지 않고 안쪽이 스크롤된다(상한 틀 · ViewThatFits).
        let failing = PersonProfileCardModel(
            userID: worst.userID, anchor: worst.anchor, name: worst.name, avatarURL: nil, characterHint: worst.characterHint,
            shape: .peer, role: worst.role, center: worst.center, isFocused: true, statusMessage: worst.statusMessage,
            workState: .shown, showsRetryRow: true, basisCaption: worst.basisCaption, rank: worst.rank, rankLoading: false,
            sharedGroupNames: worst.sharedGroupNames, poke: .ready, showsMessage: true, menu: worst.menu, notice: worst.notice,
            confirmingUnblock: false, unblocking: false, isSending: false
        )
        let cappedHeight = try pixelHeight(PersonProfileCardView(store: store, card: failing, clipsInsteadOfScrolling: true)
            .appUserAvatarCharacters(from: store))
        #expect(cappedHeight <= PersonProfileLayout.maxCardHeight, "넘치는 카드가 상한을 넘어 늘었다(\(cappedHeight)pt)")
        // 검토용 그림 — 근무 칸 '불러오는 중' · 받기 실패 · 값 + 실패 줄(덧붙임 M-3 · 세 기기 표준).
        func variant(_ state: PersonProfileWorkState, retry: Bool) -> PersonProfileCardModel {
            PersonProfileCardModel(
                userID: card.userID, anchor: card.anchor, name: card.name, avatarURL: nil, characterHint: card.characterHint,
                shape: card.shape, role: card.role, center: card.center, isFocused: card.isFocused, statusMessage: card.statusMessage,
                workState: state, showsRetryRow: retry, basisCaption: state == .shown ? card.basisCaption : nil, rank: card.rank,
                rankLoading: false, sharedGroupNames: card.sharedGroupNames, poke: card.poke, showsMessage: card.showsMessage,
                menu: card.menu, notice: nil, confirmingUnblock: false, unblocking: false, isSending: false
            )
        }
        for (name, model) in [("work-loading", variant(.loading, retry: false)), ("work-failed", variant(.failed, retry: false)),
                              ("work-retry-row", variant(.shown, retry: true))] {
            let view = PersonProfileCardView(store: store, card: model, cap: 10_000, clipsInsteadOfScrolling: true)
                .appUserAvatarCharacters(from: store)
            try save(name, try bitmap(view))
            #expect(try pixelHeight(view) <= PersonProfileLayout.maxCardHeight, "\(name) — 자연 높이")
        }

        // 차단 확인 시트도 카드 자리에서 잘리지 않는다.
        store.personProfileBlock()
        let sheetCard = try #require(store.personProfileCard)
        let sheetHeight = try pixelHeight(PersonProfileCardView(store: store, card: sheetCard, clipsInsteadOfScrolling: true,
                                                                rendersPlainTextEditor: true))
        #expect(sheetHeight <= PersonProfileLayout.maxCardHeight, "시트 카드 \(sheetHeight)pt")
        try save("home-card-block-sheet", try settled(CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)))
    }

    @Test("모양별 카드 그림(검토용 — CHECK_PROFILE_RENDER_DIR 이 있을 때만 파일) · 그림마다 모양 · 근무 칸을 단언한다(12-06 검토 S-4)")
    func shapesForReview() async throws {
        let outsider = "00000000-0000-0000-0000-0000000000c5"
        let paused = "00000000-0000-0000-0000-0000000000c6"
        let directory = PP.directory([
            PP.dirRow(F.minji, "민지", working: true, center: "seoul", status: "오늘은 디자인 마감", teams: [F.teamA, F.teamB]),
            PP.dirRow(PP.seojun, "서준", working: true, teams: [F.teamB]),
            PP.dirRow(F.junho, "준호", working: true, teams: [F.teamA]),
            PP.dirRow(F.seoyeon, "하은", teams: [F.teamA]),
            PP.dirRow(PP.stranger, "낯선이", teams: [F.teamA]),
        ])
        // 아잉 스터디 보드에 정지된 그룹원 한 사람을 더한다(서버는 정지된 남의 근무 칸을 싣지 않는다).
        let study = F.studyBoard(now: PP.now, myRole: "owner")
        let pausedRow = F.boardMember(paused, "쉼표", role: "member", visible: false)
            .replacingOccurrences(of: #""work":"#, with: #""suspended":true,"work":"#)
        #expect(study.hasSuffix("]}"))
        let boardA = String(study.dropLast(2)) + "," + pausedRow + "]}"
        let store = profileStore("profile-render-shapes", directory: directory,
                                 blocks: #"[{"user_id":"\#(PP.stranger)","display_name":"낯선이"}]"#, boardA: boardA)
        defer { stop(store) }
        let faults = PP.Faults()
        faults.fail("app_user_directory")
        let offline = profileStore("profile-render-unknown", faults: faults)
        defer { stop(offline) }
        typealias Case = (name: String, store: WorkTimerStore, id: String, seed: String?, shape: PersonProfileShape,
                          work: PersonProfileWorkState, line: PersonProfileWorkLine?)
        let cases: [Case] = [
            ("peer-poke", store, F.minji, nil, .peer, .shown, .working(seconds: 7_900)),
            ("other-group", store, PP.seojun, "서준", .peer, .shown, .working(seconds: 2_400)),
            ("resting", store, F.seoyeon, nil, .peer, .shown, .resting),
            ("stale", store, F.junho, nil, .peer, .shown, .stale),
            ("hidden", store, F.haneul, nil, .peer, .hidden, nil),
            ("me", store, F.me, nil, .me, .shown, nil),
            ("not-peer", store, outsider, "바깥사람", .notPeer, .hidden, nil),
            ("suspended", store, paused, nil, .suspended, .hidden, nil),
            ("blocked", store, PP.stranger, nil, .blocked, .hidden, nil),
            ("unknown", offline, outsider, "바깥사람", .unknown, .failed, nil),
        ]
        for item in cases {
            let target = item.store
            await reopenMenu(target)
            if !target.isPokePanelVisible { target.togglePokePanel() }
            #expect(await open(target, item.id, at: .screen(.poke), seed: PersonProfileSeed(name: item.seed)))
            if item.shape == .blocked { _ = await settle { target.blocksLoaded } }
            let card = try #require(target.personProfileCard, "\(item.name) — 카드가 없다")
            #expect(card.shape == item.shape, "\(item.name) — 그림 이름과 모양이 다르다(\(card.shape))")
            #expect(card.workState == item.work, "\(item.name) — 근무 칸(\(card.workState))")
            target.displayNow = PP.now.addingTimeInterval(600)
            if let line = item.line {
                #expect(target.personProfileWork(now: target.displayNow)?.line == line, "\(item.name) — 근무 줄")
            }
            let view = PersonProfileCardView(store: target, card: card, cap: 10_000, clipsInsteadOfScrolling: true)
                .appUserAvatarCharacters(from: target)
            #expect(try pixelHeight(view) <= PersonProfileLayout.maxCardHeight, "\(item.name) — 자연 높이")
            try save(item.name, try settled(CheckMenuView(store: target, previewClipsOverflowList: true, previewPlainTextEditors: true)))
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
        // 카드 화면은 관찰되는 초침(`displayNow`)을 한 곳도 읽지 않는다 — 읽으면 카드 전체가 매초 다시 그려진다(12-06 2차 검토 '작은 것':
        // cardBodyIgnoresClock 의 '잎이 시계를 따른다'는 늘 참이라 이 줄이 실제 지킴이다).
        #expect(!card.contains("displayNow"), "카드 화면이 초침을 직접 읽는다")
    }

    @Test("스토어 — closePokePanel 을 부르지 않는다(이미 뜬 메시지 소비) · 새 서버 함수 없음")
    func storeContracts() throws {
        let store = try Self.source("WorkTimerStorePersonProfile.swift")
        #expect(!store.contains("closePokePanel("))
        #expect(!store.contains("/rest/v1/"), "새 서버 경로")
        let rules = try Self.source("PersonProfileRules.swift")
        #expect(!rules.contains("WorkTimerStore"), "규칙 파일이 스토어를 안다")
    }

    @Test("화면 열쇠가 바뀌면 카드를 걷는 배선 — 팝업 루트의 .onChange(of: personProfileScreenKey) 가 reconcile 을 부른다(덧붙임 T-3)")
    func screenKeyWiring() throws {
        let menu = try Self.source("CheckMenuView.swift")
        let pattern = #"\.onChange\(of:\s*store\.personProfileScreenKey\)\s*\{[^}]*store\.reconcilePersonProfileWithScreen\(\)"#
        #expect(menu.range(of: pattern, options: .regularExpression) != nil, "화면 열쇠 배선이 빠졌다")
        let loop = try Self.source("WorkTimerStore.swift")
        #expect(loop.contains("refreshPersonProfileBasisIfDue()"), "다른 그룹 보드 다시 받기가 30초 루프에 없다")
    }

    @Test("다섯 입구의 누르는 자리가 카드를 연다 — 홈 줄 · 콕 목록 · 명단 · 대화방 얼굴 · 1:1 머리(탈퇴 상대 빼고) · 줄까지 단추가 넘어간다(주석을 걷고 본다, 12-06 검토 S-3)")
    func entryWiring() throws {
        /// `anchor` 가 나온 자리마다 뒤 `within` 글자 안에 `needles` 가 모두 있는 곳이 하나라도 있는가.
        func wired(_ text: String, after anchor: String, within: Int = 320, _ needles: [String]) -> Bool {
            var start = text.startIndex
            while let found = text.range(of: anchor, range: start..<text.endIndex) {
                let end = text.index(found.upperBound, offsetBy: within, limitedBy: text.endIndex) ?? text.endIndex
                let window = text[found.lowerBound..<end]
                if needles.allSatisfy({ window.contains($0) }) { return true }
                start = found.upperBound
            }
            return false
        }
        let menu = try Self.source("CheckMenuView.swift")
        #expect(wired(menu, after: "onOpenProfile: {", ["store.openPersonProfile(", "userID: member.id, at: .screen(.home)"]), "홈 줄")
        #expect(wired(menu, after: "onOpenProfile: { entry in", ["store.openPersonProfile(", "userID: entry.userID, at: .screen(.poke)"]), "콕 목록")
        // 홈 줄 잎(TeamMemberLiveRow)은 받은 단추를 세 갈래 줄 모두에 넘기고, 콕 목록은 줄마다 그 사람으로 묶는다.
        let liveRow = try #require(menu.range(of: "struct TeamMemberLiveRow"))
        let liveRowEnd = menu.range(of: "\nstruct ", range: liveRow.upperBound..<menu.endIndex)?.lowerBound ?? menu.endIndex
        #expect(menu[liveRow.lowerBound..<liveRowEnd].components(separatedBy: "onOpenProfile: onOpenProfile").count - 1 == 3,
                "홈 줄 잎이 단추를 줄까지 넘기지 않는 갈래가 있다")
        #expect(menu.contains("onOpenProfile: onOpenProfile.map { open in { open(entry) } }"), "콕 목록 줄")
        #expect(wired(menu, after: "if let onOpenProfile {", within: 80, ["Button(action: onOpenProfile)"]), "콕 목록 줄의 얼굴 · 이름 단추")
        let components = try Self.source("CheckComponents.swift")
        #expect(wired(components, after: "if let onOpenProfile {", within: 80, ["Button(action: onOpenProfile)"]), "홈 줄(내 줄)의 이름 단추")
        // 홈 줄 — 남의 줄은 얼굴 · 이름 · 목표 막대까지 한 단추 안이다(12-06 2차 검토 꼭-1: 얼굴이 단추 밖이라 얼굴을 눌러도 안 떴다).
        let memberRow = try #require(components.range(of: "struct TeamMemberRow"))
        let memberRowEnd = components.range(of: "\nstruct ", range: memberRow.upperBound..<components.endIndex)?.lowerBound ?? components.endIndex
        let memberRowText = components[memberRow.lowerBound..<memberRowEnd]
        let otherBranch = try #require(memberRowText.range(of: "if let onOpenProfile, !isMe {"), "홈 줄에 '남의 줄은 줄 전체가 단추' 갈래가 없다")
        let otherButton = try #require(memberRowText.range(of: "Button(action: onOpenProfile) {", range: otherBranch.upperBound..<memberRowText.endIndex))
        let otherStyle = try #require(memberRowText.range(of: ".buttonStyle(.plain)", range: otherButton.upperBound..<memberRowText.endIndex))
        let otherLabel = memberRowText[otherButton.upperBound..<otherStyle.lowerBound]
        #expect(otherLabel.contains("avatar") && otherLabel.contains("detailColumn") && otherLabel.contains("goalBarRow"),
                "홈 줄 — 남의 얼굴 · 이름 · 목표 막대 가운데 단추 밖에 있는 것이 있다(얼굴을 눌러도 카드가 안 뜬다)")
        #expect(otherLabel.contains(".frame(maxWidth: .infinity, maxHeight: .infinity"), "홈 줄 — 남의 줄 단추가 58pt 줄 틀을 다 채우지 않는다(위아래 띠가 안 눌린다)")
        // 내 줄 — 얼굴만 단추 밖, 목표 막대도 단추(맥 0.4.5 — 3차 검토).
        let mine = try #require(memberRowText.range(of: "if let onOpenProfile, goalFraction != nil {", range: otherStyle.upperBound..<memberRowText.endIndex),
                                "홈 줄 — 내 줄 목표 막대가 단추 밖이다")
        #expect(memberRowText[mine.upperBound...].prefix(260).contains("Button(action: onOpenProfile) {\n                        goalBarRow"),
                "홈 줄 — 내 줄 목표 막대 단추가 막대를 감싸지 않는다")
        let group = try Self.source("CheckGroupScreens.swift")
        #expect(wired(group, after: "Button {", ["store.openPersonProfile(", "userID: member.userId, at: .screen(store.personProfileCurrentGroupReturn)"]), "명단")
        let chat = try Self.source("CheckGroupChatView.swift")
        #expect(chat.contains("onOpenProfile: Self.profileAction(store: store, message: message)"), "대화방 줄에 얼굴 단추를 안 넘긴다")
        #expect(wired(chat, after: "static func profileAction(", within: 600,
                      ["store.openPersonProfile(userID: from.userId, at: .screen(store.personProfileCurrentGroupReturn)"]), "대화방 얼굴")
        #expect(wired(chat, after: "if let onOpenProfile {", within: 80, ["Button(action: onOpenProfile)"]), "대화방 얼굴 단추")
        let message = try Self.source("CheckMessageView.swift")
        #expect(wired(message, after: "store.messagePeerReadOnlyBlock(peer) != .peerDeleted {", within: 260,
                      ["store.openPersonProfile(", "userID: peer, at: .messageHeader(peerID: peer)"]), "1:1 머리(탈퇴 상대는 단추가 아니다)")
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

/// `withObservationTracking` 의 onChange 가 몇 번 불렸는가(onChange 는 Sendable 닫힘이라 자물쇠로 센다).
private final class ObservationHits: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func hit() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}
