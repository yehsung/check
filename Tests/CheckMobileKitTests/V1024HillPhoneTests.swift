import AppKit
@testable import CheckCore
import CheckMobileShared
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 아잉 언덕 드라이브 — 폰 판(1.0.24 후보 · 가지 ios-hill-1206 · 대표 #d_BUsrA9tavC4Q).
//
// 무엇을 재나(설계서 SPEC-v0.1 §5.3 · §6.3, phone-minigame.md §11 A~E):
//   A 문 · 딥링크: 폰 목록 맨 끝 · games/hill 이 언덕 화면으로 간다(대조: 다른 넷은 그대로).
//   B 페달 굳음: 정지 · 장면 내림 · 화면 닫기 · 결과 진입 · 버리기에서 **둘 다 놓인다** — 놓인 뒤 판이 실제로 가속을 안 받는다.
//   C 단위 글자: 언덕만 "1,985 m", 같은 숫자의 다른 게임은 "1985점"(비교 기준이 다른 짝).
//   D 정지 정책 · 확정: [그만두기] · 화면 닫기가 **그때까지 간 실제 거리**로 한 번 제출한다.
//   E 커피 햅틱 · 출발 · 화면 켜 두기 · 서버 하한.
//   F 그림 증거(ImageRenderer): 시작 · 달리는 중 · 결과 · 페달 누름 × 라이트 · 다크 — 픽셀을 센다.
//
// ★ 시험은 "불렀다" 가 아니라 **결과**를 잰다: 페달은 엔진의 `gasHeld` 와 실제 차 속도로, 단위는 글자 그대로, 그림은 픽셀 수로.

private let hillDay = HillCourse.seed(year: 2026, month: 12, day: 6)

/// 서울 날짜 한낮(코스 씨앗 시험용).
private func seoulNoon(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: HillCourse.timeZoneIdentifier)!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

/// 단순 운전 로봇(손맛 시험이 아니다 — 맥 그림 증거의 로봇과 같은 규칙): 땅에서는 앞이 35° 넘게 들리면 떼고,
/// 공중에서는 기울기를 바로 세운다. 페달은 **구동기의 공개 길**(`setHillPedal`)로만 밟는다.
@MainActor
private func hillRobot(_ controller: GamesPlayController) {
    var a = controller.hill.car.a
    if a >= HillFixed.turn / 2 { a -= HillFixed.turn }
    let degrees = Double(a) * 360 / Double(HillFixed.turn)
    let gas: Bool
    let brake: Bool
    if controller.hill.car.airborne {
        gas = degrees < -12
        brake = degrees > 12
    } else {
        gas = degrees < 35
        brake = false
    }
    controller.setHillPedal(.gas, pressed: gas)
    controller.setHillPedal(.brake, pressed: brake)
}

@Suite("언덕 드라이브 — 폰 판(문 · 페달 · 글자 · 정책)")
@MainActor
struct V1024HillPhoneTests {
    private static let start = MobileClock.demoInstant
    private static let ok = #"{"status":"ok","best_score":55,"plays":4,"improved":true}"#

    // MARK: A 문 · 딥링크

    @Test("문: 폰 목록 맨 끝에 언덕 · 딥링크 games/hill 이 언덕 화면으로 간다(대조: 다른 넷은 제자리)")
    func gateAndRoute() throws {
        // 1.0.25 합치기: 언덕 뒤에 아잉 탱크가 붙었다 — 언덕은 다섯째 자리 그대로다(앞 넷도 제자리).
        #expect(MiniGameKind.phoneCases == [.timingBar, .flappy, .tetris, .crossy, .hill, .tank])
        #expect(MiniGameKind.hill.isPhoneSupported)
        let route = try #require(AingRoute(path: "games/hill"), "언덕 딥링크가 파싱되지 않는다")
        #expect(route == .miniGame(.hill))
        #expect(AingRoute(url: route.url) == route, "URL 왕복이 안 맞는다")
        let harness = GamesHarness(label: "hill-route")
        // 〔12-12 내림〕 내린 동안은 링크가 게임 고르기 첫 화면에 선다(`GamesTakedown` — 목록에서 빼면 다시 언덕 화면).
        #expect(harness.games.routeStep(for: route) == (GamesTakedown.hides(GameBlockKey.hill) ? .popToRoot : .push(.miniGame(.hill))),
                "언덕 딥링크가 다른 화면으로 갔다")
        #expect(harness.games.routeStep(for: .miniGame(.crossy)) == .push(.miniGame(.crossy)))
        #expect(harness.games.routeStep(for: .miniGame(.timing)) == .push(.miniGame(.timingBar)))
        // 데모 순위 한 쌍(오늘 · 역대)이 데모 장면 'games' 에 닿는다 — 데모 모드에서 언덕 화면이 빈 순위로 열리지 않게.
        // (역대 ≥ 오늘 · 날짜 규칙은 `V1016RankingsAllTimeTests.demoFixtures` 가 phoneCases 전부에 대해 잰다.)
        let fixtures = MobileDemoFixtures.load()
        for key in ["rpc.minigame_board", "rpc.minigame_alltime_board"] {
            let entry = try #require(fixtures.entries.first { $0.key == key && $0.scenario == "games" && $0.needle == "hill" },
                                     "\(key)@hill 데모 픽스처가 없다")
            let rows = try #require(try JSONSerialization.jsonObject(with: entry.data) as? [[String: Any]])
            #expect(rows.count >= 3, "\(key)@hill 줄이 너무 적다")
            #expect(rows.allSatisfy { ($0["best_score"] as? Int).map { $0 > 0 && $0 <= MiniGameKind.hill.maxScore } ?? false })
        }
    }

    // MARK: B 페달 굳음

    @Test("페달로 출발: 시작 전 가속을 밟으면 판이 켜지고(onStarted 한 번) 코스는 **오늘** 날짜다 — 열 때 날짜가 어제여도")
    func pedalStartsTodaysCourse() {
        let yesterday = seoulNoon(2026, 12, 5)
        let today = seoulNoon(2026, 12, 6)
        let controller = GamesPlayController(kind: .hill, seed: 1, today: yesterday)
        controller.courseDate = { today }
        #expect(controller.hill.seed == HillCourse.seed(for: yesterday), "전제: 열 때 코스는 어제다(비교 기준이 다르다)")
        var started = 0
        controller.onStarted = { started += 1 }
        let taps = controller.tapSerial
        controller.setHillPedal(.gas, pressed: true)
        #expect(controller.isPlaying && controller.hill.phase == .running)
        #expect(controller.hill.seed == hillDay, "출발하는 순간 오늘 코스로 맞추지 않았다")
        #expect(started == 1)
        // 달리는 중 브레이크 · 가속을 바꿔도 새 판이 아니다.
        controller.setHillPedal(.brake, pressed: true)
        controller.setHillPedal(.gas, pressed: false)
        #expect(started == 1, "페달을 바꿀 때마다 판 시작을 알렸다 → 토큰을 또 받는다")
        #expect(controller.hill.brakeHeld && !controller.hill.gasHeld)
        #expect(controller.tapSerial == taps, "페달 누름이 햅틱을 울린다(설계서 §5.3 — 연속 입력이라 시끄럽다)")
    }

    @Test("정지: 밟은 채 얼면 둘 다 놓이고, 언 동안 누름은 버리고, 풀린 뒤에도 **다시 밟기 전엔** 차가 가속을 안 받는다")
    func freezeReleasesAndStaysReleased() {
        let controller = GamesPlayController(kind: .hill, seed: 2, today: seoulNoon(2026, 12, 6))
        controller.setHillPedal(.gas, pressed: true)
        controller.setHillPedal(.brake, pressed: true)
        var now = gamesDrive(controller, from: Self.start, frames: 60)
        #expect(controller.hill.gasHeld && controller.hill.brakeHeld, "전제: 둘 다 밟혀 있다")

        controller.setPauseState(.paused)
        #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "정지가 페달을 안 놓았다")
        controller.setHillPedal(.gas, pressed: true)
        #expect(!controller.hill.gasHeld, "언 판이 누름을 받았다")
        controller.setPauseState(.resuming(MiniGamePauseState.countdownStart))
        controller.setHillPedal(.gas, pressed: true)
        #expect(!controller.hill.gasHeld, "3-2-1 동안 누름을 받았다")
        controller.setPauseState(.none)
        #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "풀자마자 눌린 채로 돌아왔다")

        // 결과로 잰다 — **구동기의 길**(`tick` · `setHillPedal`)로만(검토 12-06: 엔진 사본을 직접 밟던 비교는 페달 길을 안 지났다).
        // ① 풀린 뒤 2초: 손가락은 아직 페달 위라고 치고 아무 신호도 안 보낸다 → 차는 놓인 채로 간다(거의 안 간다).
        // ② 손을 뗐다가 다시 밟고 같은 2초 → 차가 간다. 같은 판 · 같은 시간 · 다른 입력(기준이 다른 짝).
        now = now.addingTimeInterval(1)
        controller.tick(at: now)
        let beforeCoast = controller.hill.car.maxX
        now = gamesDrive(controller, from: now, frames: 120)
        let coasted = controller.hill.car.maxX - beforeCoast
        #expect(!controller.hill.gasHeld, "손 뗀 차가 혼자 가속을 받는다")
        controller.setHillPedal(.gas, pressed: false)
        controller.setHillPedal(.brake, pressed: false)
        controller.setHillPedal(.gas, pressed: true)
        #expect(controller.hill.gasHeld, "다시 밟은 가속이 엔진에 안 닿았다")
        let beforeDrive = controller.hill.car.maxX
        now = gamesDrive(controller, from: now, frames: 120)
        let driven = controller.hill.car.maxX - beforeDrive
        #expect(controller.hill.phase == .running, "전제: 2초 밟는 동안 끝나지 않았다")
        #expect(driven > coasted + HillFixed.one,
                "다시 밟은 2초(\(driven))가 놓인 2초(\(coasted))보다 1 m 이상 더 가야 한다 — 페달 길이 차에 안 닿는다")
    }

    @Test("결과 진입: 넘어지는 걸음에 엔진이 둘 다 놓고, 결과 화면의 페달은 저장되지 않는다(다음 판에 남지 않는다)")
    func resultEntryReleases() {
        let controller = GamesPlayController(kind: .hill, seed: 3, today: seoulNoon(2026, 12, 6))
        var finished: [Int] = []
        controller.onFinished = { finished.append($0) }
        let overs = controller.gameOverSerial
        controller.setHillPedal(.gas, pressed: true)
        // 가속만 밟고 있으면 언젠가 뒤집힌다(맥 그림 증거의 '넘어짐' 장면과 같은 길).
        var now = gamesDrive(controller, from: Self.start, frames: 60 * 120) { $0.hill.phase != .running }
        #expect(controller.hill.phase != .running, "전제: 2분 안에 끝났다")
        #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "끝나는 걸음에 페달이 안 놓였다")
        #expect(controller.gameOverSerial == overs + 1, "게임오버 햅틱이 한 번이 아니다")
        now = gamesDrive(controller, from: now, frames: 4 * 60) { $0.hill.phase == .result }
        #expect(controller.hill.phase == .result)
        #expect(finished == [controller.hill.score], "결과가 한 번 · 그 거리로 알려지지 않았다")
        #expect(controller.hill.score > 0)
        controller.setHillPedal(.gas, pressed: true)
        #expect(!controller.hill.gasHeld, "결과 화면의 누름이 저장됐다")
        #expect(controller.hill.phase == .result, "결과 화면에서 페달이 새 판을 켰다(다시는 탭뿐이다)")
        controller.tap()
        #expect(controller.hill.phase == .ready && !controller.hill.gasHeld, "다시 탭이 시작 전 화면으로 안 갔다")
    }

    @Test("버리기 · [그만두기] · 놓기 한 줄: 셋 다 페달을 놓는다")
    func everyExitReleases() {
        for exit in 0..<3 {
            let controller = GamesPlayController(kind: .hill, seed: 4, today: seoulNoon(2026, 12, 6))
            controller.setHillPedal(.gas, pressed: true)
            gamesDrive(controller, from: Self.start, frames: 30)
            #expect(controller.hill.gasHeld, "전제")
            switch exit {
            case 0:
                #expect(controller.abandon())
                #expect(controller.hill.phase == .ready)
            case 1:
                let score = controller.score
                #expect(controller.endRound() == .confirmed(score))
                #expect(controller.hill.phase == .result && controller.hill.endReason == .quit)
            default:
                controller.releaseHillPedals()
                #expect(controller.hill.phase == .running, "놓기가 판을 끝냈다")
            }
            #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "출구 \(exit) 이 페달을 안 놓았다")
        }
    }

    // MARK: B · D 허브 경유(장면 내림 · 화면 닫기)

    private func harnessWithRound(_ label: String) async throws -> (GamesHarness, GamesPlayController) {
        let harness = GamesHarness(label: label)
        harness.server.setDefault("minigame_board", json: "[]")
        harness.server.setDefault("minigame_yesterday_winner", json: "[]")
        harness.server.setDefault("/rest/v1/profiles", json: #"[{"minigame_public":true}]"#)
        harness.server.setDefault("minigame_submit_score", json: Self.ok)
        gamesServeRoundTokens(harness, prefix: "tok")
        let gate = BaseGate()
        harness.hub.pauseSleep = { _ in await gate.wait() }
        await harness.signIn()
        harness.hub.openScreen(.hill)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-1" })
        let controller = try #require(harness.hub.controller)
        #expect(controller.kind == .hill)
        controller.setHillPedal(.gas, pressed: true)
        gamesDrive(controller, from: harness.clock.now, frames: 90)
        #expect(controller.score >= 1 && controller.hill.gasHeld, "전제: 밟은 채 1 m 넘게 갔다")
        return (harness, controller)
    }

    @Test("장면 내림(전화 · 제어 센터): 판이 얼고 페달이 놓인다 · 그동안 화면 켜 두기는 꺼진다")
    func sceneResignReleases() async throws {
        let (harness, controller) = try await harnessWithRound("hill-resign")
        #expect(harness.games.wantsIdleTimerDisabled, "달리는 언덕 판인데 화면 꺼짐을 안 막는다")
        harness.model.sceneWillResignActive()
        #expect(controller.isFrozen)
        #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "장면 내림이 페달을 안 놓았다")
        harness.model.sceneDidBecomeActive()
        #expect(!harness.games.wantsIdleTimerDisabled, "얼어 있는 판인데 화면을 켜 둔다")
        await harness.tearDown()
    }

    @Test("화면 닫기: 그때까지 간 **실제 거리**로 한 번 제출 · 페달이 놓인다 (정책: 테트리스 · 길건너 줄)")
    func closingTheScreenConfirmsTheDistance() async throws {
        #expect(GamesMiniGamePausePolicy.quittingKeepsTheScore(.hill))
        #expect(GamesMiniGamePausePolicy.capApplies(.hill))
        let (harness, controller) = try await harnessWithRound("hill-close")
        let score = controller.score
        harness.hub.closeScreen(.hill)
        #expect(harness.hub.controller == nil)
        #expect(controller.hill.phase == .result && controller.hill.endReason == .quit)
        #expect(!controller.hill.gasHeld && !controller.hill.brakeHeld, "화면 닫기가 페달을 안 놓았다")
        let submits = { harness.server.requests("minigame_submit_score").map(\.bodyText) }
        #expect(await baseWaitUntil { submits().count == 1 })
        #expect(submits()[0].contains(#""p_score":\#(score)"#), "간 거리(\(score))가 아닌 점수가 나갔다: \(submits())")
        let starts = harness.server.requests("minigame_start_round").map(\.bodyText)
        #expect(starts.contains { $0.contains("\"hill\"") }, "판 시작이 hill 로 안 나갔다: \(starts)")
        #expect(harness.violations.isEmpty, "\(harness.violations)")
        await harness.tearDown()
    }

    // MARK: C 단위 글자

    @Test("단위: 언덕만 '1,985 m' — 같은 숫자의 다른 게임은 예전 그대로 '1985점'")
    func unitText() {
        #expect(GamesMiniGameText.bestLine(1_985, kind: .hill) == "최고 1,985 m")
        #expect(GamesMiniGameText.bestLine(1_985, kind: .tetris) == "최고 1985점")
        #expect(GamesMiniGameText.score(10_000, kind: .hill) == "10,000 m")
        #expect(GamesMiniGameText.score(962, kind: .flappy) == "962점")
        #expect(RankingsText.score(3_402, kind: .hill) == "3,402 m")
        let entry = MiniGameBoardEntry(userID: "u1", name: "지윤", avatarURL: nil, bestScore: 2_871, bestAt: nil, plays: 3, center: nil)
        #expect(RankingsText.miniGameRowAccessibility(rank: 1, entry: entry, isMe: false, kind: .hill) == "1위, 지윤, 2,871 m")
        var board = GamesMiniGameBoard()
        board.entries = [entry]
        board.loaded = true
        #expect(GamesText.hubRankSubtitle(board: board, kind: .hill) == "1위 지윤 2,871 m · 1명 참여")
        #expect(GamesText.hubRankSubtitle(board: board, kind: .crossy) == "1위 지윤 2871점 · 1명 참여")
        #expect(GamesHillCanvas.resultSubtitle(score: 1_200, best: 2_410) == "최고 2,410 m")
        #expect(GamesHillCanvas.resultSubtitle(score: 2_411, best: 2_410) == "새 기록!")
        #expect(GamesHillCanvas.courseCaption(seed: hillDay) == "오늘의 코스 · 12월 6일")
        #expect(GamesMiniGameText.hillCourseChip(seed: HillCourse.seed(year: 2027, month: 1, day: 9)) == "1월 9일 코스")
        #expect(GamesMiniGameText.howToPlay(.hill).contains("누르고 있기"), "시작 카드가 '누르고 있기'를 말하지 않는다")
        #expect(GamesMiniGameText.hillValue(meters: 533, fuelPercent: 64, stage: "언덕") == "533 미터, 커피 64%, 언덕")
        #expect(GamesMiniGameText.pauseSubtitle(.hill).contains("거리"))
    }

    // MARK: E 커피 햅틱 · 화면 켜 두기 · 서버 하한

    @Test("커피: 주운 컵마다 햅틱 신호가 정확히 한 번(놓친 컵은 없음) · 팝은 0.8초만 · 정직한 판은 서버 하한 위")
    func coffeeHapticAndServerFloor() {
        let controller = GamesPlayController(kind: .hill, seed: 5, today: seoulNoon(2026, 12, 6))
        var finished: [Int] = []
        controller.onFinished = { finished.append($0) }
        var now = Self.start
        var frames = 0
        var pickedSeen = 0
        var lastEventSeq = controller.hill.eventCount
        // 로봇으로 첫 컵 셋을 지나거나 판이 끝날 때까지(최대 4분).
        while controller.hill.phase != .result, controller.hill.nextCoffee < 3, frames < 4 * 60 * 60 {
            hillRobot(controller)
            now = now.addingTimeInterval(1.0 / 60.0)
            controller.tick(at: now)
            frames += 1
            for event in controller.hill.events(after: lastEventSeq) {
                if case .coffee = event.kind { pickedSeen += 1 }
                lastEventSeq = event.seq
            }
        }
        #expect(controller.hill.nextCoffee >= 1, "전제: 로봇이 컵 하나도 못 지났다 (\(controller.hill.score) m)")
        #expect(pickedSeen >= 1, "전제: 주운 컵이 없다")
        #expect(controller.coffeeSerial == pickedSeen, "커피 햅틱 \(controller.coffeeSerial)번 · 실제로 주운 컵 \(pickedSeen)개")
        if let pop = controller.hillCoffeePop {
            #expect(pop.tick <= controller.hill.tick)
            var later = controller.hill
            while later.tick - pop.tick < GamesHillCoffeePop.ticksVisible, later.phase == .running { later.step() }
            if later.tick - pop.tick >= GamesHillCoffeePop.ticksVisible { #expect(!pop.isVisible(in: later)) }
        }
        // 서버 하한(설계서 §7 5행 — s × 0.045초): 정직하게 몬 시간이 그 위다. 하한이 0 이 아닌 거리에서 잰다.
        let elapsed = Double(frames) / 60
        let floor = GamesMiniGameSimulationTests.serverMinSeconds(.hill, score: controller.hill.score)
        #expect(controller.hill.score >= 150 && floor > 0, "전제: 첫 컵(150 m) 너머까지 갔다")
        #expect(elapsed >= floor, "정직한 판(\(controller.hill.score) m · \(elapsed)초)이 서버 하한 \(floor)초에 걸린다")
    }

    @Test("방치: 페달 없이 둔 판은 커피가 떨어져 스스로 끝난다 — 그래서 화면 켜 두기에 넣어도 영원히 켜지지 않는다")
    func idleRoundEndsByItself() {
        let controller = GamesPlayController(kind: .hill, seed: 6, today: seoulNoon(2026, 12, 6))
        controller.tap()
        #expect(controller.isPlaying, "전제: 탭이 출발시켰다")
        var now = gamesDrive(controller, from: Self.start, frames: 25 * 60)
        #expect(controller.isPlaying, "대조: 25초엔 아직 돈다(커피 30초)")
        now = gamesDrive(controller, from: now, frames: 15 * 60) { !$0.isPlaying }
        #expect(!controller.isPlaying, "가만히 둔 판이 40초 안에 안 끝났다 — 화면이 계속 켜져 있다")
        #expect(controller.hill.endReason == .outOfCoffee)
        _ = now
    }

    // MARK: 그림 옮김(맥 잎 뷰가 정본)

    @Test("그림 옮김: 폰 그림이 맥 잎 뷰 그림과 줄 단위로 같다(이름 · 색 풀기만 다르다) — 맥 그림을 고치면 여기가 빨개진다")
    func drawingPortMatchesMac() throws {
        func read(_ relative: String) throws -> String {
            try String(contentsOf: IntegrationContractTests.root.appendingPathComponent(relative), encoding: .utf8)
        }
        func section(_ text: String, from start: String, to end: String) throws -> String {
            let a = try #require(text.range(of: start), "\(start) 가 없다")
            let b = try #require(text.range(of: end, range: a.upperBound..<text.endIndex), "\(end) 가 없다")
            return String(text[a.lowerBound..<b.lowerBound])
        }
        /// 주석 · 빈 줄 · 조건부 컴파일 줄 · 색 풀기 init(플랫폼마다 다른 유일한 자리)을 걷은 코드 줄.
        func codeLines(_ text: String) -> [String] {
            var out: [String] = []
            var skipping = false
            var depth = 0
            for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("init(_ color: Color)") { skipping = true; depth = 0 }
                if skipping {
                    depth += line.filter { $0 == "{" }.count - line.filter { $0 == "}" }.count
                    if depth <= 0, line.contains("}") { skipping = false }
                    continue
                }
                if line.isEmpty || line.hasPrefix("//") || line.hasPrefix("#") { continue }
                out.append(line)
            }
            return out
        }
        var mac = try section(try read("Sources/check/MiniGameHill.swift"), from: "// MARK: - 색", to: "// MARK: - 글자 겹")
        for (from, to) in [("HillRGB", "GamesHillRGB"), ("HillPalette", "GamesHillPalette"), ("HillFrame", "GamesHillFrame"),
                           ("HillDrawing", "GamesHillDrawing")] {
            mac = mac.replacingOccurrences(of: #"\b\#(from)\b"#, with: to, options: .regularExpression)
        }
        let phone = try section(try read("Sources/CheckMobileKit/Games/GamesHillDrawing.swift"), from: "// MARK: - 색",
                                to: "// MARK: - 아잉이 옆모습")
        let macLines = codeLines(mac)
        let phoneLines = codeLines(phone)
        #expect(macLines.count > 400, "전제: 그림 본문이 통째로 잡혔다(\(macLines.count)줄)")
        let firstDiff = zip(macLines, phoneLines).enumerated().first { $0.element.0 != $0.element.1 }
        #expect(macLines == phoneLines,
                "폰 그림이 맥 그림과 갈렸다 — 맥 \(macLines.count)줄 · 폰 \(phoneLines.count)줄 · 첫 차이: \(String(describing: firstDiff))")
        // ★ 기준이 다른 짝: 맥 쪽 색 하나만 바꾸면 이 비교가 실제로 갈린다(늘 같은 두 입력을 견주는 시험이 아니다).
        let mutated = codeLines(mac.replacingOccurrences(of: "0xC9B8FF", with: "0xC9B8FE"))
        #expect(mutated != phoneLines, "차체 색을 바꿔도 비교가 안 갈린다 — 이 시험이 아무것도 못 잰다")
    }

    // MARK: 화면 계약(iOS 전용 뷰 — macOS 스위트가 못 그리는 자리만)

    @Test("화면 배선: 페달 줄이 구동기의 두 길로 간다 · 커피 햅틱 · 언덕 캔버스 — iOS 화면은 build-sim 이 컴파일을 잰다")
    func screenWiring() throws {
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(screen.contains("controller.setHillPedal(pedal, pressed: pressed)"))
        #expect(screen.contains("onRelease: { controller.releaseHillPedals() }"))
        #expect(screen.contains(".sensoryFeedback(.impact(weight: .light), trigger: controller.coffeeSerial)"))
        #expect(screen.contains("GamesHillCanvas(game: controller.hill"))
        let hub = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGameHub.swift")
        #expect(hub.contains("controller.courseDate = { clock.now() }"), "코스 날짜가 주입 시계를 안 따른다")
        // 원작식 금속 페달 그림(넓은 판 + 홈 줄무늬) 대신 둥근 단추 + 겹화살표(설계서 §6.5).
        let canvas = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHillCanvas.swift")
        #expect(canvas.contains("chevron.right.2") && canvas.contains("chevron.left.2"))
        #expect(canvas.contains("DragGesture(minimumDistance: 0)") && canvas.contains("@GestureState"))
    }
}

