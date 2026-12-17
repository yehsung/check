@testable import CheckCore
import Foundation
import Testing

// 그룹 게임 잠그기(GGL v2 · 12-11 "막은 그룹 사람끼리만") 공용 코어 — 계약 `.claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md` §6 ·
// 대표 #d_7cormrLxxfAD · #d_HrSigZXx2cNw. 맥 0.4.6 이 만들고 아이폰 1.0.25 가 가져간다(세 기기 같은 글자).

private func ggDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

@Suite("그룹 게임 잠그기 v2 — 키 · 글자 규칙(세 기기 같은 글)")
struct GroupGameBlocksRulesTests {
    @Test("키 열둘(함께 하는 판이 있는 게임만) · 차례 · 이름 · 혼자뿐인 키는 모르는 키 · 판/방 이름 접기")
    func keysOrderAndFolding() {
        #expect(GameBlockKey.ordered.map(\.key) == [
            "tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong", "yut", "tug", "hill", "bump_soccer", "tank",
        ])
        #expect(GameBlockKey.ordered.map(\.name) == [
            "테트리스", "길건너 아잉이", "오목", "체스", "아잉 뒤집기", "알까기", "아잉 큐브", "마작",
            "아잉 윷놀이", "아잉 줄다리기", "언덕 드라이브", "박치기 축구", "아잉 탱크",
        ])
        // 12-18: 탱크는 1:1(tank_duel)이 생겨 고를 수 있는 키가 됐다(#d_n2D4WxXkAbNo) — 혼자 판도 같은 키를 쓴다.
        for solo in ["timing_bar", "flappy"] {
            #expect(GameBlockKey.name(solo) == nil, "\(solo) 는 혼자뿐이라 고를 수 없다(v2)")
        }
        #expect(GameBlockKey.keyOf("daily_tetris_duel") == "tetris")
        #expect(GameBlockKey.keyOf("crossy_duel") == "crossy")
        #expect(GameBlockKey.keyOf("bump_soccer") == "bump_soccer", "가운데 밑줄은 건드리지 않는다")
        #expect(GameBlockKey.name("chess") == "체스")
        #expect(GameBlockKey.name("future_game") == nil, "모르는 키는 무시")
    }

    @Test("정규화 — all 이면 all 하나 · 아는 키만(혼자뿐인 키 뺌) · 겹침 하나 · 차례 · 없음은 빈 목록")
    func normalizedAndCovers() {
        #expect(GameBlockKey.normalized(nil) == [])
        #expect(GameBlockKey.normalized([]) == [])
        #expect(GameBlockKey.normalized(["chess", "all", "gomoku"]) == ["all"])
        #expect(GameBlockKey.normalized(["chess", "zzz", "tetris", "chess", "flappy", "tank"]) == ["tetris", "chess", "tank"])
        #expect(GameBlockKey.covers(["all"], game: "future_game"), "모두 막기는 앞으로 더해질 게임까지")
        #expect(GameBlockKey.covers(["tetris"], game: "tetris_duel"))
        #expect(!GameBlockKey.covers(["tetris"], game: "chess"))
        #expect(!GameBlockKey.covers(["flappy"], game: "flappy"), "혼자뿐인 키는 막지 않는다")
        #expect(!GameBlockKey.covers(nil, game: "chess"), "칸이 없으면(꺼짐) 막지 않는다")
    }

    @Test("까닭 한 줄 — 한 그룹이면 '○○ 그룹 사람끼리는…' · '그룹'으로 끝나는 이름 · 둘 이상 · 가림 · 없음은 이름 없는 글")
    func pairReasonLines() {
        #expect(GameBlockText.pairReason(teamNames: ["소마"]) == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(GameBlockText.pairReason(teamNames: ["개발 그룹"]) == "개발 그룹 사람끼리는 할 수 없는 게임이에요", "'그룹 그룹' 겹침을 피한다")
        #expect(GameBlockText.pairReason(teamNames: ["소마", "둘째"]) == GameBlockText.blockedFallback,
                "둘 이상이면 상대와 함께 든 그룹이 어느 것인지 앱은 모른다")
        #expect(GameBlockText.pairReason(teamNames: [nil]) == GameBlockText.blockedFallback)
        #expect(GameBlockText.pairReason(teamNames: ["  "]) == GameBlockText.blockedFallback, "빈 이름은 모르는 이름")
        #expect(GameBlockText.pairReason(teamNames: []) == GameBlockText.blockedFallback)
        #expect(GameBlockText.blockedFallback == "같은 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(GameBlockText.targetBlocked == GameBlockText.blockedFallback, "옛 이름이 와도 같은 글")
        #expect(GameBlockText.lobbyUserBlocked == "이 게임 못 함")
    }

    @Test("가입 전 한 줄 · 설정 요약 · 설정 안내 글(대표 카드 #d_HrSigZXx2cNw)")
    func preJoinSummaryAndNotes() {
        #expect(GameBlockText.preJoinLine(nil) == nil)
        #expect(GameBlockText.preJoinLine(["zzz", "flappy"]) == nil, "모르는 키 · 혼자뿐인 키뿐이면 줄 없음")
        #expect(GameBlockText.preJoinLine(["chess", "gomoku"]) == "오목·체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["chess", "gomoku", "tetris", "reversi"])
                == "테트리스·오목·체스 외 1개는 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["all"]) == "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요")
        // 조사는 마지막 이름의 받침을 따른다(12-12 — 전에는 늘 '는'이라 "오목는" · "마작는").
        #expect(GameBlockText.preJoinLine(["gomoku"]) == "오목은 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["chess"]) == "체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["mahjong", "chess"]) == "체스·마작은 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["tetris", "crossy", "gomoku"]) == "테트리스·길건너 아잉이·오목은 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["tetris", "crossy", "gomoku", "chess"])
                == "테트리스·길건너 아잉이·오목 외 1개는 이 그룹 사람끼리 할 수 없어요", "'외 N개'는 늘 '는'")
        #expect(GameBlockText.settingsSummary(["chess", "gomoku"]) == "오목 · 체스")
        #expect(GameBlockText.settingsSummary(["all"]) == "모든 게임을 막아 두었어요")
        #expect(GameBlockText.settingsSummary([]) == "막은 게임이 없어요")
        #expect(GameBlockText.settingsLeaderNote
                == "고른 게임은 이 그룹 사람끼리 1:1 · 대기방에서 함께 할 수 없어요. 혼자 · 컴퓨터 상대 · 다른 사람과는 할 수 있어요. 하던 판은 끝까지 해요.")
        #expect(GameBlockText.settingsMemberNote == "그룹장 · 부그룹장이 고른 게임은 이 그룹 사람끼리 할 수 없어요.")
    }

    @Test("내 그룹들이 막은 게임 한 값 — 스위치가 꺼지면 늘 없음 · 막은 것 없는 그룹은 뺀다 · 막은 그룹 이름 · all")
    func gameBlocksValue() {
        let groups = [
            GameBlocks.Group(name: "하나", keys: ["tetris", "chess"]),
            GameBlocks.Group(name: "빈", keys: []),
            GameBlocks.Group(name: nil, keys: ["chess"]),
            GameBlocks.Group(name: "모두", keys: ["all"]),
        ]
        #expect(GameBlocks.of(switchOn: false, groups: groups) == .none)
        #expect(GameBlocks.of(switchOn: true, groups: []) == .none)
        #expect(GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "빈", keys: nil)]) == .none)
        let on = GameBlocks.of(switchOn: true, groups: groups)
        #expect(on.any && on.groups.map(\.name) == ["하나", nil, "모두"])
        #expect(on.blockingGroupNames("daily_tetris_duel") == ["하나", "모두"])
        #expect(on.blockingGroupNames("gomoku") == ["모두"])
        #expect(on.pairReason("gomoku") == "모두 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(on.pairReason("chess") == GameBlockText.blockedFallback, "셋이 막았으면 이름 없는 글")
        let one = GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: ["gomoku"])])
        #expect(one.pairReason("gomoku") == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(one.pairReason("chess") == GameBlockText.blockedFallback, "아직 모르는 막힘(서버만 앎)은 이름 없는 글")
        #expect(!GameBlocks.none.any && GameBlocks.none.blockingGroupNames("gomoku").isEmpty)
    }

    @Test("거절 고리 — game_blocked 글만 이름 붙은 까닭으로 · 다시 읽기를 부른다 · 다른 글은 그대로 · 받은 신청 까닭은 다시 읽기 없음")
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
        blocks = .of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: ["gomoku"])])
        #expect(hook.resolve(GameBlockText.blockedFallback, game: "gomoku") == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(reloads == 2)
        #expect(hook.pairReason("gomoku") == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(reloads == 2, "받은 신청 까닭은 다시 읽지 않는다")
    }

    @Test("들기 전 한 줄 — 열두 게임 이름 하나씩: 받침 있는 '오목' · '마작'만 '은', 나머지는 '는'")
    func preJoinParticlePerGame() {
        let withFinal: Set<String> = ["gomoku", "mahjong"]
        for (key, name) in GameBlockKey.ordered {
            let particle = withFinal.contains(key) ? "은" : "는"
            #expect(GameBlockText.preJoinLine([key]) == "\(name)\(particle) 이 그룹 사람끼리 할 수 없어요", "\(key)")
        }
    }

    @Test("조사 고르기 — 한글 받침 · 숫자 소리 · 로마자 · 빈 글")
    func koreanParticleRules() {
        #expect(KoreanParticle.topic("오목") == "은")
        #expect(KoreanParticle.topic("체스") == "는")
        #expect(KoreanParticle.topic("언덕 드라이브") == "는")
        #expect(KoreanParticle.object("마작") == "을")
        #expect(KoreanParticle.object("알까기") == "를")
        #expect(KoreanParticle.subject("박치기 축구") == "가")
        #expect(KoreanParticle.subject("달") == "이", "ㄹ 받침도 받침")
        #expect(KoreanParticle.topic("오목 ") == "은", "끝 빈칸은 떼고 본다")
        let digits = ["0": "이", "1": "이", "2": "가", "3": "이", "4": "가", "5": "가", "6": "이", "7": "이", "8": "이", "9": "가"]
        for (d, particle) in digits {
            #expect(KoreanParticle.subject("v0.4.\(d)") == particle, "v0.4.\(d)")
        }
        #expect(KoreanParticle.subject("v0.4.10") == "이", "10 = 십")
        #expect(KoreanParticle.topic("ABC") == "는")
        #expect(KoreanParticle.topic("") == "는")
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
        #expect(!odd.teamGameBlocks && odd.teamPhoto && odd.teamChatHide && odd.groupsUI, "boolean 아닌 값이 부트를 버리지 않는다")
        let all = try gates(mode: "group", #"{"team_game_blocks":true,"team_photo":true,"chat_group_format":true,"team_chat_hide":true}"#)
        #expect(all.teamGameBlocks && all.teamPhoto && all.chatGroupFormat && all.teamChatHide, "CodingKeys · init 세 곳 모두")
        #expect(!GroupGates.legacy.teamGameBlocks)
        #expect(AppBootstrap.Features(teamGameBlocks: true).teamGameBlocks == true)
    }

    @Test("team_mine — 꺼짐(칸 없음) = nil · 켜짐 = teams[].game_blocks · requests_out[].game_blocks · v1 blocked_games 는 읽지 않는다")
    func teamMine() throws {
        let off = try ggDecode(GroupList.self, #"{"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"하나"}],"requests_out":[]}"#)
        #expect(off.groups.first?.gameBlocks == nil)
        #expect(GameBlocks.of(switchOn: true, groups: off.gameBlockGroups) == .none)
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
        #expect(on.gameBlockGroups.map(\.name) == ["하나", nil])
        let blocks = GameBlocks.of(switchOn: true, groups: on.gameBlockGroups)
        #expect(blocks.pairReason("gomoku") == "하나 그룹 사람끼리는 할 수 없는 게임이에요", "이름은 내 그룹 줄에서")
        #expect(blocks.pairReason("chess") == GameBlockText.blockedFallback, "v1 blocked_games(chess)는 이름 재료가 아니다")
        // game_blocks 가 배열이 아니어도 team_mine 전체는 산다.
        let odd = try ggDecode(GroupList.self, #"{"status":"ok","teams":[{"team_id":"t1","game_blocks":"gomoku"}],"blocked_games":{"x":1}}"#)
        #expect(odd.groups.first?.gameBlocks?.keys == [])
    }

    @Test("미리보기 · 공개 목록 — 켜짐일 때 game_blocks · 꺼짐 nil")
    func previewAndPublicList() throws {
        let preview = try ggDecode(GroupPreviewResponse.self,
                                   #"{"status":"ok","team":{"name":"하나","member_count":3,"game_blocks":["chess","gomoku"]}}"#)
        #expect(preview.team?.gameBlocks?.keys == ["chess", "gomoku"])
        #expect(GameBlockText.preJoinLine(preview.team?.gameBlocks?.keys) == "오목·체스는 이 그룹 사람끼리 할 수 없어요")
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

    @Test("거절 글 — game_blocked 는 이름 없는 글(스토어 고리가 그룹 이름으로 바꿈) · 옛 target_game_blocked 도 같은 글")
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

    @Test("일일 미션 — v2 는 잠그지 않는다: 옛 blocked 칸이 와도 [받기] · 받을 수 · 루비 그대로")
    func dailyMissionNotBlocked() throws {
        let status = try ggDecode(DailyMissionStatus.self, #"""
        {"kst_day":"2026-12-08","reset_at_ms":2000,"claimable_count":2,"claimable_ruby":10,
         "missions":[{"key":"daily_gomoku","game":"gomoku","title":"오목 한 판 하기","reward":5,"target":1,"progress":1,
                      "achieved":true,"claimed":false,"sort":10,"blocked":true},
                     {"key":"daily_chess","game":"chess","title":"체스 한 판 하기","reward":5,"target":1,"progress":1,
                      "achieved":true,"claimed":false,"sort":20}]}
        """#)
        let gomoku = try #require(status.mission("daily_gomoku"))
        #expect(gomoku.isClaimable, "막은 게임 줄도 채웠으면 받는다(대표 #d_HrSigZXx2cNw)")
        #expect(status.claimable(serverNowMs: 1000).map(\.key) == ["daily_gomoku", "daily_chess"])
        #expect(status.claimableCount(serverNowMs: 1000) == 2)
        #expect(status.claimableRuby(serverNowMs: 1000) == 10)
    }
}
