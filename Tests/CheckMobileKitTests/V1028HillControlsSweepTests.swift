@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 〔12-21 · 손가락 길 훑기〕 언덕 묘기 코스(혼자) 페달 — 판 화면 페달 줄 닫힘 그대로(`GamesMiniGameScreen`:
// `onPedal: { pedal, pressed in controller.setHillPedal(pedal, pressed: pressed) }` · 프레임마다 `controller.tick(at:)`).
// 실제 손가락 터치 한 판(XCUITest `AingCheckGamesControlsTouchTests.testHillSoloPedalsWithRealTouches`)에서 브레이크 4초 동안 차가 17 m 더 앞으로 가
// 가장 멀리 간 자리에 서 있었다 — 그 장면(데모 시계의 날 코스 · 가속 3초 → 브레이크 4초)을 화면 없이 그대로 돌려 브레이크가 엔진에서 무엇을 하는지 잰다.

@MainActor
@Suite("언덕 혼자 페달 — 페달 닫힘 그대로 브레이크 · 가속이 차를 움직인다(12-21 훑기)", .serialized)
struct V1028HillControlsSweepTests {
    private struct Run: CustomStringConvertible {
        var afterGas: Int64 = 0
        var end: Int64 = 0
        var minAfterStop: Int64 = .max
        var stoppedAt: Int?
        var brakeHeldFrames = 0
        var minDeg: Int64 = 0
        var maxDeg: Int64 = 0
        var phase = ""
        var description: String {
            "가속 뒤 \(afterGas) cm → 끝 \(end) cm · 멈춘 장 \(stoppedAt.map(String.init) ?? "-") · 멈춘 뒤 가장 뒤 \(minAfterStop == .max ? "-" : "\(minAfterStop)") cm"
                + " · 브레이크 쥔 장 \(brakeHeldFrames) · 각 \(minDeg)…\(maxDeg)° · \(phase)"
        }
    }

    /// 가속 `gasSeconds` 초 → (brake 면 브레이크, 아니면 손 뗌) `secondSeconds` 초. 60Hz 화면 장.
    private func drive(day: Date, gasSeconds: Double, brake: Bool, secondSeconds: Double) -> Run {
        let controller = GamesPlayController(kind: .hill, seed: 1, today: day)
        controller.courseDate = { day }
        let onPedal: (GamesHillPedal, Bool) -> Void = { pedal, pressed in controller.setHillPedal(pedal, pressed: pressed) }
        var now = MobileClock.demoInstant
        var run = Run()
        func cm() -> Int64 { ((controller.hill.car.cx - controller.hill.car.originX) * 100) >> 24 }
        func deg() -> Int64 {
            var d = (controller.hill.car.a * 360) >> 24
            d = ((d % 360) + 540) % 360 - 180
            return d
        }
        onPedal(.gas, true)
        controller.tick(at: now)
        now = gamesDrive(controller, from: now, frames: Int(gasSeconds * 60))
        onPedal(.gas, false)
        run.afterGas = cm()
        if brake { onPedal(.brake, true) }
        var last = cm()
        for frame in 0..<Int(secondSeconds * 60) {
            now = gamesDrive(controller, from: now, frames: 1)
            let x = cm()
            if controller.hill.brakeHeld { run.brakeHeldFrames += 1 }
            if run.stoppedAt == nil, x <= last, frame > 0 { run.stoppedAt = frame }
            if run.stoppedAt != nil { run.minAfterStop = min(run.minAfterStop, x) }
            run.minDeg = min(run.minDeg, deg())
            run.maxDeg = max(run.maxDeg, deg())
            last = x
        }
        run.end = cm()
        run.phase = "\(controller.hill.phase)"
        if brake { onPedal(.brake, false) }
        return run
    }

    @Test("브레이크: 가속 3초 뒤 브레이크 4초는 손 놓고 4초보다 덜 가고, 서면 뒤로 간다 — 데모 날 코스(손가락 시험과 같은 길) · 다른 날 둘")
    func brakeSlowsThenReverses() {
        let days = [MobileClock.demoInstant, MobileClock.demoInstant.addingTimeInterval(86_400 * 3),
                    MobileClock.demoInstant.addingTimeInterval(86_400 * 95)]
        for day in days {
            let coast = drive(day: day, gasSeconds: 3, brake: false, secondSeconds: 4)
            let braked = drive(day: day, gasSeconds: 3, brake: true, secondSeconds: 4)
            print("[언덕 브레이크 · \(HillCourse.seed(for: day))] 손 뗌: \(coast) | 브레이크: \(braked)")
            #expect(braked.brakeHeldFrames >= 230, "브레이크를 4초 쥐었는데 엔진이 쥔 장이 \(braked.brakeHeldFrames) 뿐이다")
            #expect(braked.end < coast.end - 100,
                    "브레이크 4초가 손 놓고 4초보다 1 m 넘게 덜 가야 한다: 손 뗌 \(coast.end) cm · 브레이크 \(braked.end) cm (\(HillCourse.seed(for: day)))")
        }
    }

    @Test("서 있는 차에서 브레이크: 시작 카드에서 브레이크를 밟아도 출발하고(판이 켜진다) 뒤로 간다 · 떼고 가속하면 앞으로")
    func brakeFromStandstillReverses() {
        let day = MobileClock.demoInstant
        let controller = GamesPlayController(kind: .hill, seed: 1, today: day)
        controller.courseDate = { day }
        let onPedal: (GamesHillPedal, Bool) -> Void = { pedal, pressed in controller.setHillPedal(pedal, pressed: pressed) }
        func cm() -> Int64 { ((controller.hill.car.cx - controller.hill.car.originX) * 100) >> 24 }
        var now = MobileClock.demoInstant
        #expect(controller.hill.phase == .ready)
        onPedal(.brake, true)
        #expect(controller.hill.phase == .running, "시작 카드에서 브레이크를 밟았는데 판이 안 켜졌다")
        controller.tick(at: now)
        now = gamesDrive(controller, from: now, frames: 120)
        let back = cm()
        onPedal(.brake, false)
        onPedal(.gas, true)
        // 뒤로 가던 차가 가속에 서고 앞으로 가는 길을 0.25초마다 적는다(가속 5초).
        var trail: [Int64] = []
        for _ in 0..<20 {
            now = gamesDrive(controller, from: now, frames: 15)
            trail.append(cm())
        }
        let forward = cm()
        let lowest = trail.min() ?? forward
        print("[언덕 서 있는 차 브레이크] 브레이크 2초 \(back) cm → 가속 0.25초마다 \(trail) · 각 \((controller.hill.car.a * 360) >> 24)° · \(controller.hill.phase)")
        #expect(back < -30, "서 있는 차에서 브레이크 2초를 쥐었는데 뒤로 안 갔다: \(back) cm")
        #expect(forward > lowest + 300, "떼고 가속 5초에 앞으로 안 갔다: 가장 뒤 \(lowest) → \(forward) cm")
    }

    // MARK: 언덕 1:1 — 판 화면 닫힘(`GamesHillDuelMatchScreen`: `onPedal: { store.setHillDuelPedal($0, pressed: $1) }` · 매 장 `store.syncHillDuelPedals()`)

    private struct DuelRun {
        var afterGas: Int64 = 0
        var end: Int64 = 0
        var brakeHeldFrames = 0
        var finishedIgnoresPress = true
    }

    private func duelRun(brake: Bool) async throws -> DuelRun {
        let harness = GamesHarness(label: "hill-duel-sweep-\(brake)")
        HCRetention.harnesses.append(harness)
        let nowMs = Double(harness.serverNowMs)
        harness.server.setDefault(HillDuelWire.iosDoorRPC, json: "1")
        harness.server.setDefault(HillDuelWire.doorRPC, json: "1")
        harness.server.setDefault("hill_duel_lobby") { _ in .json(hdpLobbyJSON(nowMs: nowMs, users: false)) }
        await harness.signIn()
        let duel = harness.model.hillDuel
        let games = harness.games
        var up = 5_000.0
        duel.uptime = { up }
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, me: GamesHarness.userID)))
        #expect(duel.screen == .countdown && duel.acceptsPedals, "전제: 3-2-1(페달이 듣는다)")
        var run = DuelRun()
        func cm() -> Int64 {
            guard let car = duel.game?.car else { return 0 }
            return ((car.cx - car.originX) * 100) >> 24
        }
        /// 화면 장 60Hz — 판 화면 `TimelineView` 가 장마다 하는 일(쥔 페달 맞추기 → 엔진 따라잡기).
        func frames(_ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                up += 1.0 / 60
                games.syncHillDuelPedals()
                duel.catchUpEngine(at: up)
                if duel.brakeHeld { run.brakeHeldFrames += 1 }
            }
        }
        // 3-2-1 동안 가속에 손가락을 대고 출발 뒤 3초.
        games.setHillDuelPedal(.gas, pressed: true)
        frames(3)
        frames(3)
        run.afterGas = cm()
        games.setHillDuelPedal(.gas, pressed: false)
        if brake { games.setHillDuelPedal(.brake, pressed: true) }
        frames(4)
        run.end = cm()
        if brake { games.setHillDuelPedal(.brake, pressed: false) }
        // 끝난 판: 누름을 안 받는다(결과 카드 뒤에서 차가 다시 가지 않게).
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs + 10_000, startMs: nowMs + 3_000, result: "challenger_win", winner: GamesHarness.userID,
            reason: "goal", me: GamesHarness.userID)))
        games.setHillDuelPedal(.gas, pressed: true)
        games.syncHillDuelPedals()
        run.finishedIgnoresPress = !duel.gasHeld
        games.releaseHillDuelPedals()
        await harness.tearDown()
        return run
    }

    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown`) — 다른 언덕 1:1 폰 시험과 같은 문.
    @Test("언덕 1:1 페달: 3-2-1 부터 쥔 가속으로 출발 · 브레이크 4초는 손 놓고 4초보다 덜 간다 · 끝난 판은 누름을 안 받는다(판 화면 닫힘 그대로)",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)))
    func duelPedalsMoveTheCar() async throws {
        let coast = try await duelRun(brake: false)
        let braked = try await duelRun(brake: true)
        print("[언덕 1:1 페달 닫힘 길] 가속 3초 \(coast.afterGas) cm → 손 놓고 4초 \(coast.end) cm | 가속 3초 \(braked.afterGas) cm → 브레이크 4초 \(braked.end) cm(쥔 장 \(braked.brakeHeldFrames))")
        #expect(coast.afterGas > 300, "3-2-1 부터 가속을 쥐었는데 출발 3초에 3 m 도 못 갔다: \(coast.afterGas) cm")
        #expect(braked.brakeHeldFrames >= 230, "브레이크를 4초 쥐었는데 엔진이 쥔 장이 \(braked.brakeHeldFrames) 뿐이다")
        #expect(braked.end - braked.afterGas < coast.end - coast.afterGas - 100,
                "브레이크 4초가 손 놓고 4초보다 1 m 넘게 덜 가야 한다: 브레이크 \(braked.end - braked.afterGas) · 손 놓음 \(coast.end - coast.afterGas)")
        #expect(coast.finishedIgnoresPress && braked.finishedIgnoresPress, "끝난 판에서 가속 누름을 받았다")
    }
}

@MainActor
private enum HCRetention { static var harnesses: [GamesHarness] = [] }