// MARK: - F 그림 증거

private struct HillPhonePixel {
    let r: Int, g: Int, b: Int
}

@MainActor
private enum HillPhoneRender {
    static let canvasSize = CGSize(width: 358, height: 370)   // 390pt 폰: 폭 − 32 × 302/292
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12
    static var width: CGFloat { canvasSize.width + margin * 2 }
    static var height: CGFloat { margin + canvasSize.height + gap + GamesHillPedalRow.height + margin }
    /// 페달 하나의 폭(가운데 간격 12 를 뺀 반).
    static var pedalWidth: CGFloat { (canvasSize.width - GamesHillPedalRow.spacing) / 2 }
    static var pedalTop: CGFloat { margin + canvasSize.height + gap }
    static var brakeRect: CGRect { CGRect(x: margin, y: pedalTop, width: pedalWidth, height: GamesHillPedalRow.height) }
    static var gasRect: CGRect {
        CGRect(x: margin + pedalWidth + GamesHillPedalRow.spacing, y: pedalTop, width: pedalWidth, height: GamesHillPedalRow.height)
    }

    static func directory() -> URL {
        let base = ProcessInfo.processInfo.environment["CHECK_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots", isDirectory: true)
        return base.appendingPathComponent("hill/render-ios", isDirectory: true)
    }

