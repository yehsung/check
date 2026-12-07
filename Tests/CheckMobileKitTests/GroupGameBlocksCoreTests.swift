@testable import CheckCore
import Foundation
import Testing

// 그룹 게임 잠그기(GGL) 공용 코어 — 계약 `.claude/group-game-limit-1207/CONTRACT-GGL.md` · 글자는 안드로이드 판 14
// (`android-ggl-done.md` 글자 표 · `GameBlocks.kt` f8a9a723) 와 같다. 맥 0.4.6 이 같은 코어를 가져간다.

private func ggDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

@Suite("그룹 게임 잠그기 — 키 · 글자 규칙(안드로이드 판 14 와 같은 글)")
struct GroupGameBlocksRulesTests {
    @Test("키 열다섯 · §2 차례 · 이름 · 판/방/미션 이름 접기")
    func keysOrderAndFolding() {
        #expect(GameBlockKey.ordered.map(\.key) == [
            "timing_bar", "flappy", "tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong",
            "yut", "tug", "hill", "bump_soccer", "tank",
        ])
        #expect(GameBlockKey.ordered.map(\.name) == [
            "타이밍 바", "플래피 아잉", "테트리스", "길건너 아잉이", "오목", "체스", "아잉 뒤집기", "알까기", "아잉 큐브", "마작",
            "아잉 윷놀이", "아잉 줄다리기", "언덕 드라이브", "박치기 축구", "탱크",
        ])
        #expect(GameBlockKey.keyOf("daily_tetris_duel") == "tetris")
        #expect(GameBlockKey.keyOf("crossy_duel") == "crossy")
        #expect(GameBlockKey.keyOf("daily_gomoku") == "gomoku")
        #expect(GameBlockKey.keyOf("bump_soccer") == "bump_soccer", "가운데 밑줄은 건드리지 않는다")
        #expect(GameBlockKey.name("chess") == "체스")
        #expect(GameBlockKey.name("future_game") == nil, "모르는 키는 무시")
    }

    @Test("정규화 — all 이면 all 하나 · 아는 키만 · 겹침 하나 · §2 차례 · 없음은 빈 목록")
    func normalizedAndCovers() {
        #expect(GameBlockKey.normalized(nil) == [])
        #expect(GameBlockKey.normalized([]) == [])
        #expect(GameBlockKey.normalized(["chess", "all", "gomoku"]) == ["all"])
        #expect(GameBlockKey.normalized(["chess", "zzz", "tetris", "chess"]) == ["tetris", "chess"])
        #expect(GameBlockKey.covers(["all"], game: "daily_flappy"))
        #expect(GameBlockKey.covers(["tetris"], game: "tetris_duel"))
        #expect(!GameBlockKey.covers(["tetris"], game: "chess"))
        #expect(!GameBlockKey.covers(nil, game: "chess"), "칸이 없으면(꺼짐) 막지 않는다")
    }

    @Test("까닭 한 줄 — 한 그룹 · '그룹'으로 끝나는 이름 · 둘 이상 '외 N곳' · 가린 이름")
    func reasonLines() {
        #expect(GameBlockText.reason(teamNames: ["소마"]) == "소마 그룹이 막아 둔 게임이에요")
        #expect(GameBlockText.reason(teamNames: ["개발 그룹"]) == "개발 그룹이 막아 둔 게임이에요", "'그룹 그룹' 겹침을 피한다")
        #expect(GameBlockText.reason(teamNames: ["소마", "둘째"]) == "소마 그룹 외 1곳이 막아 둔 게임이에요")
        #expect(GameBlockText.reason(teamNames: [nil, "둘째"]) == "둘째 그룹 외 1곳이 막아 둔 게임이에요", "첫 아는 이름")
        #expect(GameBlockText.reason(teamNames: [nil]) == "내 그룹이 막아 둔 게임이에요")
        #expect(GameBlockText.reason(teamNames: [nil, nil]) == "내 그룹 2곳이 막아 둔 게임이에요")
        #expect(GameBlockText.reason(teamNames: ["소마"], groupCount: 3) == "소마 그룹 외 2곳이 막아 둔 게임이에요", "team_ids 가 더 길면 큰 쪽")
        #expect(GameBlockText.reason(teamNames: ["  "]) == "내 그룹이 막아 둔 게임이에요", "빈 이름은 모르는 이름")
        #expect(GameBlockText.blockedFallback == "내 그룹이 막아 둔 게임이에요")
        #expect(GameBlockText.targetBlocked == "상대가 이 게임을 할 수 없어요")
    }

    @Test("가입 전 한 줄 · 설정 요약")
    func preJoinAndSummary() {
        #expect(GameBlockText.preJoinLine(nil) == nil)
        #expect(GameBlockText.preJoinLine(["zzz"]) == nil, "모르는 키뿐이면 줄 없음")
        #expect(GameBlockText.preJoinLine(["chess", "gomoku"]) == "오목·체스 게임을 막아 둔 그룹이에요")
        #expect(GameBlockText.preJoinLine(["chess", "gomoku", "tetris", "tank"])
                == "테트리스·오목·체스 외 1개 게임을 막아 둔 그룹이에요")
        #expect(GameBlockText.preJoinLine(["all"]) == "모든 게임을 막아 둔 그룹이에요")
        #expect(GameBlockText.settingsSummary(["chess", "gomoku"]) == "오목 · 체스")
        #expect(GameBlockText.settingsSummary(["all"]) == "모든 게임을 막아 두었어요")
        #expect(GameBlockText.settingsSummary([]) == "막은 게임이 없어요")
    }

    @Test("내게 걸린 막힘 한 값 — 스위치가 꺼지면 늘 없음 · 같은 키는 앞의 것 · 이름 접기")
    func gameBlocksValue() {
        let rows = [
            GroupBlockedGame(key: "tetris", teamIds: ["a"], teamNames: ["하나"]),
            GroupBlockedGame(key: "tetris", teamIds: ["b"], teamNames: ["뒤"]),
            GroupBlockedGame(key: "chess", teamIds: ["a", "b"], teamNames: ["하나", nil]),
        ]
        #expect(GameBlocks.of(switchOn: false, rows: rows) == .none)
        #expect(GameBlocks.of(switchOn: true, rows: nil) == .none)
        let on = GameBlocks.of(switchOn: true, rows: rows)
        #expect(on.any)
        #expect(on.isBlocked("daily_tetris_duel"))
        #expect(on.reason("tetris") == "하나 그룹이 막아 둔 게임이에요", "같은 키 둘이면 앞의 것")
        #expect(on.reason("chess") == "하나 그룹 외 1곳이 막아 둔 게임이에요")
        #expect(on.reason("gomoku") == nil)
        #expect(!GameBlocks.none.any)
    }

    @Test("거절 고리 — game_blocked 글만 이름 붙은 까닭으로 · 다시 읽기를 부른다 · 다른 글은 그대로")
    @MainActor
    func hookResolves() {
        var reloads = 0
        var blocks = GameBlocks.none
        let hook = GameBlockHook(blocks: { blocks }, onRefusal: { reloads += 1 })
        #expect(hook.resolve("상대가 다른 대국 중이에요", game: "gomoku") == "상대가 다른 대국 중이에요")
        #expect(hook.resolve(nil, game: "gomoku") == nil)
        #expect(reloads == 0)
        #expect(hook.resolve(GameBlockText.blockedFallback, game: "gomoku") == GameBlockText.blockedFallback, "아직 모르면 이름 없는 글")
        #expect(reloads == 1)
        blocks = .of(switchOn: true, rows: [GroupBlockedGame(key: "gomoku", teamIds: ["a"], teamNames: ["소마"])])
        #expect(hook.resolve(GameBlockText.blockedFallback, game: "gomoku") == "소마 그룹이 막아 둔 게임이에요")
        #expect(reloads == 2)
    }
}

