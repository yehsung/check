@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 12-18 기능 조사 17번 · 대표 #d_wqMeLLwyqyGx "지금 하기"〕 미션 화면에서 아직 안 한 줄을 누르면 그 게임 · 할 일로 바로 간다.
/// 목적지 표 = 맥 0.4.8 `MissionDestination` · 안드로이드 판 16 `MissionDestinations.kt`(7961a56ac). 판정은 `#if os(iOS)` 밖
/// (`MeMissionDestination.swift`)이라 값으로 재고, 줄 배선 · 지금 탭 스크롤은 소스 계약(주석 걷기 · 공백 지움)으로 본다.
@MainActor
@Suite("1.0.27 — 미션 줄 → 그 게임 · 할 일(17번)", .serialized)
struct V1027MissionGoTests {
    private static let allOpen: (GameSwitchKey) -> Bool = { _ in true }

    // MARK: - 표(순수)

    @Test("일일 — 폰 미니게임은 그 게임 · 1:1 은 대기실 · 내린 게임 · 폰에 없는 게임 · 모르는 키는 없음")
    func dailyTable() {
        func go(_ game: String) -> MeMissionDestination? {
            MeMissionDestination.daily(game: game, state: .inProgress, isOpen: Self.allOpen)
        }
        for kind in MiniGameKind.allCases {
            let expected: MeMissionDestination? = kind.isPhoneSupported && !GamesTakedown.hidesSolo(kind) ? .game(.miniGame(kind)) : nil
            #expect(go(kind.rawValue) == expected, "\(kind.rawValue)")
        }
        // 기준선: 지금 켜진 혼자 넷은 연다(내림 목록이 바뀌어도 이 넷은 폰에 있다).
        #expect(go("timing_bar") == .game(.miniGame(.timingBar)) && go("flappy") == .game(.miniGame(.flappy)))
        #expect(go("tetris") == .game(.miniGame(.tetris)) && go("crossy") == .game(.miniGame(.crossy)))
        let duels: [(String, GamesDestination)] = [
            ("gomoku", .gomoku), ("chess", .chess), ("tetris_duel", .tetrisDuel), ("rummy", .rummy), ("reversi", .reversi),
            ("mahjong", .mahjong), ("crossy_duel", .crossyDuel), ("alkkagi", .alkkagi), ("yut", .yut), ("tug", .tug),
        ]
        #expect(MeMissionDestination.duelGames.count == 10, "맥 duelGames 와 같은 열 개")
        for (game, destination) in duels {
            let expected: MeMissionDestination? = GamesTakedown.hides(game) ? nil : .game(destination)
            #expect(go(game) == expected, "\(game)")
        }
        // 지금 판의 내림(윷 · 줄 · 언덕 · 탱크)은 누를 수 없다 — 이 빌드엔 없는 게임이다.
        if GamesTakedown.hides(GameBlockKey.yut) { #expect(go("yut") == nil && go("tug") == nil) }
        if GamesTakedown.hides(GameBlockKey.hill) { #expect(go("hill") == nil) }
        // 〔12-18 탱크 1:1〕 'tank' 키는 1:1 몫으로 열렸지만 혼자 하는 탱크는 `hiddenSolo` 로 숨는다 — 미션 줄도 열지 않는다.
        if GamesTakedown.hidesSolo(.tank) { #expect(go("tank") == nil) }
        // 맥 표에 없는 1:1 · 모르는 키 · 빈 글자는 없음.
        for game in ["hill_duel", "bump_soccer", "daily_gomoku", "poke", "", "omok"] { #expect(go(game) == nil, "\(game)") }
    }

    @Test("도전 — 할 일은 지금 탭 · 미니게임은 게임 탭 첫 화면 · 오목/체스/알까기는 대기실 · 찌르기 · 근무 · 모르는 키는 없음")
    func achievementTable() {
        func go(_ key: String) -> MeMissionDestination? {
            MeMissionDestination.achievement(key: key, state: .inProgress, isOpen: Self.allOpen)
        }
        #expect(go("todo10") == .todos && go("todo100") == .todos)
        #expect(go("minigame10") == .gamesHome && go("minigame_play50") == .gamesHome)
        #expect(go("gomoku1") == .game(.gomoku) && go("gomoku_win10") == .game(.gomoku))
        #expect(go("chess5") == .game(.chess))
        #expect(go("alkkagi1") == .game(.alkkagi))
        // 찌르기 계열(콕 10 · 50 · 100 · 울트라 5)은 폰에서 못 한다 — 맥 표에는 있어도 폰은 누름 없음.
        for key in ["poke10", "poke50", "poke100", "ultra5"] { #expect(go(key) == nil, "\(key) 가 눌린다") }
        // 근무 · 연속 · 팀 · 주간 · 폰 · 캐릭터 · 모르는 키.
        for key in ["work100", "streak7", "team3", "weekly20", "phone1", "dev_aing", "reversi1", "", "x"] {
            #expect(go(key) == nil, "\(key)")
        }
    }

    @Test("받을 수 있는 줄 · 받은 줄은 누름 없음([받기] 그대로) — 일일 · 도전 둘 다")
    func onlyInProgressRowsOpen() {
        for state in [AchievementStatus.RowState.claimable, .claimed] {
            #expect(MeMissionDestination.daily(game: "gomoku", state: state, isOpen: Self.allOpen) == nil)
            #expect(MeMissionDestination.daily(game: "timing_bar", state: state, isOpen: Self.allOpen) == nil)
            #expect(MeMissionDestination.achievement(key: "todo10", state: state, isOpen: Self.allOpen) == nil)
            #expect(MeMissionDestination.achievement(key: "minigame10", state: state, isOpen: Self.allOpen) == nil)
            #expect(MeMissionDestination.achievement(key: "chess5", state: state, isOpen: Self.allOpen) == nil)
        }
        // 기준선: 같은 줄이 진행 중이면 열린다.
        #expect(MeMissionDestination.daily(game: "gomoku", state: .inProgress, isOpen: Self.allOpen) == .game(.gomoku))
    }

    @Test("서버가 끈 게임은 없음 — 그 게임 키만(1:1 테트리스를 꺼도 혼자 테트리스는 연다) · 할 일 · 게임 탭은 스위치와 상관없음")
    func switchedOffGamesHaveNoDestination() {
        let off: Set<GameSwitchKey> = [.gomoku, .tetrisDuel, .timingBar]
        let isOpen: (GameSwitchKey) -> Bool = { !off.contains($0) }
        #expect(MeMissionDestination.daily(game: "gomoku", state: .inProgress, isOpen: isOpen) == nil)
        #expect(MeMissionDestination.daily(game: "tetris_duel", state: .inProgress, isOpen: isOpen) == nil)
        #expect(MeMissionDestination.daily(game: "timing_bar", state: .inProgress, isOpen: isOpen) == nil)
        #expect(MeMissionDestination.daily(game: "tetris", state: .inProgress, isOpen: isOpen) == .game(.miniGame(.tetris)))
        #expect(MeMissionDestination.daily(game: "chess", state: .inProgress, isOpen: isOpen) == .game(.chess))
        #expect(MeMissionDestination.achievement(key: "gomoku1", state: .inProgress, isOpen: isOpen) == nil)
        #expect(MeMissionDestination.achievement(key: "todo10", state: .inProgress, isOpen: { _ in false }) == .todos)
        #expect(MeMissionDestination.achievement(key: "minigame10", state: .inProgress, isOpen: { _ in false }) == .gamesHome)
    }

    // MARK: - 스토어 · 라우터

    @Test("스토어 — 스위치 값을 읽고 · 열면 그 탭을 고르고 경로를 비운 뒤 쌓는다 · 할 일은 지금 탭 스크롤 부탁 · 꺼진 게임은 첫 화면 + 안내")
    func storeOpensThroughTheGamesEntrance() async {
        let harness = GamesHarness(label: "mission-go")
        await harness.signIn()
        let me = harness.model.me
        let games = harness.games
        let router = harness.model.context.router
        let gomokuRow = AchievementStatus.Mission(key: "gomoku1", series: "gomoku", title: "오목 한 판", reward: 10, target: 1)
        let gomokuDaily = DailyMissionStatus.Mission(game: "gomoku", row: AchievementStatus.Mission(key: "daily_gomoku", title: "오목 한 판 하기", reward: 5))
        let pokeRow = AchievementStatus.Mission(key: "poke10", series: "poke", title: "콕 찌르기 10회", reward: 5, target: 10)
        #expect(me.missionDestination(achievement: gomokuRow) == .game(.gomoku))
        #expect(me.missionDestination(daily: gomokuDaily) == .game(.gomoku))
        #expect(me.missionDestination(achievement: pokeRow) == nil)

        // 게임: 게임 탭 + 경로 하나(그 칸 목적지).
        router.selectTab(.me)
        router.push(MeDestination.missions, on: .me)
        #expect(games.missionStep(for: .chess) == .push(.chess))
        me.openMission(.game(.chess))
        #expect(router.selectedTab == .games)
        #expect(router.path(for: .games).count == 1, "그 게임 하나만 쌓여야 한다")
        #expect(router.path(for: .me).count == 1, "나 탭 경로는 그대로(돌아오면 미션 화면)")

        // 게임 탭 첫 화면: 경로를 비운다.
        router.selectTab(.me)
        me.openMission(.gamesHome)
        #expect(router.selectedTab == .games && router.path(for: .games).isEmpty)

        // 할 일: 지금 탭 + 스크롤 부탁(한 번만 꺼낸다).
        router.selectTab(.me)
        let now = harness.model.now
        let serial = now.todoFocusSerial
        me.openMission(.todos)
        #expect(router.selectedTab == .now && router.path(for: .now).isEmpty)
        #expect(now.todoFocusSerial == serial &+ 1)
        #expect(now.consumeTodoFocus() && !now.consumeTodoFocus(), "부탁은 한 번만 꺼낸다")

        // 그 사이 서버가 끈 게임: 줄은 더 눌리지 않고, 이미 눌렸으면 첫 화면 + 쉬는 중 안내.
        harness.server.setDefault("game_switches", json: #"{"v":1,"off":["gomoku"],"keys":[]}"#)
        await harness.model.context.gameSwitches.refresh(force: true)
        #expect(await baseWaitUntil { harness.model.context.gameSwitches.isOff(.gomoku) })
        #expect(me.missionDestination(achievement: gomokuRow) == nil)
        #expect(me.missionDestination(daily: gomokuDaily) == nil)
        games.duelInviteNotice = nil
        router.selectTab(.me)
        me.openMission(.game(.gomoku))
        #expect(router.selectedTab == .games && router.path(for: .games).isEmpty)
        #expect(games.duelInviteNotice == GameSwitchText.off, "안내 한 줄이 없다")
        await harness.tearDown()
    }

    // MARK: - 화면 배선(소스 계약)

    @Test("화면 — 두 줄이 같은 수정자를 달고 · 새 표시 없이 힌트 '하러 가기' · 지금 탭이 할 일로 스크롤 · 게임 입구는 칸 막힘을 지난다")
    func viewContracts() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        #expect(MeText.missionOpenHint == "하러 가기", "안드로이드 `MissionOpenText.clickLabel` 과 같은 글")
        #expect(try code("Me/MeDailyMissionViews.swift")
            .contains(".modifier(MeMissionRowOpens(destination:store.missionDestination(daily:mission),store:store))"))
        let achievement = try code("Me/MeAchievementViews.swift")
        #expect(achievement.contains(".modifier(MeMissionRowOpens(destination:store.missionDestination(achievement:mission),store:store))"))
        // 수정자 몸: 누름 · 단추 성질 · 힌트 · 보이스오버 동작만 — 기호(›)나 새 글을 그리지 않는다.
        let start = try #require(achievement.range(of: "structMeMissionRowOpens:ViewModifier{"))
        let end = try #require(achievement.range(of: "structMeCharacterClaimButton", range: start.upperBound..<achievement.endIndex))
        let modifier = String(achievement[start.lowerBound..<end.lowerBound])
        #expect(modifier.contains(".onTapGesture{store.openMission(destination)}"))
        #expect(modifier.contains(".accessibilityAddTraits(.isButton)") && modifier.contains(".accessibilityHint(Text(MeText.missionOpenHint))"))
        #expect(!modifier.contains("chevron") && !modifier.contains("Image(") && !modifier.contains("Text(MeText.missionOpenHint).font"),
                "새 표시를 그린다")
        let nowTab = try code("Now/NowTab.swift")
        #expect(nowTab.contains(".task(id:store.todoFocusSerial){guardstore.consumeTodoFocus()else{return}"))
        #expect(nowTab.contains("proxy.scrollTo(NowTab.todoSectionID,anchor:.center)"))
        #expect(try code("Now/NowTodoSection.swift").contains(".id(NowTab.todoSectionID)"))
        let entrance = try code("Me/MeMissionDestination.swift")
        #expect(entrance.contains("guardtile.refusal==nilelse{return.popToRoot}"), "다른 판이 흐를 때 칸 막힘을 지나지 않는다")
    }
}