    @MainActor
    static func view(_ game: HillGame, best: Int, scheme: ColorScheme) -> some View {
        VStack(spacing: gap) {
            GamesHillCanvas(game: game, bestScore: best, reduceMotion: true, coffeePop: nil)
                .frame(width: canvasSize.width, height: canvasSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            GamesHillPedalRow(gasHeld: game.gasHeld, brakeHeld: game.brakeHeld, onPedal: { _, _ in })
                .frame(width: canvasSize.width)
        }
        .padding(margin)
        .frame(width: width, height: height)
        .background(scheme == .dark ? Color.black : Color(.sRGB, red: 0.95, green: 0.95, blue: 0.97, opacity: 1))
        .environment(\.colorScheme, scheme)
    }

    /// 굳은 장(첫 두 장은 다른 경로로 구워진다 — 연속 두 장이 같을 때까지, 최소 3장 · 최대 6장).
    @MainActor
    static func bitmap(_ game: HillGame, best: Int, scheme: ColorScheme, name: String) throws -> NSBitmapImageRep {
        let content = view(game, best: best, scheme: scheme)
        var last: Data?
        var passes = 0
        var image: NSImage?
        while passes < 6 {
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            guard let next = renderer.nsImage else { break }
            passes += 1
            let bytes = next.tiffRepresentation
            image = next
            if passes >= 3, bytes == last { break }
            last = bytes
        }
        let tiff = try #require(image?.tiffRepresentation, "\(name) 를 못 구웠다")
        let bitmap = try #require(NSBitmapImageRep(data: tiff))
        let dir = directory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let png = bitmap.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("\(name).png"))
        }
        return bitmap
    }

    /// 날 값(sRGB 0…255). `colorAt` 은 'Generic RGB' 색으로 돌려줘 sRGB 로 다시 바꾸면 어두운 회색이 14 쯤 밝아진다
    /// (#2C2C2E → #3A3A3C 실측) — 비트맵이 이미 sRGB(IEC61966-2.1)라 날 값을 그대로 읽는다.
    static func pixel(_ bitmap: NSBitmapImageRep, _ point: CGPoint) -> HillPhonePixel {
        raw(bitmap, x: min(max(Int(point.x * 2), 0), bitmap.pixelsWide - 1), y: min(max(Int(point.y * 2), 0), bitmap.pixelsHigh - 1))
    }

    static func raw(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> HillPhonePixel {
        var p = [Int](repeating: 0, count: max(4, bitmap.samplesPerPixel))
        bitmap.getPixel(&p, atX: x, y: y)
        return HillPhonePixel(r: p[0], g: p[1], b: p[2])
    }

    static func distance(_ a: HillPhonePixel, _ b: HillPhonePixel) -> Int {
        max(abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b))
    }

    /// 사각형(pt) 안에서 target 과 채널 차 tolerance 이하인 픽셀 수(2배 그림).
    static func count(_ bitmap: NSBitmapImageRep, in rect: CGRect, target: HillPhonePixel, tolerance: Int) -> Int {
        var n = 0
        let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2) - 1)
        let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2) - 1)
        guard x0 <= x1, y0 <= y1 else { return 0 }
        for y in y0...y1 {
            for x in x0...x1 {
                if distance(raw(bitmap, x: x, y: y), target) <= tolerance { n += 1 }
            }
        }
        return n
    }
}

