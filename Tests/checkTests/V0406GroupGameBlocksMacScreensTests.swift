import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL 남은 맥 화면〕 그룹장이 고른 게임 늘 잠그기(대표 #d_DwF5mRmQiwMt · #d_kB9uzStygEhX · 미션 #d_LzkrZT0yEu8U).
// 정본: 안드로이드 판 14 `android-ggl-done.md`(글자 표 · 동작) · 아이폰 1.0.25 cc773f06(설정 · 미션) · 계약 CONTRACT-GGL §3 · §4 · §6 · §7.
//  A 로비 — 못 하는 사람(`game_blocked`) 맨 뒤 · '이 게임 못 함' · 신청 꺼짐 · 내가 막혔으면 모든 신청 꺼짐(오목 · 뒤집기 · 알까기 판정 + 열 로비 배선).
//  B 일일 미션 — 막힌 줄 자물쇠 · 까닭 · [받기] 없음 · 받을 수 · 모두 받기에서 뺌 · 막히기 전에 받은 줄은 '받음'.
//  C 그룹 설정 '막은 게임' — 문(스위치 ∧ 칸) · 그룹장 · 부그룹장만 고름 · 운영자 관리 그룹 · 그룹원은 읽기만 · 모두 막기 · 같은 값이면 안 부름 ·
//    보내는 값(§2 차례) · 됨 · invalid 글 · 꺼짐이면 요청 0.
//  D 들기 전 한 줄(미리보기 · 공개 목록 · 보낸 요청) · 미니게임 [그룹] 순위 · 알까기 연습.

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

    static func mine(_ rows: [String], requestsOut: String = "[]", blockedGames: String = "[]") -> String {
        #"{"status":"ok","mode":"group","teams":[\#(rows.joined(separator: ","))],"requests_out":\#(requestsOut),"blocked_games":\#(blockedGames)}"#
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

private func ggsMission(_ game: String, achieved: Bool, claimed: Bool = false, blocked: Bool) -> DailyMissionStatus.Mission {
    DailyMissionStatus.Mission(game: game, row: AchievementStatus.Mission(
        key: DailyMissionStatus.key(game: game), title: "\(game) 한 판", reward: 5, target: 1,
        progress: achieved ? 1 : 0, achieved: achieved, claimed: claimed), blocked: blocked)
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
        // 내 그룹이 오목을 막았으면(하던 판으로 창이 열려 있을 때) 모든 [도전]이 꺼진다.
        gomoku.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, rows: [GroupBlockedGame(key: GameBlockKey.gomoku, teamIds: ["t"], teamNames: ["소마"])])
        })
        #expect(!GomokuChallengeGate.isEnabled(user: open, store: gomoku), "내가 막혔는데 [도전]이 켜졌다")
        _ = free

        let reversiBlocked = ReversiUser(id: "r-b", displayName: "막힘", isWorking: true, gameBlocked: true)
        let reversiOpen = ReversiUser(id: "r-o", displayName: "열림")
        #expect(!ReversiChallengeGate.isOpen(reversiBlocked))
        #expect(ReversiChallengeGate.isOpen(reversiOpen))
        #expect(ReversiOpponentList.rank(reversiBlocked) > ReversiOpponentList.rank(ReversiUser(id: "x", displayName: "옛판", isCapable: false)),
                "못 하는 사람이 맨 뒤가 아니다")

        let alkkagi = AlkkagiLobbyUser(id: "a-b", displayName: "막힘", isWorking: true, isGameBlocked: true)
        #expect(AlkkagiOpponentRow.statusLine(alkkagi) == GameBlockText.lobbyUserBlocked)
        let alkkagiStore = AlkkagiOnlineStore()
        alkkagiStore.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, rows: [GroupBlockedGame(key: GameBlockKey.alkkagi, teamIds: ["t"], teamNames: ["소마"])])
        })
        #expect(!AlkkagiLobbyColumnGate.canChallenge(AlkkagiLobbyUser(id: "a-o", displayName: "열림"), store: alkkagiStore),
                "내가 알까기를 막혔는데 [도전]이 켜졌다")
    }

    @Test func 열_로비_배선_소스계약() throws {
        // 줄 흐림 0.55 · '이 게임 못 함' · 신청 판정에 막힘(사람 · 나)을 넣는 배선이 로비마다 있다.
        let lobbies: [(file: String, must: [String])] = [
            ("GomokuPanel.swift", ["if user.gameBlocked { return 4 }", "!user.gameBlocked && store.gameBlockHook?.localBlock(GameBlockKey.gomoku) == nil",
                                   ".opacity(user.gameBlocked ? MiniGameLockBadge.lockedOpacity : 1)"]),
            ("ChessPanel.swift", ["if user.gameBlocked { return 4 }", "localBlock(GameBlockKey.chess) != nil",
                                  "!user.gameBlocked && !myLocked", "user.gameBlocked ? GameBlockText.lobbyUserBlocked : ChessText.challenge"]),
            ("ReversiPanelLobby.swift", ["GameBlockText.reversiLobbyLegend", "localBlock(GameBlockKey.reversi) != nil",
                                         ".opacity(user.gameBlocked ? MiniGameLockBadge.lockedOpacity : 1)"]),
            ("TetrisDuelPanel.swift", ["localBlock(GameBlockKey.tetris) == nil", "user.gameBlocked ? GameBlockText.lobbyUserBlocked : TetrisDuelText.challenge"]),
            ("CrossyDuelPanelLobby.swift", ["localBlock(GameBlockKey.crossy) == nil", "if user.gameBlocked { return GameBlockText.lobbyUserBlocked }"]),
            ("AlkkagiPanelLobby.swift", ["localBlock(GameBlockKey.alkkagi) == nil", ".opacity(user.isGameBlocked ? MiniGameLockBadge.lockedOpacity : 1)"]),
            ("RummyPanelLobby.swift", ["$0.gameBlocked != true", "users.filter { $0.capable != false && $0.gameBlocked == true }",
                                       "&& user.gameBlocked != true", "GameBlockText.lobbyUserBlocked"]),
            ("MahjongPanelLobby.swift", ["private var blocked: Bool { user.gameBlocked == true }", "|| blocked }",
                                        "MahjongChip(text: GameBlockText.lobbyUserBlocked"]),
            // 〔새 로비 12-11 #d_SsvLtxgNl7Wz〕 줄 부제는 코어 한 표(`YutTugLobbyText` — 막힘이 맨 앞) · 흐림은 줄 부품(`YutTugPersonRow.dimmed` → 0.55).
            ("TugPanel.swift", ["localBlock(GameBlockKey.tug) == nil", "line: YutTugLobbyText.tugUserStatus(person)",
                                "dimmed: person.gameBlocked == true"]),
            ("YutPanel.swift", ["line: YutTugLobbyText.yutUserStatus(user)", "enabled: user.canBeInvited && !store.isWorking",
                                "dimmed: user.gameBlocked == true"]),
            ("YutTugLobbyMac.swift", [".opacity(dimmed ? MiniGameLockBadge.lockedOpacity : 1)"]),
        ]
        for lobby in lobbies {
            let text = try ggsSource(lobby.file)
            for needle in lobby.must {
                #expect(text.contains(needle), "\(lobby.file) 에 GGL 로비 배선이 없다: \(needle)")
            }
        }
        #expect(MiniGameLockBadge.lockedOpacity == 0.55)
        // 줄다리기 · 윷놀이 줄 부제 — 못 하는 사람은 다른 상태(대결 중 · 근무 중)보다 '이 게임 못 함'이 먼저.
        var tugPerson = TugUserRow(id: "a", isWorking: true, inMatch: true, capable: true)
        tugPerson.gameBlocked = true
        var yutPerson = YutPerson(userId: "a", displayName: "가", isWorking: true, inMatch: true, capable: true)
        yutPerson.gameBlocked = true
        #expect(YutTugLobbyText.tugUserStatus(tugPerson) == GameBlockText.lobbyUserBlocked)
        #expect(YutTugLobbyText.yutUserStatus(yutPerson) == GameBlockText.lobbyUserBlocked)
    }

    // MARK: B 일일 미션

    @Test func 일일_미션_막힌_줄은_받을_것이_아니고_까닭은_내_그룹_이름() {
        let (store, _) = ggsStore("mission")
        store.groupState.list = GroupList(status: .ok, mode: .group, teams: store.groupState.list?.teams ?? [], requestsOut: [],
                                          blockedGames: [GroupBlockedGame(key: GameBlockKey.gomoku, teamIds: [GGS.teamA], teamNames: ["소마"])])
        let blockedDone = ggsMission("gomoku", achieved: true, blocked: true)
        let open = ggsMission("chess", achieved: true, blocked: false)
        let claimedBefore = ggsMission("tetris", achieved: true, claimed: true, blocked: true)
        #expect(!blockedDone.isClaimable && open.isClaimable)
        #expect(MissionClaimAllOffer.daily([blockedDone, open]) == nil, "막힌 줄을 [모두 받기]에 셌다(받을 것은 하나뿐)")
        #expect(MissionClaimAllOffer.daily([blockedDone, open, ggsMission("flappy", achieved: true, blocked: false)])?.count == 2)
        #expect(store.dailyMissionLockReason(blockedDone) == "소마 그룹이 막아 둔 게임이에요")
        #expect(store.dailyMissionLockReason(open) == nil)
        #expect(store.dailyMissionLockReason(claimedBefore) == nil, "막히기 전에 받은 줄에 자물쇠가 섰다")
        // 서버는 막혔다는데 앱이 아직 그룹 막힘을 모르면 '내 그룹' 글.
        #expect(store.dailyMissionLockReason(ggsMission("chess", achieved: false, blocked: true)) == GameBlockText.blockedFallback)

        let menu = try? ggsSource("CheckMenuView.swift")
        #expect(menu?.contains("(dailyMissions ?? []).filter(\\.isClaimable).count") == true, "일일 머리 수가 막힘을 모른다")
        #expect(menu?.contains("lockReason: dailyLockReason($0)") == true)
        let rows = try? ggsSource("CheckAchievementRows.swift")
        #expect(rows?.contains("let state: AchievementStatus.RowState = locked && mission.state == .claimable ? .inProgress : mission.state") == true,
                "잠긴 줄에 [받기]가 선다")
        #expect(rows?.contains("if locked { return \"lock.fill\" }") == true)
        let achievements = try? ggsSource("WorkTimerStoreAchievements.swift")
        #expect(achievements?.contains("daily.mission(key)?.isClaimable == true") == true)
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
        store.toggleSelectedGroupGameBlock(GameBlockKey.timingBar)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.timingBar, GameBlockKey.chess], "§2 차례가 아니다")
        #expect(store.canSaveSelectedGroupGameBlocks)
        store.toggleSelectedGroupGameBlock(GameBlockKey.chess)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.timingBar])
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
        store.toggleSelectedGroupGameBlock(GameBlockKey.tank)
        let result = await store.saveSelectedGroupGameBlocks()
        #expect(result?.message == GameBlockText.saveFailed)
        #expect(store.groupState.gameBlocksNotice == GameBlockText.saveFailed)
        #expect(store.selectedGroupGameBlocksShown == [GameBlockKey.tank], "실패했는데 고른 값을 버렸다")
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
        store.toggleSelectedGroupGameBlock(GameBlockKey.tank)
        let drafted = store.selectedGroupGameBlocksShown
        store.currentTeamID = (first == GGS.teamA) ? GGS.teamB : GGS.teamA
        #expect(store.selectedGroupGameBlocksShown == store.selectedGroupSavedGameBlocks, "앞 그룹의 고르던 값을 그렸다")
        #expect(drafted.contains(GameBlockKey.tank))
    }

    // MARK: D 들기 전 한 줄 · 순위 · 연습

    @Test func 들기_전_한_줄_미리보기_공개_목록_보낸_요청() async {
        let (store, _) = ggsStore("prejoin") { call, _ in
            call.rpc == "team_preview"
                ? .init(body: #"{"status":"ok","team":{"name":"새벽","member_count":3,"weekly_goal_hours":40,"join_policy":"open","visibility":"public","game_blocks":["chess","gomoku"]}}"#)
                : nil
        }
        await store.previewInvite(code: "ABCD2345")
        #expect(store.groupState.invitePreview?.gameBlocksLine == "오목·체스 게임을 막아 둔 그룹이에요")
        #expect(GameBlockText.preJoinLine([GameBlockKey.all]) == "모든 게임을 막아 둔 그룹이에요")
        #expect(GameBlockText.preJoinLine(["moon"]) == nil)
        let screens = try? ggsSource("CheckGroupScreens.swift")
        #expect(screens?.contains("if let preview = state.invitePreview, preview.canJoin, let line = preview.gameBlocksLine") == true)
        #expect(screens?.contains("if let line = GameBlockText.preJoinLine(request.gameBlocks?.keys)") == true, "보낸 요청 줄에 한 줄이 없다")
        #expect(screens?.contains("if state != .member, let line = GameBlockText.preJoinLine(item.gameBlocks?.keys)") == true,
                "공개 목록 줄에 한 줄이 없다")
        #expect(screens?.contains("if store.showsSelectedGroupGameBlocks {") == true)
    }

    @Test func 미니게임_그룹_순위는_그룹이_막은_게임이면_판_대신_한_줄() {
        let (store, _) = ggsStore("rank", blocks: ["tetris"])
        store.miniGameKind = .tetris
        #expect(store.rankScope == .group)
        #expect(store.miniGameGroupBoardBlockedLine == "소마 그룹이 막아 둔 게임이에요")
        store.miniGameKind = .flappy
        #expect(store.miniGameGroupBoardBlockedLine == nil, "막지 않은 게임의 판을 가렸다")
        store.selectRankScope(.global)
        store.miniGameKind = .tetris
        #expect(store.miniGameGroupBoardBlockedLine == nil, "[전체] 판까지 가렸다")

        let (all, _) = ggsStore("rank-all", blocks: [GameBlockKey.all])
        all.miniGameKind = .timingBar
        #expect(all.miniGameGroupBoardBlockedLine == GameBlockText.rankingAllBlocked)
        let (off, _) = ggsStore("rank-off", gameBlocks: false, blocks: [GameBlockKey.all])
        #expect(off.miniGameGroupBoardBlockedLine == nil, "꺼짐인데 가렸다")
    }

    @Test func 알까기_연습은_막히면_열지_않고_까닭_한_줄() {
        let store = AlkkagiOnlineStore()
        #expect(store.allowsPractice(), "고리가 없는데(막힘 모름) 연습을 막았다")
        store.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, rows: [GroupBlockedGame(key: GameBlockKey.alkkagi, teamIds: ["t"], teamNames: ["소마"])])
        })
        #expect(!store.allowsPractice())
        #expect(store.notice == "소마 그룹이 막아 둔 게임이에요")
        let panel = try? ggsSource("AlkkagiOnlinePanel.swift")
        #expect(panel?.contains("onPractice: { if store.allowsPractice() { showsPractice = true } }") == true)
    }

    // MARK: E 입구 · 혼자 판 · 고리 · 다시 읽기(12-08 앞 묶음 — 1:1 문 열 · 혼자 넷 · 판 표 · 창 열 때 다시 읽기)

    @Test func 문과_혼자_게임의_키는_계약_2절_그대로() {
        let doors: [MiniGameDuelDoor: String] = [
            .gomoku: "gomoku", .chess: "chess", .tetris: "tetris", .rummy: "rummy", .reversi: "reversi", .mahjong: "mahjong",
            .crossyDuel: "crossy", .alkkagi: "alkkagi", .yut: "yut", .tug: "tug", .hillDuel: "hill", .bumpSoccer: "bump_soccer",
        ]
        #expect(Set(doors.keys) == Set(MiniGameDuelDoor.allCases), "문이 늘었는데 키 표가 그대로다")
        for (door, key) in doors { #expect(door.gameBlockKey == key, "\(door) 키가 다르다") }
        let solo: [MiniGameKind: String] = [.timingBar: "timing_bar", .flappy: "flappy", .tetris: "tetris", .crossy: "crossy",
                                            .hill: "hill", .tank: "tank"]
        for (kind, key) in solo { #expect(WorkTimerStore.soloGameBlockKey(kind) == key, "\(kind) 혼자 키가 다르다") }
        #expect(WorkTimerStore.soloCanvasLock(reason: "까닭", roundOpen: false) == "까닭")
        #expect(WorkTimerStore.soloCanvasLock(reason: "까닭", roundOpen: true) == nil, "하던 판을 잠갔다")
    }

    @Test func 일대일_문은_막히면_잠기고_하던_판이_있으면_열어_둔다() {
        let (store, _) = ggsStore("doors")
        store.groupState.list = GroupList(status: .ok, mode: .group, teams: store.groupState.list?.teams ?? [], requestsOut: [],
                                          blockedGames: [GroupBlockedGame(key: GameBlockKey.reversi, teamIds: [GGS.teamA], teamNames: ["소마"]),
                                                         GroupBlockedGame(key: GameBlockKey.rummy, teamIds: [GGS.teamA], teamNames: ["소마"])])
        #expect(store.duelDoorLockReason(.reversi) == "소마 그룹이 막아 둔 게임이에요")
        #expect(store.duelDoorLockReason(.chess) == nil, "막지 않은 문을 잠갔다")
        store.reversi.activeMatchID = "m-live"
        #expect(store.duelHasOngoingPlay(.reversi))
        #expect(store.duelDoorLockReason(.reversi) == nil, "하던 판이 있는데 문을 잠갔다")
        #expect(store.duelDoorLockReason(.rummy) != nil)
        store.rummy.activeMatchID = UUID()
        #expect(store.duelDoorLockReason(.rummy) == nil, "큐브 진행 판이 있는데 문을 잠갔다")
        // 꺼짐이면 아무 문도 안 잠긴다(지금과 같다).
        store.appBootstrap = GGS.bootstrap(gameBlocks: false)
        store.reversi.activeMatchID = nil
        #expect(store.duelDoorLockReason(.reversi) == nil)
    }

    @Test func 혼자_게임은_막히면_판_표를_묻지_않고_받아_둔_표는_그대로() {
        let (store, host) = ggsStore("solo")
        store.groupState.list = GroupList(status: .ok, mode: .group, teams: store.groupState.list?.teams ?? [], requestsOut: [],
                                          blockedGames: [GroupBlockedGame(key: GameBlockKey.timingBar, teamIds: [GGS.teamA], teamNames: ["소마"])])
        #expect(store.miniGameSoloLockReason(.timingBar) == "소마 그룹이 막아 둔 게임이에요")
        #expect(store.miniGameSoloLockReason(.flappy) == nil)
        store.miniGameRoundToken = "before-block"
        store.miniGameRoundTokenKind = .timingBar
        store.requestMiniGameRoundToken(kind: .timingBar)
        #expect(store.miniGameRoundToken == "before-block", "막혔는데 판 표를 버리고 새로 물었다")
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains { $0.contains("minigame_round") }, "막혔는데 판 표를 물었다")
    }

    @Test func 열_스토어에_고리가_달리고_한_값을_읽는다() {
        let (store, _) = ggsStore("hooks")
        store.groupState.list = GroupList(status: .ok, mode: .group, teams: store.groupState.list?.teams ?? [], requestsOut: [],
                                          blockedGames: GameBlockKey.ordered.map {
                                              GroupBlockedGame(key: $0.key, teamIds: [GGS.teamA], teamNames: ["소마"])
                                          })
        let hooks: [(String, GameBlockHook?)] = [
            (GameBlockKey.gomoku, store.gomoku.gameBlockHook), (GameBlockKey.chess, store.chess.gameBlockHook),
            (GameBlockKey.tetris, store.tetris.gameBlockHook), (GameBlockKey.rummy, store.rummy.gameBlockHook),
            (GameBlockKey.reversi, store.reversi.gameBlockHook), (GameBlockKey.mahjong, store.mahjong.gameBlockHook),
            (GameBlockKey.crossy, store.crossyDuel.gameBlockHook), (GameBlockKey.alkkagi, store.alkkagi.gameBlockHook),
            (GameBlockKey.yut, store.yut.gameBlockHook), (GameBlockKey.tug, store.tug.gameBlockHook),
        ]
        for (key, hook) in hooks {
            #expect(hook != nil, "\(key) 스토어에 고리가 없다")
            #expect(hook?.localBlock(key) == "소마 그룹이 막아 둔 게임이에요", "\(key) 고리가 세션 한 값을 읽지 않는다")
        }
        #expect(store.duelRooms.gameBlockHook != nil, "대기방에 고리가 없다(언덕 인계 맥 칸 2)")
    }

    @Test func 창을_열_때_다시_읽기는_켜짐에서만_30초에_한_번() {
        let (store, _) = ggsStore("refresh")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        store.refreshGameBlocksIfStale(now: t0)
        #expect(store.gameBlocksReadAt == t0)
        store.refreshGameBlocksIfStale(now: t0.addingTimeInterval(29))
        #expect(store.gameBlocksReadAt == t0, "30초 안에 또 읽었다")
        store.refreshGameBlocksIfStale(now: t0.addingTimeInterval(31))
        #expect(store.gameBlocksReadAt == t0.addingTimeInterval(31))
        let (off, _) = ggsStore("refresh-off", gameBlocks: false)
        off.refreshGameBlocksIfStale(now: t0)
        #expect(off.gameBlocksReadAt == nil, "꺼짐인데 다시 읽었다")
    }

    @Test func 입구_배선_소스계약() throws {
        let mini = try ggsSource("WorkTimerStoreMiniGame.swift")
        for door in ["gomoku", "chess", "tetris", "rummy", "reversi", "mahjong", "crossyDuel", "alkkagi", "yut", "tug"] {
            #expect(mini.contains("guard duelDoorLockReason(.\(door)) == nil else { return }"), "\(door) 문 함수가 막힘을 안 본다")
        }
        #expect(mini.contains("guard miniGameSoloLockReason(kind) == nil else { return }"))
        #expect(mini.contains("refreshGameBlocksIfStale()"))
        let panel = try ggsSource("MiniGamePanel.swift")
        for door in ["gomoku", "chess", "tetris", "rummy", "reversi", "mahjong", "crossyDuel", "alkkagi", "yut", "tug"] {
            #expect(panel.contains("lockReason: duelLockReason(.\(door))"), "\(door) 사이드바 줄에 자물쇠가 없다")
        }
        #expect(panel.contains("duelLockReason: { store.duelDoorLockReason($0) }"))
        #expect(panel.contains("WorkTimerStore.soloCanvasLock(reason: store.miniGameSoloLockReason(store.miniGameKind)"))
        #expect(panel.contains("if store.miniGameGroupBoardBlockedLine != nil { return 0 }"))
        let core = try ggsSource("WorkTimerStore.swift")
        #expect(core.contains("installGameBlockHooks()"))
    }
}

/// 알까기 로비 판정 이름(파일 안 `canChallenge` 는 로비 목록 타입의 static 이다 — 시험이 그 이름을 바로 부른다).
private typealias AlkkagiLobbyColumnGate = AlkkagiOpponentList