@Suite("그룹 게임 잠그기 — 선(꺼짐 = 지금 모양 · 켜짐 칸 · 관대한 디코드)")
struct GroupGameBlocksWireTests {
    private func gates(mode: String, _ features: String) throws -> GroupGates {
        GroupGates(bootstrap: try ggDecode(AppBootstrap.self,
                                           #"{"status":"ok","contract":1,"mode":"\#(mode)","gate":"off","features":\#(features)}"#))
    }

    @Test("스위치 features.team_game_blocks — group 모드 ∧ 참일 때만 · 이상한 값은 그 칸만 꺼짐 · 다른 스위치와 안 섞임")
    func switchReads() throws {
        #expect(try gates(mode: "group", #"{"groups_ui":true,"team_game_blocks":true}"#).teamGameBlocks)
        #expect(try !gates(mode: "group", #"{"groups_ui":true,"team_game_blocks":false}"#).teamGameBlocks)
        #expect(try !gates(mode: "group", #"{"groups_ui":true}"#).teamGameBlocks, "칸이 없으면 꺼짐")
        #expect(try !gates(mode: "legacy", #"{"team_game_blocks":true}"#).teamGameBlocks, "legacy 는 꺼짐")
        let odd = try gates(mode: "group", #"{"groups_ui":true,"team_game_blocks":"yes","team_photo":true,"team_chat_hide":true}"#)
        // 맥 0.4.5/0.4.6 줄에는 `teamChatHide` 스위치가 없다(아이폰 줄 몫) — 모르는 키 `team_chat_hide` 는 그냥 건너뛴다.
        #expect(!odd.teamGameBlocks && odd.teamPhoto && odd.groupsUI, "boolean 아닌 값이 부트를 버리지 않는다")
        let all = try gates(mode: "group", #"{"team_game_blocks":true,"team_photo":true,"chat_group_format":true,"team_chat_hide":true}"#)
        #expect(all.teamGameBlocks && all.teamPhoto && all.chatGroupFormat, "CodingKeys · init 세 곳 모두")
        #expect(!GroupGates.legacy.teamGameBlocks)
        #expect(AppBootstrap.Features(teamGameBlocks: true).teamGameBlocks == true)
    }

    @Test("team_mine — 꺼짐(칸 없음) = nil · 켜짐 = blocked_games · teams[].game_blocks · requests_out[].game_blocks")
    func teamMine() throws {
        let off = try ggDecode(GroupList.self, #"{"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"하나"}],"requests_out":[]}"#)
        #expect(off.blockedGameRows == nil)
        #expect(off.groups.first?.gameBlocks == nil)
        let on = try ggDecode(GroupList.self, #"""
        {"status":"ok","mode":"group",
         "teams":[{"team_id":"t1","name":"하나","game_blocks":["gomoku","tetris"]},{"team_id":"t2","game_blocks":[]}],
         "requests_out":[{"request_id":"r1","team_id":"t9","name":"남","game_blocks":["all"]}],
         "blocked_games":[{"key":"tetris","team_ids":["t1"],"team_names":["하나"]},
                          {"key":"chess","team_ids":["t1","t3"],"team_names":["하나",null]},
                          {"team_ids":["t1"]}, 7, {"key":"gomoku","team_ids":"x","team_names":[1,"둘"]}]}
        """#)
        #expect(on.groups.map { $0.gameBlocks?.keys } == [["gomoku", "tetris"], []])
        #expect(on.outgoingRequests.first?.gameBlocks?.keys == ["all"])
        let rows = try #require(on.blockedGameRows)
        #expect(rows.map(\.key) == ["tetris", "chess", "gomoku"], "키 없는 줄 · 객체 아닌 줄만 버린다")
        #expect(rows[1].teamNames == ["하나", nil])
        #expect(rows[2].teamIds == [] && rows[2].teamNames == [nil, "둘"], "글자 아닌 이름 칸은 nil 로 자리를 지킨다")
        let blocks = GameBlocks.of(switchOn: true, rows: rows)
        #expect(blocks.reason("chess") == "하나 그룹 외 1곳이 막아 둔 게임이에요")
        // game_blocks 가 배열이 아니어도 team_mine 전체는 산다.
        let odd = try ggDecode(GroupList.self, #"{"status":"ok","teams":[{"team_id":"t1","game_blocks":"gomoku"}],"blocked_games":{"x":1}}"#)
        #expect(odd.groups.first?.gameBlocks?.keys == [])
        #expect(odd.blockedGameRows == [])
    }

    @Test("미리보기 · 공개 목록 — 켜짐일 때 game_blocks · 꺼짐 nil")
    func previewAndPublicList() throws {
        let preview = try ggDecode(GroupPreviewResponse.self,
                                   #"{"status":"ok","team":{"name":"하나","member_count":3,"game_blocks":["chess","gomoku"]}}"#)
        #expect(preview.team?.gameBlocks?.keys == ["chess", "gomoku"])
        #expect(GameBlockText.preJoinLine(preview.team?.gameBlocks?.keys) == "오목·체스 게임을 막아 둔 그룹이에요")
        let previewOff = try ggDecode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"하나"}}"#)
        #expect(previewOff.team?.gameBlocks == nil)
        #expect(GroupPreview(name: "x", gameBlocks: ["all"]).gameBlocks?.keys == ["all"])
        let page = try ggDecode(PublicGroupPage.self,
                                #"{"status":"ok","items":[{"team_id":"a","name":"하나","game_blocks":["all"]},{"team_id":"b"}]}"#)
        #expect(page.items?.map { $0.gameBlocks?.keys } == [["all"], nil])
    }

    @Test("team_update 패치 — game_blocks 는 줄 때만 실린다 · [] = 다 풀기")
    func patchEncodes() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        func json(_ patch: GroupPatch) throws -> String { String(decoding: try encoder.encode(patch), as: UTF8.self) }
        #expect(try json(GroupPatch(weeklyGoalHours: 10)) == #"{"weekly_goal_hours":10}"#, "nil 이면 키가 없다(꺼짐에 보내면 invalid)")
        #expect(try json(GroupPatch(gameBlocks: ["gomoku", "chess"])) == #"{"game_blocks":["gomoku","chess"]}"#)
        #expect(try json(GroupPatch(gameBlocks: [])) == #"{"game_blocks":[]}"#)
        #expect(try json(GroupPatch(gameBlocks: ["all"])) == #"{"game_blocks":["all"]}"#)
    }

    @Test("거절 어휘 둘 — 열 게임 status 가 game_blocked · target_game_blocked 를 안다(모르는 값으로 떨어지지 않는다)")
    func refusalVocabulary() throws {
        func both<T: Decodable & Equatable>(_ type: T.Type, _ blocked: T, _ target: T) throws {
            #expect(try ggDecode([T].self, #"["game_blocked","target_game_blocked"]"#) == [blocked, target])
        }
        try both(GomokuRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(ChessRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(TetrisRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(ReversiRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(CrossyDuelRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(AlkkagiRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(RummyRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(MahjongRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(TugRPCStatus.self, .gameBlocked, .targetGameBlocked)
        try both(YutRPCStatus.self, .gameBlocked, .targetGameBlocked)
        #expect(DuelRoomStatus(rawValue: "game_blocked") == .gameBlocked)
        let round = try ggDecode(MiniGameStartRoundResponse.self, #"{"status":"game_blocked"}"#)
        #expect(round.isGameBlocked && round.token == nil)
        #expect(try !ggDecode(MiniGameStartRoundResponse.self, #"{"status":"ok","token":"t"}"#).isGameBlocked)
    }

    @Test("거절 글 — 내 막힘은 이름 없는 글(스토어 고리가 바꿈) · 상대 막힘은 이름 · 까닭 없음")
    func refusalTexts() {
        #expect(DuelRoomText.notice(.gameBlocked) == GameBlockText.blockedFallback)
        #expect(MahjongNoticeText.status(.gameBlocked, for: .invite) == GameBlockText.blockedFallback)
        #expect(MahjongNoticeText.status(.targetGameBlocked, for: .invite) == GameBlockText.targetBlocked)
        #expect(RummyNoticeText.status(.targetGameBlocked, for: .invite) == GameBlockText.targetBlocked)
        #expect(TugNoticeText.status(.gameBlocked) == GameBlockText.blockedFallback)
        #expect(YutNoticeText.status(.targetGameBlocked) == GameBlockText.targetBlocked)
    }

    @Test("로비 사람 줄 game_blocked — 열 게임 · 칸이 없으면 막지 않음 · 신청 판정")
    func lobbyRows() throws {
        #expect(try ggDecode(GomokuUserRow.self, #"{"user_id":"u","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(ChessUserRow.self, #"{"user_id":"u","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(TetrisUserRow.self, #"{"id":"u","game_blocked":false}"#).gameBlocked == false)
        #expect(try ggDecode(ReversiLobbyUserRow.self, #"{"id":"u","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(CrossyDuelUserRow.self, #"{"id":"u","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(RummyLobbyUser.self, #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(MahjongLobbyUser.self, #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(YutPerson.self, #"{"user_id":"u","game_blocked":true}"#).gameBlocked == true)
        #expect(try ggDecode(GomokuUserRow.self, #"{"user_id":"u"}"#).gameBlocked == nil, "꺼짐 = 칸 없음")
        let tugOpen = try ggDecode(TugUserRow.self, #"{"id":"u","capable":true}"#)
        let tugBlocked = try ggDecode(TugUserRow.self, #"{"id":"u","capable":true,"game_blocked":true}"#)
        #expect(tugOpen.canBeChallenged && !tugBlocked.canBeChallenged)
        let alOpen = try ggDecode(AlkkagiLobbyUser.self, #"{"id":"u","capable":true}"#)
        let alBlocked = try ggDecode(AlkkagiLobbyUser.self, #"{"id":"u","capable":true,"game_blocked":true}"#)
        #expect(alOpen.canBeChallenged && !alOpen.isGameBlocked)
        #expect(!alBlocked.canBeChallenged && alBlocked.isGameBlocked)
    }

    @Test("일일 미션 blocked — [받기] 없음 · 받을 수 · 루비에서 뺌 · 새 날에도 막힘 그대로 · 칸 없으면 거짓")
    func dailyMissionBlocked() throws {
        let status = try ggDecode(DailyMissionStatus.self, #"""
        {"kst_day":"2026-12-08","reset_at_ms":2000,"claimable_count":1,"claimable_ruby":5,
         "missions":[{"key":"daily_gomoku","game":"gomoku","title":"오목 한 판 하기","reward":5,"target":1,"progress":1,
                      "achieved":true,"claimed":false,"sort":10,"blocked":true},
                     {"key":"daily_chess","game":"chess","title":"체스 한 판 하기","reward":5,"target":1,"progress":1,
                      "achieved":true,"claimed":false,"sort":20},
                     {"key":"daily_flappy","game":"flappy","title":"플래피 한 판","reward":5,"target":1,"progress":1,
                      "achieved":true,"claimed":true,"sort":30,"blocked":true}]}
        """#)
        let gomoku = try #require(status.mission("daily_gomoku"))
        #expect(gomoku.blocked && gomoku.row.isClaimable && !gomoku.isClaimable, "막힌 줄은 채웠어도 [받기] 없음")
        #expect(status.mission("daily_chess")?.blocked == false, "칸이 없으면 거짓")
        #expect(status.mission("daily_flappy")?.row.claimed == true, "막히기 전에 받은 줄은 받음 그대로")
        #expect(status.claimable(serverNowMs: 1000).map(\.key) == ["daily_chess"])
        #expect(status.claimableCount(serverNowMs: 1000) == 1)
        #expect(status.claimableRuby(serverNowMs: 1000) == 5)
        #expect(status.rows(serverNowMs: 3000).first { $0.key == "daily_gomoku" }?.blocked == true, "새 날 모양에도 막힘은 지금의 사실")
    }
}