@Suite("언덕 드라이브 — 폰 그림 증거(ImageRenderer)", .serialized)
@MainActor
struct V1024HillPhoneRenderTests {
    private static let mint = HillPhonePixel(r: 0x59, g: 0xE0, b: 0xA1)

    @Test("그림: 시작 · 달리는 중 · 결과 · 페달 누름 × 라이트 · 다크 — 판마다 다르고, 누른 페달만 초록 테두리, 둘레는 흰 판 / #2C2C2E")
    func phoneStates() throws {
        #expect(GamesHillMascot.cgImage != nil, "아잉이 옆모습(aing-side.png)을 못 열었다 — 차에 아잉이가 없다")
        let ready = HillGame(seed: hillDay)
        var pressed = HillGame(seed: hillDay)
        pressed.setControls(gas: true, brake: false)
        for _ in 0..<(12 * 120) { pressed.step() }
        #expect(pressed.phase == .running && pressed.gasHeld, "전제: 12초째 가속을 밟고 달린다")
        var running = pressed
        running.releaseControls()   // 같은 판 · 같은 자리 — 페달 눌림만 다르다(비교 기준이 다른 짝).
        var over = HillGame(seed: hillDay)
        over.setControls(gas: true, brake: false)
        while over.phase != .result { over.step() }

        let projection = MiniGameProjection(container: HillPhoneRender.canvasSize)
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .dark ? "dark" : "light"
            let start = try HillPhoneRender.bitmap(ready, best: 2_410, scheme: scheme, name: "start-\(suffix)")
            let run = try HillPhoneRender.bitmap(running, best: 1_985, scheme: scheme, name: "running-\(suffix)")
            let lit = try HillPhoneRender.bitmap(pressed, best: 1_985, scheme: scheme, name: "pedal-pressed-\(suffix)")
            let result = try HillPhoneRender.bitmap(over, best: 2_410, scheme: scheme, name: "result-\(suffix)")
            #expect(start.pixelsWide == Int(HillPhoneRender.width) * 2)
            #expect(start.bitsPerSample == 8 && start.colorSpace.localizedName?.contains("sRGB") == true,
                    "날 값을 sRGB 로 읽는 전제가 깨졌다: \(start.colorSpace)")

