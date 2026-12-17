import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · F11〕 대결 판 · 대기방 상대 신고 · 차단 입구(결재 #d_JuwU2uJAZ86e). 정본은 안드로이드 판 10 WP-05.
///  · 판정: 로봇 판 · 나 · 빈 id 는 메뉴 없음, id 는 소문자로(서버 uuid 글자).
///  · 보내기: `report_target(p_kind duel_match|duel_room, p_target_user, p_ref)` — 그룹은 싣지 않는다.
///  · 자리: 체스 · 뒤집기 · 테트리스 · 길건너 · 알까기 판 화면 오른쪽 위 ⋯ + 대기방 줄 ⋯ · 게임 탭이 스토어를 환경으로 단다.
private enum DrFx {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let me = "a1111111-2222-4333-8444-000000000001"  // PushHarness.userID

    static func code(_ relative: String) throws -> String {
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                guard let range = line.range(of: "//") else { return String(line) }
                return String(line[..<range.lowerBound])
            }
            .joined(separator: "\n")
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }
}

@MainActor
@Suite struct V1025DuelReportTests {
    // MARK: 판정(순수)

    @Test("판 상대: 사람 판이면 대상(id · 판 id 소문자) · 로봇 판 · 나(대소문자 무시) · 빈 id 면 메뉴 없음 · 판 id 를 모르면 사람만")
    func matchTarget() {
        #expect(GamesDuelSafetyRules.matchTarget(peerID: " B2222222-AAAA-4BBB-8CCC-000000000002 ", myID: DrFx.me, isRobot: false,
                                                 matchID: "M-ABC")
                == .duelMatch(userID: "b2222222-aaaa-4bbb-8ccc-000000000002", matchID: "m-abc"))
        #expect(GamesDuelSafetyRules.matchTarget(peerID: "u-dana", myID: DrFx.me, isRobot: true, matchID: "m1") == nil, "로봇 판에 신고 메뉴가 섰다")
        #expect(GamesDuelSafetyRules.matchTarget(peerID: DrFx.me.uppercased(), myID: DrFx.me, isRobot: false, matchID: "m1") == nil,
                "나를 신고하는 메뉴가 섰다")
        #expect(GamesDuelSafetyRules.matchTarget(peerID: DrFx.me, myID: DrFx.me.uppercased(), isRobot: false, matchID: "m1") == nil,
                "세션 id 가 대문자로 오면 나를 신고하는 메뉴가 섰다")
        #expect(GamesDuelSafetyRules.matchTarget(peerID: "  ", myID: DrFx.me, isRobot: false, matchID: "m1") == nil)
        #expect(GamesDuelSafetyRules.matchTarget(peerID: nil, myID: nil, isRobot: false, matchID: "m1") == nil)
        #expect(GamesDuelSafetyRules.matchTarget(peerID: "u-dana", myID: nil, isRobot: false, matchID: " ")
                == .duelMatch(userID: "u-dana", matchID: nil))
    }

    @Test("대기방 방장: 남의 방이면 대상(방 id 소문자) · 내 방 · 빈 id 면 없음 · 사람 id 는 대결 대상에서만 나온다")
    func roomTarget() {
        #expect(GamesDuelSafetyRules.roomTarget(hostID: "U-Host", myID: DrFx.me, roomID: "R-1") == .duelRoom(userID: "u-host", roomID: "r-1"))
        #expect(GamesDuelSafetyRules.roomTarget(hostID: DrFx.me, myID: DrFx.me, roomID: "r-1") == nil, "내 방에 신고 메뉴가 섰다")
        #expect(GamesDuelSafetyRules.roomTarget(hostID: "", myID: DrFx.me, roomID: "r-1") == nil)
        #expect(GroupReportTarget.duelRoom(userID: "u-host", roomID: nil).duelPeerID == "u-host")
        #expect(GroupReportTarget.duelMatch(userID: "u-dana", matchID: "m").duelPeerID == "u-dana")
        #expect(GroupReportTarget.profile(userID: "u-dana").duelPeerID == nil, "사람 신고를 대결 메뉴 대상으로 읽었다")
        #expect(GamesDuelSafetyRules.isOpen(canReport: true, hasMessages: true))
        #expect(!GamesDuelSafetyRules.isOpen(canReport: false, hasMessages: true), "신고 문이 닫혔는데 메뉴가 섰다")
        #expect(!GamesDuelSafetyRules.isOpen(canReport: true, hasMessages: false))
    }

    // MARK: 보내기(로그인된 앱 모델 + 가짜 RPC)

    @Test("보내기: 판 신고는 kind duel_match + 상대 + 판 id · 대기방은 duel_room + 방장 + 방 id · 그룹은 싣지 않는다 · 서버 거절이면 보낸 것으로 치지 않는다")
    func sendsDuelKinds() async throws {
        let harness = PushHarness(label: "duelrep")
        await harness.launchSignedIn()
        defer { harness.tearDown() }
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
            $0["report_target"] = .json(#"{"status":"ok","report_id":"rep-1"}"#)
        }
        sync.apply(DrFx.decode(AppBootstrap.self, V1020GroupsSyncTests.groupBoot))
        #expect(await baseWaitUntil { groups.canReport }, "그룹 부트 뒤에도 신고 문이 닫혀 있다")

        func lastReport() -> String? {
            baseRequests(host: harness.host).filter { $0.rpcName == "report_target" }.last?.bodyText
        }

        #expect(await groups.report(.duelMatch(userID: "u-dana", matchID: "m-7"), reason: .harassment, detail: nil))
        let match = try #require(lastReport())
        #expect(match.contains("\"p_kind\":\"duel_match\"") && match.contains("\"p_target_user\":\"u-dana\"")
                && match.contains("\"p_ref\":\"m-7\"") && match.contains("\"p_reason\":\"harassment\""), "\(match)")
        #expect(!match.contains("p_team_id"), "대결 신고에 그룹을 실었다")

        #expect(await groups.report(.duelRoom(userID: "u-host", roomID: "r-9"), reason: .other, detail: "욕설 방 이름"))
        let room = try #require(lastReport())
        #expect(room.contains("\"p_kind\":\"duel_room\"") && room.contains("\"p_target_user\":\"u-host\"") && room.contains("\"p_ref\":\"r-9\""),
                "\(room)")
        #expect(room.contains("p_detail"), "기타 사유 글을 빠뜨렸다")

        #expect(await groups.report(.duelMatch(userID: "u-dana", matchID: nil), reason: .spam, detail: nil))
        let noRef = try #require(lastReport())
        #expect(noRef.contains("\"p_kind\":\"duel_match\"") && !noRef.contains("p_ref"), "판 id 를 모르는데 p_ref 를 지어냈다: \(noRef)")

        harness.rpc.mutate { $0["report_target"] = .json(#"{"status":"invalid"}"#) }
        #expect(!(await groups.report(.duelMatch(userID: "u-gone", matchID: "m-8"), reason: .spam, detail: nil)),
                "서버가 받지 않은 신고를 보낸 것으로 쳤다 — [신고하고 차단]의 차단이 먼저 나간다")
    }

    // MARK: 자리(소스 계약 — 뷰는 맥 스위트가 그리지 못한다)

    @Test("자리: 다섯 판 화면이 상대로 ⋯ 를 단다(체스 · 뒤집기는 로봇 판 판정을 넘긴다) · 대기방 줄 · 게임 탭 환경 · 메뉴가 신고 시트와 차단 확인을 쓴다")
    func wiring() throws {
        let chess = try DrFx.code("Sources/CheckMobileKit/Games/GamesChessMatch.swift")
        #expect(chess.contains("duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: match.opponent.id, myID: nil, isRobot: chrome.isRobotMatch, matchID: match.id)"))
        let reversi = try DrFx.code("Sources/CheckMobileKit/Games/GamesReversiMatch.swift")
        #expect(reversi.contains("duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: match.opponent.id, myID: nil, isRobot: match.isAI, matchID: match.id)"))
        let tetris = try DrFx.code("Sources/CheckMobileKit/Games/GamesTetrisDuelMatch.swift")
        #expect(tetris.contains("duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: match.opponent.id"))
        let crossy = try DrFx.code("Sources/CheckMobileKit/Games/GamesCrossyDuelMatch.swift")
        #expect(crossy.contains("duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: store.crossyDuel.match?.opponent.id"))
        let alkkagi = try DrFx.code("Sources/CheckMobileKit/Games/GamesAlkkagiMatch.swift")
        #expect(alkkagi.contains("duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: opponent.id, myID: nil, isRobot: false, matchID: state.id)"))
        let rooms = try DrFx.code("Sources/CheckMobileKit/Games/GamesDuelRooms.swift")
        #expect(rooms.contains("GamesDuelSafetyMenu(target: GamesDuelSafetyRules.roomTarget(hostID: room.host?.userID"))
        let tab = try DrFx.code("Sources/CheckMobileKit/Games/GamesTab.swift")
        #expect(tab.contains(".environment(\\.duelSafetyLinks, store.context.links)"), "게임 탭이 스토어를 환경에 달지 않았다 — 메뉴가 영영 안 선다")
        let menu = try DrFx.code("Sources/CheckMobileKit/Games/GamesDuelSafety.swift")
        #expect(menu.contains("GroupReportSheet(groups: groups, target: target"))
        #expect(menu.contains("if mode == .reportAndBlock { messages.blockPeer(peerID) }"), "[신고하고 차단]이 신고가 받아진 뒤 차단하지 않는다")
        #expect(menu.contains("MessagesBlockConfirmSheet(peerName: peerName"), "[차단]이 확인 없이 나간다")
        #expect(menu.contains("GamesDuelSafetyRules.isOpen(canReport: groups.canReport"), "신고 문이 닫혀도 메뉴가 선다")
        let sync = try DrFx.code("Sources/CheckMobileKit/Groups/GroupsSync.swift")
        #expect(sync.contains("kind: .duelMatch") && sync.contains("kind: .duelRoom"))
    }
}
