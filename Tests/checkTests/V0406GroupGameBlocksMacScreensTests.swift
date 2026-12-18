import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL v2 맥 화면〕 그룹장이 고른 게임을 "막은 그룹 사람끼리만" 못 하게(대표 #d_7cormrLxxfAD · #d_HrSigZXx2cNw · 12-11).
// 정본: `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6(계약 v2) — 판정은 서버(쌍), 앱은 로비 `game_blocked`(보는 사람 기준)와 거절 글만.
//  A 로비 — 못 하는 사람(`game_blocked`) 맨 뒤 · '이 게임 못 함' · 신청 꺼짐 · 내 그룹이 막았어도 다른 사람에게는 신청이 켜진다(v1 '내가 막힘' 없앰).
//  B 일일 미션 — v2 는 잠그지 않는다: 자물쇠 · 까닭 없음 · 채운 줄은 [받기] · 모두 받기에 셈.
//  C 그룹 설정 '막은 게임' — 문(스위치 ∧ 칸) · 그룹장 · 부그룹장만 고름 · 운영자 관리 그룹 · 그룹원은 읽기만 · 함께 하는 게임 열둘 · 모두 막기 ·
//    같은 값이면 안 부름 · 보내는 값(차례) · 됨 · invalid 글 · 꺼짐이면 요청 0 · 안내 글 둘.
//  D 들기 전 한 줄(미리보기 · 공개 목록 · 보낸 요청) · [그룹] 순위 · 알까기 연습은 가리지 않는다.
//  E 1:1 문 · 혼자 게임 · 판 표는 잠그지 않는다 · 열 스토어 고리는 그룹 이름 까닭만 붙인다.

private enum GGS {
    static let me = GroupScreensFixture.me
    static let teamA = "11111111-1111-4111-8111-111111111111"
    static let teamB = "22222222-2222-4222-8222-222222222222"

    static func bootstrap(gameBlocks: Bool) -> AppBootstrap {
        GroupScreensFixture.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":false,"team_game_blocks":\#(gameBlocks)},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    /// 그룹 줄 하나(`game_blocks` 는 켜짐일 때만 서버가 싣는다 — nil 이면 칸 없음).
    static func row(_ id: String, _ name: String, role: String, admin: Bool = false, blocks: [String]?) -> String {
        var json = GroupScreensFixture.row(id, name, role: role, admin: admin)
        if let blocks {
            let list = blocks.map { "\"\($0)\"" }.joined(separator: ",")
            json = String(json.dropLast()) + #","game_blocks":[\#(list)]}"#
        }
        return json
    }

    static func mine(_ rows: [String], requestsOut: String = "[]") -> String {
        #"{"status":"ok","mode":"group","teams":[\#(rows.joined(separator: ","))],"requests_out":\#(requestsOut)}"#
    }
}

@MainActor
private func ggsStore(_ label: String, gameBlocks: Bool = true, role: String = "owner", admin: Bool = false,
                      blocks: [String]? = ["gomoku"], function: String = #function,
                      handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> (WorkTimerStore, String) {
    let host = "ggs-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    let store = groupScreenStore(host, bootstrap: GGS.bootstrap(gameBlocks: gameBlocks), function: function, handler: handler)
    groupScreenSeed(store, mine: GGS.mine([GGS.row(GGS.teamA, "소마", role: role, admin: admin, blocks: blocks)]))
    groupScreenStopLoops(store)
    return (store, host)
}

private func ggsMission(_ game: String, achieved: Bool, claimed: Bool = false) -> DailyMissionStatus.Mission {
    DailyMissionStatus.Mission(game: game, row: AchievementStatus.Mission(
        key: DailyMissionStatus.key(game: game), title: "\(game) 한 판", reward: 5, target: 1,
        progress: achieved ? 1 : 0, achieved: achieved, claimed: claimed))
}

/// 주석을 걷은 소스(주석 속 옛 이름이 '없다' 검사를 속이지 않게 — 메모리 source-contract-tests-need-comment-stripping).
private func ggsCode(_ name: String) throws -> String {
    try ggsSource(name).split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
        if let range = line.range(of: "//") { return line[..<range.lowerBound] }
        return line
    }.joined(separator: "\n")
}

private func ggsSource(_ name: String) throws -> String {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/check/\(name)")
    return try String(contentsOf: url, encoding: .utf8)
}

@MainActor
@Suite("V0406GroupGameBlocksMacScreens", .serialized)
struct V0406GroupGameBlocksMacScreensTests {
    // MARK: A 로비

    @Test func 로비_못_하는_사람은_맨_뒤_이_게임_못_함_신청_꺼짐() {
        let blocked = GomokuUser(id: "u-b", displayName: "막힌사람", avatarURL: nil, characterID: nil,
                                 isWorking: true, isCapable: true, inMatch: false, gameBlocked: true)
        let free = GomokuUser(id: "u-f", displayName: "열린사람", avatarURL: nil, characterID: nil,
                              isWorking: false, isCapable: false, inMatch: false)
        #expect(GomokuText.status(for: blocked) == GameBlockText.lobbyUserBlocked)
        let gomoku = GomokuStore()
        #expect(!GomokuChallengeGate.isEnabled(user: blocked, store: gomoku), "못 하는 사람에게 [도전]이 켜졌다")
        let open = GomokuUser(id: "u-o", displayName: "열림", avatarURL: nil, characterID: nil,
                              isWorking: true, isCapable: true, inMatch: false)
        #expect(GomokuChallengeGate.isEnabled(user: open, store: gomoku))
        // 〔v2〕 내 그룹이 오목을 막았어도 서버가 '함께 할 수 있다'고 한 사람(다른 그룹 · 그룹 밖)에게는 [도전]이 켜진다.
        gomoku.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.gomoku])])
        })
        #expect(GomokuChallengeGate.isEnabled(user: open, store: gomoku), "내 그룹이 막았다고 그룹 밖 사람에게도 [도전]을 껐다(v1 잠금이 남음)")
        #expect(!GomokuChallengeGate.isEnabled(user: blocked, store: gomoku))
        _ = free

        let reversiBlocked = ReversiUser(id: "r-b", displayName: "막힘", isWorking: true, gameBlocked: true)
        let reversiOpen = ReversiUser(id: "r-o", displayName: "열림")
        #expect(!ReversiChallengeGate.isOpen(reversiBlocked))
        #expect(ReversiChallengeGate.isOpen(reversiOpen))
        #expect(ReversiOpponentSection.rank(reversiBlocked) > ReversiOpponentSection.rank(ReversiUser(id: "x", displayName: "옛판", isCapable: false)),
                "못 하는 사람이 맨 뒤가 아니다")
        // 0.4.7 대기창 — 같이 못 하는 사람 줄의 상태 글은 '이 게임 못 함'(인계 §6), 단추 글은 그 게임 글 그대로('도전').
        #expect(ReversiText.status(for: reversiBlocked) == GameBlockText.lobbyUserBlocked)
        // 1:1 길건너도 같다 — 못 함이 옛 앱 · 대결 중보다 앞선다(0.4.6 상태 글 순서 그대로), 단추 글은 '신청' 그대로.
        let crossyBlocked = CrossyDuelUser(id: "c-b", displayName: "막힘", isWorking: true, isCapable: false, inMatch: true, gameBlocked: true)
        #expect(CrossyDuelText.status(for: crossyBlocked) == GameBlockText.lobbyUserBlocked)
        #expect(!crossyBlocked.canBeChallenged)

        let alkkagi = AlkkagiLobbyUser(id: "a-b", displayName: "막힘", isWorking: true, isGameBlocked: true)
        #expect(AlkkagiOpponentRow.statusLine(alkkagi) == GameBlockText.lobbyUserBlocked)
        let alkkagiStore = AlkkagiOnlineStore()
        alkkagiStore.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.alkkagi])])
        })
        #expect(AlkkagiLobbyColumnGate.canChallenge(AlkkagiLobbyUser(id: "a-o", displayName: "열림"), store: alkkagiStore),
                "내 그룹이 알까기를 막았다고 그룹 밖 사람에게도 [도전]을 껐다")
        #expect(!AlkkagiLobbyColumnGate.canChallenge(alkkagi, store: alkkagiStore))
    }

    @Test func 열_로비_배선_소스계약() throws {
        // 줄 흐림 0.55 · '이 게임 못 함' · 신청 판정에 막힘(사람 · 나)을 넣는 배선이 로비마다 있다.
        let lobbies: [(file: String, must: [String])] = [
            // 0.4.7 — 오목 줄은 공용 대기창 줄(`DuelLobbyRow(dimmed:)` — 흐림 0.55 는 그 줄이 쥔다) · 풀이 한 줄은 공용 글.
            ("GomokuPanel.swift", ["if user.gameBlocked { return 4 }", "&& !user.gameBlocked",
                                   "dimmed: user.gameBlocked", "DuelLobbyText.blockedLegend"]),
            // 0.4.7 대기창(인계 §6): '이 게임 못 함' 은 상태 글 자리 · 단추 글은 '도전' 그대로 꺼짐 · 줄 흐림 · 목록 아래 풀이 줄.
            ("ChessPanel.swift", ["if user.gameBlocked { return 4 }", "!isBusy && !user.gameBlocked",
                                  "if user.gameBlocked { return .muted(DuelLobbyText.blockedStatus) }",
                                  "dimmed: user.gameBlocked", "DuelLobbyText.blockedLegend"]),
            // 0.4.7 — 뒤집기 줄도 공용 대기창 줄(`DuelLobbyRow(dimmed:)`) · 풀이 한 줄은 공용 글(0.4.6 뒤집기 글 그대로).
            ("ReversiPanelLobby.swift", ["if user.gameBlocked { return 4 }", "&& !user.gameBlocked",
                                         "dimmed: user.gameBlocked", "DuelLobbyText.blockedLegend"]),
            // 0.4.7 — 테트리스 줄도 공용 대기창 줄 · 상태 글 자리 흐린 '이 게임 못 함' · 줄 흐림 · 풀이 줄.
            ("TetrisDuelPanel.swift", ["user.canBeChallenged && !store.isBusy", "if user.gameBlocked { return .muted(DuelLobbyText.blockedStatus) }",
                                       "dimmed: user.gameBlocked", "DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)"]),
            // 0.4.7 — 길건너 줄도 공용 대기창 줄(`DuelLobbyRow(dimmed:)`) · 상태 글은 `CrossyDuelText.status`(못 함이 맨 앞) · 풀이 한 줄은 공용 글.
            ("CrossyDuelPanelLobby.swift", ["user.canBeChallenged && !store.isBusy", "CrossyDuelText.status(for: user)",
                                            "dimmed: user.gameBlocked", "DuelLobbyText.blockedLegend"]),
            // 0.4.7 대기창(인계 §6): 알까기도 체스와 같은 자리 — 상태 글 자리 흐린 '이 게임 못 함' · 줄 흐림(`dimmed`) · 풀이 줄.
            ("AlkkagiPanelLobby.swift", ["user.canBeChallenged && !store.isBusy", "if user.isGameBlocked { return .muted(text) }",
                                         "dimmed: user.isGameBlocked", "DuelLobbyText.blockedLegend"]),
            ("RummyPanelLobby.swift", ["$0.gameBlocked != true", "users.filter { $0.capable != false && $0.gameBlocked == true }",
                                       "&& user.gameBlocked != true",
                                       "if user.gameBlocked == true, user.capable != false { return .muted(DuelLobbyText.blockedStatus) }",
                                       "dimmed: dimmed || (user.gameBlocked == true && user.capable != false)",
                                       "DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)"]),
            ("MahjongPanelLobby.swift", ["private var blocked: Bool { user.gameBlocked == true }", "|| blocked }",
                                        "if user.gameBlocked == true { return .muted(DuelLobbyText.blockedStatus) }",
                                        "dimmed: membership == nil && (blocked || short)",
                                        "DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)"]),
            // 〔새 로비 12-11 #d_SsvLtxgNl7Wz · 0.4.7 대기창 부품〕 줄 부제는 코어 한 표(`YutTugLobbyText` — 막힘이 맨 앞) · 흐림은 줄 부품(dimmed → 0.55).
            ("TugPanel.swift", ["person.canBeChallenged", "YutTugLobbyText.tugUserStatus(person)", "dimmed: person.gameBlocked == true"]),
            ("YutPanel.swift", ["user.canBeInvited", "YutTugLobbyText.yutUserStatus(user)", "dimmed: user.gameBlocked == true"]),
        ]
        for lobby in lobbies {
            let text = try ggsSource(lobby.file)
            for needle in lobby.must {
                #expect(text.contains(needle), "\(lobby.file) 에 GGL 로비 배선이 없다: \(needle)")
            }
            // 〔v2〕 '내 그룹이 막았으니 나는 아무와도 못 한다'(v1 내 막힘)는 로비 어디에도 없다.
            let code = try ggsCode(lobby.file)
            for gone in ["localBlock(", "myLocked", "myLock"] {
                #expect(!code.contains(gone), "\(lobby.file) 에 v1 '내 막힘' 잠금이 남았다: \(gone)")
            }
        }
        #expect(MiniGameLockBadge.lockedOpacity == 0.55)
        #expect(try ggsSource("DuelLobbyKit.swift").contains(".opacity(dimmed ? MiniGameLockBadge.lockedOpacity : 1)"),
                "공용 대기창 줄의 흐림이 0.55 잣대를 안 쓴다")
        // 줄다리기 · 윷놀이 줄 부제 — 못 하는 사람은 다른 상태(대결 중 · 근무 중)보다 '이 게임 못 함'이 먼저.
        var tugPerson = TugUserRow(id: "a", isWorking: true, inMatch: true, capable: true)
        tugPerson.gameBlocked = true
        var yutPerson = YutPerson(userId: "a", displayName: "가", isWorking: true, inMatch: true, capable: true)
        yutPerson.gameBlocked = true
        #expect(YutTugLobbyText.tugUserStatus(tugPerson) == GameBlockText.lobbyUserBlocked)
        #expect(YutTugLobbyText.yutUserStatus(yutPerson) == GameBlockText.lobbyUserBlocked)
    }

    // MARK: B 일일 미션

    @Test func 일일_미션은_v2_에서_잠그지_않는다_채운_줄은_받기() throws {
        let (store, _) = ggsStore("mission", blocks: [GameBlockKey.all])
        let gomoku = ggsMission("gomoku", achieved: true)
        let chess = ggsMission("chess", achieved: true)
        let claimed = ggsMission("tetris", achieved: true, claimed: true)
        #expect(gomoku.isClaimable && chess.isClaimable && !claimed.isClaimable, "그룹이 모두 막아도 미션은 받는다(대표 #d_HrSigZXx2cNw)")
        #expect(MissionClaimAllOffer.daily([gomoku, chess])?.count == 2)
        _ = store

        let menu = try ggsCode("CheckMenuView.swift")
        #expect(menu.contains("(dailyMissions ?? []).filter(\\.isClaimable).count"), "일일 머리 수 줄이 바뀌었다")
        #expect(!menu.contains("dailyLockReason") && !menu.contains("dailyMissionLockReason"), "미션 줄에 v1 자물쇠가 남았다")
        let rows = try ggsCode("CheckAchievementRows.swift")
        #expect(!rows.contains("\"lock.fill\"") && !rows.contains("lockReason"), "미션 줄에 자물쇠가 남았다")
        let achievements = try ggsCode("WorkTimerStoreAchievements.swift")
        #expect(achievements.contains("daily.mission(key)?.isClaimable == true"))
    }

    // MARK: C 그룹 설정 '막은 게임'

    @Test func 설정_칸_문과_고를_수_있는_사람() {
        let (owner, _) = ggsStore("owner", role: "owner")
        #expect(owner.showsSelectedGroupGameBlocks && owner.canEditSelectedGroupGameBlocks, "그룹장")
        let (deputy, _) = ggsStore("deputy", role: "deputy")
        #expect(deputy.showsSelectedGroupGameBlocks && deputy.canEditSelectedGroupGameBlocks, "부그룹장")
        let (member, _) = ggsStore("member", role: "member")
        #expect(member.showsSelectedGroupGameBlocks && !member.canEditSelectedGroupGameBlocks, "그룹원은 읽기만")
        let (soma, _) = ggsStore("soma", role: "owner", admin: true)
        #expect(soma.showsSelectedGroupGameBlocks && !soma.canEditSelectedGroupGameBlocks, "운영자 관리 그룹은 읽기만")
        let (off, _) = ggsStore("off", gameBlocks: false)
        #expect(!off.showsSelectedGroupGameBlocks && !off.canEditSelectedGroupGameBlocks, "꺼짐인데 칸이 섰다")
        let (noField, _) = ggsStore("nofield", blocks: nil)
        #expect(!noField.showsSelectedGroupGameBlocks, "칸이 안 왔는데 섰다")
        #expect(owner.selectedGroupSavedGameBlocks == ["gomoku"])
        #expect(GameBlockText.settingsSummary(["gomoku", "chess"]) == "오목 · 체스")
    }

    @Test func 설정_고르기_모두_막기와_낱개() {
        let (store, _) = ggsStore("toggle", blocks: [])
        #expect(!store.canSaveSelectedGroupGameBlocks, "같은 값인데 저장이 켜졌다")
        store.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        store.toggleSelectedGroupGameBlock(GameBlockKey.tetris)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.tetris, GameBlockKey.chess], "차례가 아니다")
        #expect(store.canSaveSelectedGroupGameBlocks)
        store.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.tetris])
        store.toggleSelectedGroupGameBlock("flappy")
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.tetris], "혼자뿐인 게임(v2 에서 뺌)이 골라졌다")
        store.toggleSelectedGroupGameBlocksAll()
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.all])
        store.toggleSelectedGroupGameBlock(GameBlockKey.tetris)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.all], "모두 막기인데 낱개가 바뀌었다")
        store.toggleSelectedGroupGameBlocksAll()
        #expect(store.selectedGroupGameBlocksShown == [])
        #expect(!store.canSaveSelectedGroupGameBlocks, "저장된 값([])으로 돌아왔는데 저장이 켜졌다")

        // '모두 막기'로 저장된 뒤 흐린 낱개 줄을 눌러도 아무 일이 없다 — 고르는 중 값이 생기거나 '저장했어요' 한 줄이 지워지지 않는다
        // (정규화가 ["all", x] 를 ["all"] 로 접어 보이는 값은 같아도, 막는 줄이 없으면 칸 아래 글이 말없이 사라진다 — 망가뜨리기 C4).
        let (allSaved, _) = ggsStore("toggle-all-saved", blocks: [GameBlockKey.all])
        allSaved.groupState.gameBlocksNotice = GameBlockText.saved
        allSaved.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        #expect(allSaved.groupState.gameBlocksDraft == nil, "모두 막기인데 낱개 줄이 고르는 중 값을 만들었다")
        #expect(allSaved.groupState.gameBlocksNotice == GameBlockText.saved, "모두 막기인데 낱개 줄이 '저장했어요' 글을 지웠다")
        #expect(allSaved.selectedGroupGameBlocksShown == [GameBlockKey.all] && !allSaved.canSaveSelectedGroupGameBlocks)

        let (member, _) = ggsStore("toggle-member", role: "member", blocks: [])
        member.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        member.toggleSelectedGroupGameBlocksAll()
        #expect(member.selectedGroupGameBlocksShown == [] && member.groupState.gameBlocksDraft == nil, "그룹원이 고를 수 있었다")
    }

    @Test func 설정_저장은_한_번_보내고_됨_글을_세우며_같은_값이면_안_부른다() async {
        let (store, host) = ggsStore("save", blocks: ["gomoku"]) { call, _ in
            switch call.rpc {
            case "team_update": return .init(body: #"{"status":"ok","team":{"team_id":"\#(GGS.teamA)","game_blocks":["chess","gomoku"]}}"#)
            case "team_mine": return .init(body: GGS.mine([GGS.row(GGS.teamA, "소마", role: "owner", blocks: ["gomoku", "chess"])]))
            default: return nil
            }
        }
        #expect(await store.saveSelectedGroupGameBlocks() == nil, "같은 값인데 불렀다")
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("team_update"))
        store.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        let result = await store.saveSelectedGroupGameBlocks()
        #expect(result == .done)
        let updates = GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "team_update" }
        #expect(updates.count == 1)
        let patch = updates.first?.json["p_patch"] as? [String: Any]
        #expect(patch?["game_blocks"] as? [String] == ["gomoku", "chess"], "§2 차례로 보내지 않았다")
        #expect(patch?.keys.sorted() == ["game_blocks"], "다른 칸까지 보냈다")
        #expect(store.groupState.gameBlocksNotice == GameBlockText.saved)
        #expect(store.groupState.gameBlocksDraft == nil)
        #expect(GroupStoreStubProtocol.rpcs(host: host).contains("team_mine"), "저장 뒤 다시 읽지 않았다")
        #expect(store.selectedGroupSavedGameBlocks == ["gomoku", "chess"])
    }

    @Test func 설정_저장_invalid_는_저장_못_함_글_꺼짐이면_요청_0() async {
        let (store, host) = ggsStore("invalid", blocks: []) { call, _ in
            call.rpc == "team_update" ? .init(body: #"{"status":"invalid"}"#) : nil
        }
        store.toggleSelectedGroupGameBlock(GameBlockKey.hill)
        let result = await store.saveSelectedGroupGameBlocks()
        #expect(result?.message == GameBlockText.saveFailed)
        #expect(store.groupState.gameBlocksNotice == GameBlockText.saveFailed)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.hill], "실패했는데 고른 값을 버렸다")
        _ = host

        let (off, offHost) = ggsStore("save-off", gameBlocks: false, blocks: [])
        #expect(await off.setGroupGameBlocks(teamID: GGS.teamA, keys: [GameBlockKey.chess]).message == WorkTimerStore.groupUnavailableMessage)
        #expect(!GroupStoreStubProtocol.rpcs(host: offHost).contains("team_update"), "꺼짐인데 team_update 를 불렀다")

        let (forbidden, _) = ggsStore("forbidden", blocks: []) { call, _ in
            call.rpc == "team_update" ? .init(body: #"{"status":"forbidden"}"#) : nil
        }
        forbidden.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        _ = await forbidden.saveSelectedGroupGameBlocks()
        #expect(forbidden.groupState.gameBlocksNotice == "이 그룹에서 할 수 있는 권한이 없어요", "권한 거절이 다른 칸과 같은 글이 아니다")
    }

    @Test func 설정_고르던_값은_다른_그룹에서_그리지_않는다() {
        let host = "ggs-switch-\(UUID().uuidString.prefix(8))".lowercased()
        let store = groupScreenStore(host, bootstrap: GGS.bootstrap(gameBlocks: true))
        groupScreenSeed(store, mine: GGS.mine([GGS.row(GGS.teamA, "소마", role: "owner", blocks: []),
                                               GGS.row(GGS.teamB, "새벽", role: "owner", blocks: ["chess"])]))
        groupScreenStopLoops(store)
        let first = store.currentTeamID
        store.toggleSelectedGroupGameBlock(GameBlockKey.hill)
        let drafted = store.selectedGroupGameBlocksShown
        store.currentTeamID = (first == GGS.teamA) ? GGS.teamB : GGS.teamA
        #expect(store.selectedGroupGameBlocksShown == store.selectedGroupSavedGameBlocks, "앞 그룹의 고르던 값을 그렸다")
        #expect(drafted.contains(GameBlockKey.hill))
    }

    @Test func 설정_칸은_함께_하는_게임_열둘과_안내_글_둘() throws {
        #expect(GameBlockKey.ordered.count == 13, "설정 칸 게임 수가 바뀌었다")
        let screens = try ggsCode("CheckGroupScreens.swift")
        #expect(screens.contains("ForEach(Self.pickableGames, id: \\.key)"), "설정 칸이 공용 목록(내린 게임 뺀 것)을 그리지 않는다")
        #expect(screens.contains("Text(GameBlockText.settingsLeaderNote)"), "그룹장 안내 글이 없다")
        #expect(screens.contains("Text(GameBlockText.settingsMemberNote)"), "그룹원 안내 글이 없다")
        #expect(GameBlockText.settingsLeaderNote.contains("이 그룹 사람끼리") && GameBlockText.settingsLeaderNote.contains("혼자 · 컴퓨터 상대 · 다른 사람과는 할 수 있어요"))
    }

    @Test func 설정_칸은_내린_윷놀이_줄다리기_줄을_세우지_않고_저장된_값은_그대로() throws {
        // 12-12: 0.4.6 은 윷놀이 · 줄다리기를 숨긴 채 냈다(#d_C5un7dW45ppb). 0.4.9 에서 내림을 풀어(#d_uplcKyndgOiX) 고르기 줄은 다시 전부(탱크 1:1 포함 열셋).
        #expect(MiniGameDuelDoor.hiddenGameBlockKeys.isEmpty)
        #expect(GroupGameBlocksSection.pickableGames.map(\.key) == GameBlockKey.ordered.map(\.key))
        #expect(GroupGameBlocksSection.pickableGames.map(\.key).last == "tank")
        #expect(Set(MiniGameDuelDoor.allCases.map(\.gameBlockKey)) == Set(GameBlockKey.ordered.map(\.key)), "문과 잠그기 키가 하나씩 맞아야 한다")
        // 이미 저장된 숨긴 키는 다른 줄을 눌러도 남는다(고르기는 저장 값에서 시작한다).
        let (store, _) = ggsStore("hidden-kept", blocks: [GameBlockKey.yut, GameBlockKey.gomoku])
        store.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        #expect(Set(store.selectedGroupGameBlocksShown) == [GameBlockKey.gomoku, GameBlockKey.chess, GameBlockKey.yut])
        // 보이는 글(그룹원 요약 · 들기 전 한 줄)은 내린 게임 이름을 말하지 않는다 — 아이폰 · 안드로이드와 같은 결과.
        // 0.4.9: 내린 게임이 없으니 거르기는 그대로 지나간다(윷놀이 · 줄다리기 이름도 말한다).
        #expect(MacGameBlocksTakedown.namedBlockKeys([GameBlockKey.yut, GameBlockKey.gomoku]) == [GameBlockKey.yut, GameBlockKey.gomoku])
        #expect(GameBlockText.settingsSummary(MacGameBlocksTakedown.namedBlockKeys([GameBlockKey.tug])) != GameBlockText.settingsNone)
        #expect(MacGameBlocksTakedown.preJoinLine([GameBlockKey.yut, GameBlockKey.tug]) != nil, "되살린 게임을 막은 그룹은 줄이 선다")
        #expect(MacGameBlocksTakedown.preJoinLine([GameBlockKey.chess]) == "체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(MacGameBlocksTakedown.preJoinLine([GameBlockKey.all]) == "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요")
        let code = try ggsCode("CheckGroupScreens.swift") + (try ggsCode("WorkTimerStoreGroups.swift"))
        #expect(!code.contains("GameBlockText.preJoinLine("), "들기 전 한 줄이 내린 게임을 거르지 않는 길로 그려진다")
        #expect(code.contains("GameBlockText.settingsSummary(MacGameBlocksTakedown.namedBlockKeys("), "그룹원 요약이 내린 게임을 거르지 않는다")
    }

    // MARK: D 들기 전 한 줄 · 순위 · 연습

    @Test func 들기_전_한_줄_미리보기_공개_목록_보낸_요청() async {
        let (store, _) = ggsStore("prejoin") { call, _ in
            call.rpc == "team_preview"
                ? .init(body: #"{"status":"ok","team":{"name":"새벽","member_count":3,"weekly_goal_hours":40,"join_policy":"open","visibility":"public","game_blocks":["chess","gomoku"]}}"#)
                : nil
        }
        await store.previewInvite(code: "ABCD2345")
        #expect(store.groupState.invitePreview?.gameBlocksLine == "오목·체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine([GameBlockKey.all]) == "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["gomoku", "mahjong"]) == "오목·마작은 이 그룹 사람끼리 할 수 없어요", "받침 있는 끝 이름은 '은'(12-12)")
        #expect(GameBlockText.preJoinLine(["moon"]) == nil)
        let screens = try? ggsSource("CheckGroupScreens.swift")
        #expect(screens?.contains("if let preview = state.invitePreview, preview.canJoin, let line = preview.gameBlocksLine") == true)
        #expect(screens?.contains("if let line = MacGameBlocksTakedown.preJoinLine(request.gameBlocks?.keys)") == true, "보낸 요청 줄에 한 줄이 없다")
        #expect(screens?.contains("if state != .member, let line = MacGameBlocksTakedown.preJoinLine(item.gameBlocks?.keys)") == true,
                "공개 목록 줄에 한 줄이 없다")
        #expect(screens?.contains("if store.showsSelectedGroupGameBlocks {") == true)
    }

    @Test func 그룹_순위와_알까기_연습은_v2_에서_가리지_않는다() throws {
        let panel = try ggsCode("MiniGamePanel.swift")
        for gone in ["miniGameGroupBoardBlockedLine", "MiniGameBlockedCanvas", "soloCanvasLock", "miniGameSoloLockReason", "duelLockReason", " lockReason:", "(lockReason:"] {
            #expect(!panel.contains(gone), "미니게임 패널에 v1 잠금이 남았다: \(gone)")
        }
        let alkkagi = try ggsCode("AlkkagiOnlinePanel.swift")
        #expect(alkkagi.contains("onPractice: { showsPractice = true }"), "알까기 연습(컴퓨터 상대)이 그룹 막힘을 본다")
    }

    // MARK: E 입구 · 혼자 판 · 고리(v2 — 잠그지 않고 서버 거절 글에 그룹 이름만 붙인다)

    @Test func 혼자_게임은_막아도_판_표를_묻는다() {
        let (store, _) = ggsStore("solo", blocks: [GameBlockKey.all])
        store.miniGameRoundToken = "old"
        store.miniGameRoundTokenKind = .timingBar
        store.requestMiniGameRoundToken(kind: .timingBar)
        // 묻는 순간 옛 표는 버리고 '묻는 중' 깃발이 선다(v1 은 막힘 가드에서 돌아가 옛 표가 남고 깃발이 안 섰다).
        #expect(store.miniGameRoundTokenInFlightKind == .timingBar, "그룹이 모두 막았다고 혼자 게임 판 표를 묻지 않았다")
        #expect(store.miniGameRoundToken == nil)
    }

    @Test func 열_스토어에_고리가_달리고_한_값을_읽는다() {
        let (store, _) = ggsStore("hooks", blocks: GameBlockKey.ordered.map(\.key))
        let hooks: [(String, GameBlockHook?)] = [
            (GameBlockKey.gomoku, store.gomoku.gameBlockHook), (GameBlockKey.chess, store.chess.gameBlockHook),
            (GameBlockKey.tetris, store.tetris.gameBlockHook), (GameBlockKey.rummy, store.rummy.gameBlockHook),
            (GameBlockKey.reversi, store.reversi.gameBlockHook), (GameBlockKey.mahjong, store.mahjong.gameBlockHook),
            (GameBlockKey.crossy, store.crossyDuel.gameBlockHook), (GameBlockKey.alkkagi, store.alkkagi.gameBlockHook),
            (GameBlockKey.yut, store.yut.gameBlockHook), (GameBlockKey.tug, store.tug.gameBlockHook),
        ]
        for (key, hook) in hooks {
            #expect(hook != nil, "\(key) 스토어에 고리가 없다")
            #expect(hook?.pairReason(key) == "소마 그룹 사람끼리는 할 수 없는 게임이에요", "\(key) 고리가 세션 한 값(내 그룹 줄)을 읽지 않는다")
        }
        #expect(store.duelRooms.gameBlockHook != nil, "대기방에 고리가 없다")
        let (off, _) = ggsStore("hooks-off", gameBlocks: false, blocks: [GameBlockKey.all])
        #expect(off.gomoku.gameBlockHook?.pairReason(GameBlockKey.gomoku) == GameBlockText.blockedFallback, "꺼짐인데 그룹 이름을 붙였다")
    }

    @Test func 입구_배선_소스계약() throws {
        let mini = try ggsCode("WorkTimerStoreMiniGame.swift")
        for gone in ["duelDoorLockReason", "miniGameSoloLockReason", "refreshGameBlocksIfStale", "hillDuelDoorLockReason", "bumpSoccerDoorLockReason"] {
            #expect(!mini.contains(gone), "1:1 문 · 혼자 판에 v1 잠금이 남았다: \(gone)")
        }
        let blocks = try ggsCode("WorkTimerStoreGameBlocks.swift")
        #expect(blocks.contains("groupState.list?.gameBlockGroups"), "막힘 값이 내 그룹 줄에서 오지 않는다")
        #expect(!blocks.contains("blockedGameRows") && !blocks.contains("blockedGames"))
        let core = try ggsSource("WorkTimerStore.swift")
        #expect(core.contains("installGameBlockHooks()"))
    }
}

/// 알까기 로비 판정 이름(파일 안 `canChallenge` 는 로비 목록 타입의 static 이다 — 시험이 그 이름을 바로 부른다).
private typealias AlkkagiLobbyColumnGate = AlkkagiOpponentList