            // ① 누른 페달만 초록 테두리(#59E0A1). 안 누른 같은 장면은 0 이다.
            let litGas = HillPhoneRender.count(lit, in: HillPhoneRender.gasRect, target: Self.mint, tolerance: 28)
            let idleGas = HillPhoneRender.count(run, in: HillPhoneRender.gasRect, target: Self.mint, tolerance: 28)
            let litBrake = HillPhoneRender.count(lit, in: HillPhoneRender.brakeRect, target: Self.mint, tolerance: 28)
            #expect(litGas > 1_500, "\(suffix): 누른 가속 페달에 초록 테두리가 없다(\(litGas))")
            #expect(idleGas < 50, "\(suffix): 안 누른 페달이 초록이다(\(idleGas))")
            #expect(litBrake < 50, "\(suffix): 안 누른 브레이크까지 밝다(\(litBrake))")

            // ①-2 배치는 시안(mock/phone.png): 두 페달 모두 **단추가 왼쪽**(안쪽 여백 14 · 지름 38). 같은 크기의 오른쪽 끝 자리는
            //     비어 있다 — 가속 단추를 바깥(오른쪽)으로 뒤집으면 왼쪽 0 · 오른쪽 수백이 되어 갈린다(기준이 다른 짝).
            let knobStroke = scheme == .dark ? Self.mint : HillPhonePixel(r: 0x2F, g: 0xA8, b: 0x70)
            func knobSlots(_ pedal: CGRect) -> (left: CGRect, right: CGRect) {
                (CGRect(x: pedal.minX + 14, y: pedal.midY - 19, width: 38, height: 40),
                 CGRect(x: pedal.maxX - 14 - 38, y: pedal.midY - 19, width: 38, height: 40))
            }
            let gasSlots = knobSlots(HillPhoneRender.gasRect)
            let gasLeft = HillPhoneRender.count(lit, in: gasSlots.left, target: knobStroke, tolerance: 24)
            let gasRight = HillPhoneRender.count(lit, in: gasSlots.right, target: knobStroke, tolerance: 24)
            #expect(gasLeft > 300, "\(suffix): 누른 가속 단추가 왼쪽 자리에 없다(\(gasLeft))")
            #expect(gasRight < 30, "\(suffix): 가속 페달 오른쪽 끝에 단추가 있다(\(gasRight)) — 시안은 단추가 왼쪽")
            if scheme == .light {
                let idleStroke = HillPhonePixel(r: 0x8E, g: 0x8E, b: 0x98)
                let brakeSlots = knobSlots(HillPhoneRender.brakeRect)
                let brakeLeft = HillPhoneRender.count(lit, in: brakeSlots.left, target: idleStroke, tolerance: 20)
                let brakeRight = HillPhoneRender.count(lit, in: brakeSlots.right, target: idleStroke, tolerance: 20)
                #expect(brakeLeft > 300 && brakeRight < 30, "\(suffix): 브레이크 단추 자리(왼쪽 \(brakeLeft) · 오른쪽 \(brakeRight))")
            }

            // ② 둘레: 라이트 = 흰 판, 다크 = #2C2C2E(브레이크 페달 안쪽 빈 자리 — 글자 · 단추 밖).
            let probe = CGPoint(x: HillPhoneRender.brakeRect.maxX - 14, y: HillPhoneRender.brakeRect.minY + 10)
            let panel = HillPhoneRender.pixel(run, probe)
            let want = scheme == .dark ? HillPhonePixel(r: 0x2C, g: 0x2C, b: 0x2E) : HillPhonePixel(r: 255, g: 255, b: 255)
            #expect(HillPhoneRender.distance(panel, want) <= 6, "\(suffix): 페달 둘레 색이 \(panel) 다(원하는 값 \(want))")

            // ③ 차체(연보라 #C9B8FF 언저리)가 카메라 고정점 둘레에 있다(캔버스는 여백 16 안쪽).
            let carArea = projection.rect(CGRect(x: 96, y: 107, width: 100, height: 100))
                .offsetBy(dx: HillPhoneRender.margin, dy: HillPhoneRender.margin)
            let lavender = HillPhonePixel(r: 0xD0, g: 0xC0, b: 0xFF)
            #expect(HillPhoneRender.count(run, in: carArea, target: lavender, tolerance: 40) > 200, "\(suffix): 차체가 차 자리에 없다")
            // ④ 커피 막대(논리 36,18 80×8)에 민트가 있다(12초째 — 아직 넉넉하다).
            let bar = projection.rect(CGRect(x: 36, y: 18, width: 80, height: 8))
                .offsetBy(dx: HillPhoneRender.margin, dy: HillPhoneRender.margin)
            let barMint = HillPhoneRender.count(run, in: bar, target: HillPhonePixel(r: 0x8A, g: 0xF0, b: 0xBF), tolerance: 40)
            #expect(barMint > 30, "\(suffix): 커피 막대가 안 그려졌다(\(barMint))")

            // ⑤ 판마다 그림이 다르다(같다면 상태가 그림에 안 닿는다).
            let images = try [("start", start), ("running", run), ("result", result)].map { ($0.0, try #require($0.1.cgImage)) }
            for i in 0..<images.count {
                for j in (i + 1)..<images.count {
                    let diff = try #require(CheckRenderDiff(images[i].1, images[j].1))
                    #expect(diff.looksDifferent, "\(suffix): \(images[i].0) 와 \(images[j].0) 가 같아 보인다: \(diff)")
                }
            }
        }
    }
}
