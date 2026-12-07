import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 박치기 축구 — 맥 연습 화면(12-06 · RULES §3 · §4.1 · §5.2).
// 재는 것은 '결과'다: 프레임 → 정수 걸음(주사율이 달라도 같은 시간 = 같은 걸음) · 구동이 엔진 직접 구동과 지문이 같다(씨앗이 다르면 갈린다) ·
// 정지 동안 걸음 0 · 3-2-1 뒤 다시 돈다 · 키 규칙 · 그림 저장소(주입한 로컬 파일 · 모양 검사 · 조건부 응답) · 사이드바 아홉째 문 ·
// 상표 · 렌더(연습 세 하늘 × 판 중 · 골! · 결과 — PNG 는 `CHECK_BUMP_SOCCER_RENDER_DIR`, 그림은 `CHECK_BUMP_SOCCER_ART_DIR` 에서 주입).
// 창을 띄우지 않는다(창 컨트롤러 `show()` 를 부르지 않는다) · 네트워크를 타지 않는다.
//
// 각 시험의 첫 줄 주석은 **"없으면 어떤 결함이 초록으로 통과하는가"** 다.

private let bsmSeed: UInt64 = 20_261_206
/// 1/120초보다 조금 긴 프레임 — 한 번에 정확히 한 걸음(나머지 80 이 쌓여도 한 판 12,110걸음에 1e6 — 한 걸음 1e9 에 한참 못 미친다).
private let bsmOneTick: Int64 = 8_333_334

// MARK: - 엔진 직접 구동(기준)

/// 사람 = 왼쪽, 컴퓨터 = 오른쪽. 프레임 하나에 걸음 여럿이면 새 누름은 첫 걸음에만(구동 계약).
private struct BSMScript {
    struct Frame { var left = false, right = false, jump = false, kick = false }

    /// 씨앗 섞인 입력 대본(프레임 단위).
    static func frames(count: Int, salt: UInt64) -> [Frame] {
        var x = salt &* 0x9E37_79B9_7F4A_7C15 | 1
        var out: [Frame] = []
        var held = 0
        for _ in 0..<count {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            if x % 9 == 0 { held = Int((x >> 8) % 3) }   // 0 없음 · 1 왼쪽 · 2 오른쪽
            out.append(Frame(left: held == 1, right: held == 2, jump: (x >> 20) % 11 == 0, kick: (x >> 30) % 7 == 0))
        }
        return out
    }
}

@MainActor
private enum BSMRetention { static var stores: [WorkTimerStore] = [] }

@MainActor
private func bsmModel(_ label: String = "bsm") -> BumpSoccerPracticeModel {
    BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make(label))
}

/// 왼쪽 자리 간단한 사람 흉내: 공 왼쪽 뒤에 서고, 가까우면 차고, 공이 머리 위면 뛴다.
private func bsmBot(_ run: inout BumpSoccerPracticeRun) {
    let me = run.game.bodyL, ball = run.game.ball
    let u = BumpSoccerConst.unit
    let target = ball.x - 14 * u
    run.setHeld(left: me.x > target + 4 * u, right: me.x < target - 4 * u)
    if abs(ball.x - me.x) < 34 * u && abs(ball.y - me.y) < 30 * u { run.pressKick() }
    if me.grounded && ball.y > me.y + 26 * u && abs(ball.x - me.x) < 40 * u { run.pressJump() }
}

// MARK: - 픽셀

private struct BSMPixels {
    let width: Int
    let height: Int
    let scale: CGFloat
    private let bytes: [UInt8]

    init?(_ rep: NSBitmapImageRep, scale: CGFloat = 2) {
        guard let cg = rep.cgImage else { return nil }
        width = cg.width
        height = cg.height
        self.scale = scale
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                      bytesPerRow: cg.width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        guard ok else { return nil }
        bytes = buffer
    }

    /// (r, g, b) 0…255 — 좌표는 pt(위 → 아래).
    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    /// pt 사각형 안에서 조건을 만족하는 픽셀 수.
    func count(in rect: CGRect, _ match: (Int, Int, Int) -> Bool) -> Int {
        let x0 = max(0, Int(rect.minX * scale)), x1 = min(width, Int(rect.maxX * scale))
        let y0 = max(0, Int(rect.minY * scale)), y1 = min(height, Int(rect.maxY * scale))
        var n = 0
        for y in y0..<max(y0, y1) {
            for x in x0..<max(x0, x1) where match(rgb(x, y).0, rgb(x, y).1, rgb(x, y).2) { n += 1 }
        }
        return n
    }

    /// pt 사각형 평균 밝기(0…1).
    func luma(in rect: CGRect) -> Double {
        let x0 = max(0, Int(rect.minX * scale)), x1 = min(width, Int(rect.maxX * scale))
        let y0 = max(0, Int(rect.minY * scale)), y1 = min(height, Int(rect.maxY * scale))
        var sum = 0.0, n = 0.0
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) {
                let p = rgb(x, y)
                sum += (0.299 * Double(p.0) + 0.587 * Double(p.1) + 0.114 * Double(p.2)) / 255
                n += 1
            }
        }
        return n > 0 ? sum / n : 0
    }
}

private func bsmNear(_ c: (Int, Int, Int), _ r: Int, _ g: Int, _ b: Int, _ tol: Int = 26) -> Bool {
    abs(c.0 - r) <= tol && abs(c.1 - g) <= tol && abs(c.2 - b) <= tol
}

/// 논리 판(292×302) 사각형 → 창 pt.
private func bsmCanvasRect(_ r: CGRect) -> CGRect {
    let origin = BumpSoccerWindowLayout.canvasRect.origin
    let t = BumpSoccerPainter.transform(in: BumpSoccerWindowLayout.canvasSize)
    return r.applying(t).offsetBy(dx: origin.x, dy: origin.y)
}

private func bsmRenderDirectory() -> URL {
    ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("bump-soccer-mac")
}

private func bsmSave(_ rep: NSBitmapImageRep, _ name: String) {
    let dir = bsmRenderDirectory()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// 그림 주입: `CHECK_BUMP_SOCCER_ART_DIR`(시안 sprites 를 `<이름>@2x.png` 로 둔 폴더)가 있으면 그 폴더를 캐시로 읽는 저장소, 없으면 벡터.
private func bsmArt() -> BumpSoccerArt {
    if let dir = ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_ART_DIR"] {
        return BumpSoccerArt(cacheDirectory: URL(fileURLWithPath: dir, isDirectory: true), readsCache: true, usesNetwork: false)
    }
    return BumpSoccerArt(cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("bsm-no-art-\(UUID().uuidString)"),
                         readsCache: false, usesNetwork: false)
}

/// 한 변 w×h 짜리 PNG 바이트.
private func bsmPNG(width w: Int, height h: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.systemPurple.setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

private func bsmTempDir(_ label: String) -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bsm-\(label)-\(UUID().uuidString.prefix(8))", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

// MARK: - 시험

@Suite("아잉 박치기 축구 — 맥 연습 화면", .serialized)
@MainActor
struct V04xxBumpSoccerMacTests {

    // MARK: 구동(프레임 → 정수 걸음)

    /// 없으면: 주사율마다 판 속도가 다르거나(60Hz 판이 144Hz 판보다 느림) 실수 누적으로 걸음이 하나씩 새거나 더해져도 초록이다.
    /// 기준선: 1/30초보다 긴 프레임(20Hz)은 상한에 잘려 **덜** 간다 — 같은 2초라도 걸음 수가 갈린다.
    @Test(arguments: [60, 75, 120, 144])
    func framesBecomeTheSameIntegerTicksAtAnyRefreshRate(hz: Int) {
        var run = BumpSoccerPracticeRun(level: .normal, seed: bsmSeed)
        let frame = Int64((1_000_000_000.0 / Double(hz)).rounded())
        var total: Int64 = 0
        for _ in 0..<(hz * 2) {
            run.advance(nanoseconds: frame)
            total += frame
        }
        #expect(run.ticksRun == total * 120 / 1_000_000_000, "\(hz)Hz 2초에 \(run.ticksRun) 걸음")
        #expect(abs(run.ticksRun - 240) <= 1)
        #expect(run.game.tickNo == run.ticksRun, "구동이 센 걸음과 엔진 걸음이 다르다")

        var slow = BumpSoccerPracticeRun(level: .normal, seed: bsmSeed)
        for _ in 0..<40 { slow.advance(nanoseconds: 50_000_000) }
        let capped = 40 * BumpSoccerPracticeRun.maxFrameNanos * 120 / 1_000_000_000
        #expect(capped == 159 && slow.ticksRun == capped, "20Hz(1/30초 상한) 2초는 \(slow.ticksRun) 걸음")
        #expect(slow.ticksRun != run.ticksRun)
    }

    /// 없으면: 구동이 입력을 떨어뜨리거나(누름이 걸음 사이에 사라짐) 두 번 넣거나(한 프레임 세 걸음 모두에 점프) 걸음 순서를 바꿔도 초록이다.
    /// 같은 대본을 엔진에 직접 넣은 지문과 걸음마다 맞대고, 씨앗이 다른 판 · 누름을 세 걸음 모두에 넣은 판과는 갈리는지 함께 잰다.
    @Test
    func theDriverMatchesTheEngineDrivenDirectly() {
        let frames = BSMScript.frames(count: 1_400, salt: 7)
        var run = BumpSoccerPracticeRun(level: .hard, seed: bsmSeed)
        var direct = BumpSoccerGame.practice(.hard, seed: bsmSeed)
        var everyTick = BumpSoccerGame.practice(.hard, seed: bsmSeed)
        var otherSeed = BumpSoccerGame.practice(.hard, seed: bsmSeed + 1)
        var mismatches = 0
        var everyTickDiffers = false
        for f in frames {
            run.setHeld(left: f.left, right: f.right)
            if f.jump { run.pressJump() }
            if f.kick { run.pressKick() }
            let steps = run.advance(nanoseconds: 25_000_000)   // 정확히 세 걸음
            #expect(steps == 3 || run.isFinished)
            for k in 0..<steps {
                let first = k == 0
                direct.tick(inputL: BumpSoccerInput(left: f.left, right: f.right, jump: f.jump && first, kick: f.kick && first), inputR: .none)
                everyTick.tick(inputL: BumpSoccerInput(left: f.left, right: f.right, jump: f.jump, kick: f.kick), inputR: .none)
                otherSeed.tick(inputL: BumpSoccerInput(left: f.left, right: f.right, jump: f.jump && first, kick: f.kick && first), inputR: .none)
            }
            if run.game.fingerprint() != direct.fingerprint() { mismatches += 1 }
            if everyTick.fingerprint() != direct.fingerprint() { everyTickDiffers = true }
            if run.isFinished { break }
        }
        #expect(mismatches == 0, "구동과 직접 구동이 \(mismatches) 프레임에서 갈렸다")
        #expect(run.game.tickNo == direct.tickNo && run.game.tickNo > 1_500)
        #expect(everyTickDiffers, "누름을 세 걸음 모두에 넣어도 같다 — 이 시험이 첫 걸음 규칙을 못 잰다")
        #expect(otherSeed.fingerprint() != direct.fingerprint(), "씨앗이 달라도 같은 판 — 비교가 아무것도 안 잰다")
    }

    /// 없으면: 정지 중에도 판이 흐르거나(가림막 뒤에서 골을 먹음), 3-2-1 동안 걸음이 돌거나, 이어하기 뒤 판이 멈춘 채로 남아도 초록이다.
    @Test
    func pauseStopsTicksAndTheCountdownResumes() {
        var run = BumpSoccerPracticeRun(level: .easy, seed: bsmSeed)
        for _ in 0..<200 { run.advance(nanoseconds: 25_000_000) }
        let before = run.ticksRun
        #expect(before == 600 && run.runsFrameLoop && run.holdsActivity)
        #expect(run.pause() && run.isPaused && !run.runsFrameLoop && !run.holdsActivity)
        run.pressJump()
        for _ in 0..<50 { #expect(run.advance(nanoseconds: 25_000_000) == 0) }
        #expect(run.ticksRun == before, "정지 중 \(run.ticksRun - before) 걸음")
        #expect(!run.latch.pendingJump, "정지 중 누름이 남았다 — 이어하기 첫 걸음에 점프가 튄다")
        #expect(run.resume() && run.countdownDigit == 3)
        run.advance(nanoseconds: 33_333_333)
        for _ in 0..<30 { run.advance(nanoseconds: 33_333_333) }   // 1.03초
        #expect(run.countdownDigit == 2)
        for _ in 0..<30 { run.advance(nanoseconds: 33_333_333) }
        #expect(run.countdownDigit == 1)
        #expect(run.ticksRun == before, "3-2-1 동안 걸음이 돌았다")
        for _ in 0..<40 { run.advance(nanoseconds: 33_333_333) }
        #expect(run.isPlaying && run.countdownDigit == nil)
        for _ in 0..<10 { run.advance(nanoseconds: 25_000_000) }
        #expect(run.ticksRun > before, "이어하기 뒤 판이 안 돈다")
    }

    /// 없으면: 끝난 판이 계속 걸음을 먹거나 루프 · App Nap 붙들기가 결과 화면에 남아도 초록이다.
    @Test
    func aFinishedMatchStopsTheLoopAndReportsTheOutcome() {
        var run = BumpSoccerPracticeRun(level: .hard, seed: bsmSeed)
        var frames = 0
        while !run.isFinished && frames < 20_000 {
            run.advance(nanoseconds: 33_333_333)
            frames += 1
        }
        #expect(run.isFinished && run.game.isOver)
        #expect(!run.runsFrameLoop && !run.holdsActivity)
        #expect(run.advance(nanoseconds: 33_333_333) == 0)
        let outcome = try? #require(run.outcome)
        // 가만히 선 사람은 어려운 컴퓨터에게 진다(결과가 실제 점수에서 나오는가).
        #expect(outcome == .loss && run.theirGoals > run.myGoals, "\(run.myGoals):\(run.theirGoals) \(String(describing: outcome))")
        #expect(run.resultLine.hasPrefix(BumpSoccerNoticeText.headline(.loss)))
    }

    /// 없으면: 골 뒤 다시 놓기(몸 · 공이 시작 자리로 옮겨짐)를 보간이 판을 가로질러 미끄러뜨려도 초록이다.
    @Test
    func interpolationDoesNotSlideTeleports() {
        let a = BumpSoccerPose(ballX: 10, ballY: 100, leftX: 50, leftY: 18, rightX: 200, rightY: 18)
        let b = BumpSoccerPose(ballX: 14, ballY: 100, leftX: 250, leftY: 18, rightX: 202, rightY: 18)
        let mid = BumpSoccerPose.mix(a, b, t: 0.5)
        #expect(mid.ballX == 12 && mid.rightX == 201, "보통 걸음은 섞는다")
        #expect(mid.leftX == 250, "200pt 옮겨 놓은 몸을 섞었다(\(mid.leftX))")
    }

    // MARK: 모델(창 상태)

    /// 없으면: 고른 세기를 잊거나(다음 판이 늘 보통), 결과가 뜬 순간의 누름이 바로 다음 판을 열어도 초록이다.
    @Test(.gomokuDefaultsCleanup)
    func theModelRemembersTheLevelAndLocksResultButtonsForOneSecond() {
        let defaults = GomokuTestDefaults.make("bsm-level")
        let fresh = BumpSoccerPracticeModel(defaults: defaults)
        #expect(fresh.level == .normal, "처음엔 보통")
        fresh.start(.hard)
        #expect(fresh.screen == .match && fresh.run?.level == .hard)
        let again = BumpSoccerPracticeModel(defaults: defaults)
        #expect(again.level == .hard, "마지막 세기를 기억하지 못한다")

        var clock: TimeInterval = 100
        fresh.uptime = { clock }
        var finished = BumpSoccerPracticeRun(level: .hard, seed: bsmSeed)
        while !finished.isFinished { finished.advance(nanoseconds: 33_333_333) }
        fresh.setRunForTesting(finished)
        #expect(fresh.phase == .finished)
        clock = 100.5
        #expect(!fresh.again() && !fresh.toLobby() && fresh.screen == .match, "0.5초 만의 누름을 받았다")
        clock = 101.01
        #expect(fresh.again(), "1초 뒤에도 [다시 하기]가 안 된다")
        #expect(fresh.phase == .playing && fresh.run?.ticksRun == 0 && fresh.run?.level == .hard)
    }

    /// 없으면: ← 와 A 를 함께 누르다 하나를 떼면 멈추거나, 창이 키를 잃은 뒤 눌림이 남아 혼자 달리거나, esc 가 정지 · 이어하기를 못 해도 초록이다.
    @Test(.gomokuDefaultsCleanup)
    func keysHoldReleasePauseAndClearOnResign() {
        let moved = bsmModel()
        let still = bsmModel()
        moved.makeSeed = { bsmSeed }
        still.makeSeed = { bsmSeed }
        moved.start(.easy)
        still.start(.easy)
        for _ in 0..<60 { moved.advance(nanoseconds: 25_000_000); still.advance(nanoseconds: 25_000_000) }   // 시작 연출 지남
        moved.apply(.press(.left, keyCode: 123))
        moved.apply(.press(.left, keyCode: 0))
        moved.apply(.release(.left, keyCode: 123))
        for _ in 0..<20 { moved.advance(nanoseconds: 25_000_000); still.advance(nanoseconds: 25_000_000) }
        let mx = moved.run!.game.bodyL.x, sx = still.run!.game.bodyL.x
        #expect(mx < sx, "A 를 누르고 있는데 안 움직였다(\(mx) vs \(sx))")

        moved.windowDidResignKey()
        #expect(moved.phase == .paused && moved.leftKeys.isEmpty, "키를 잃었는데 정지 안 됨 / 눌림이 남음")
        moved.apply(.press(.escape, keyCode: 53))
        #expect(moved.phase == .countdown, "esc 가 이어하기(3-2-1)를 안 연다")
        moved.apply(.press(.escape, keyCode: 53))
        #expect(moved.phase == .paused, "3-2-1 중 esc 가 다시 정지하지 않는다")
        moved.quit()
        #expect(moved.screen == .lobby && moved.run == nil && !moved.takesKeys)
    }

    /// 없으면: 정지 · 결과 · 로비에서도 App Nap 을 붙들어(유휴 CPU) 두거나, 판이 도는데 놓아도 초록이다. 활동은 한 번만 쥔다.
    @Test(.gomokuDefaultsCleanup)
    func activityHoldFollowsTheFrameLoop() {
        var begun = 0, ended = 0
        let hold = BumpSoccerActivityHold(begin: { _ in begun += 1; return NSObject() }, end: { _ in ended += 1 })
        let model = bsmModel()
        var heard: [Bool] = []
        model.onHoldingActivityChange = { heard.append($0); hold.set($0) }
        model.start(.normal)
        model.advance(nanoseconds: 25_000_000)
        model.pause()
        model.resume()
        model.quit()
        #expect(heard == [true, false, true, false], "\(heard)")
        #expect(begun == 2 && ended == 2 && !hold.isHolding)
        hold.set(true); hold.set(true)
        #expect(begun == 3, "같은 값 두 번에 활동을 둘 쥐었다")
    }

    // MARK: 키 규칙

    /// 없으면: 남의 창 키를 삼키거나, 로비 · 결과의 스페이스를 빼앗거나, ⌘ 섞인 뗌을 버려 눌림이 남거나, 키 반복이 연타가 되어도 초록이다.
    @Test(.gomokuDefaultsCleanup)
    func theKeyRuleTable() {
        typealias R = BumpSoccerKeyRule
        #expect(R.control(forKeyCode: 123) == .left && R.control(forKeyCode: 0) == .left)
        #expect(R.control(forKeyCode: 124) == .right && R.control(forKeyCode: 2) == .right)
        #expect(R.control(forKeyCode: 126) == .jump && R.control(forKeyCode: 13) == .jump)
        #expect(R.control(forKeyCode: 49) == .kick && R.control(forKeyCode: 53) == .escape)
        #expect(R.control(forKeyCode: 40) == nil && R.control(forKeyCode: 125) == nil)
        let press = R.handle(keyCode: 49, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(press.consumed && press.command == .press(.kick, keyCode: 49))
        #expect(R.handle(keyCode: 49, isUp: false, isRepeat: false, hasModifier: false, belongs: false, live: true) == (false, nil))
        #expect(R.handle(keyCode: 49, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: false) == (false, nil))
        #expect(R.handle(keyCode: 123, isUp: false, isRepeat: true, hasModifier: false, belongs: true, live: true) == (true, nil))
        #expect(R.handle(keyCode: 123, isUp: false, isRepeat: false, hasModifier: true, belongs: true, live: true) == (false, nil))
        let up = R.handle(keyCode: 123, isUp: true, isRepeat: false, hasModifier: true, belongs: true, live: true)
        #expect(up.consumed && up.command == .release(.left, keyCode: 123), "⌘ 섞인 뗌을 버렸다")
        #expect(R.handle(keyCode: 40, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true) == (false, nil))

        // 창이 없으면(남의 창) 모니터 판정이 아무것도 안 삼키고 판도 안 바꾼다.
        let model = bsmModel()
        model.start(.normal)
        let before = model.run
        #expect(!BumpSoccerKeys.handle(keyCode: 49, isUp: false, eventWindow: nil, gameWindow: nil, model: model))
        #expect(model.run == before)
        #expect(model.takesKeys)
    }

    // MARK: 그림 저장소

    /// 없으면: 주입한 로컬 그림을 못 읽거나, 잘못 올린 그림(비율이 다른 판)을 그대로 그리거나, 시험이 디스크 캐시 · 네트워크를 타도 초록이다.
    @Test
    func theArtStoreReadsInjectedFilesAndRejectsWrongShapes() throws {
        let dir = bsmTempDir("art")
        try bsmPNG(width: 146, height: 151).write(to: dir.appendingPathComponent("bg_prac_normal@2x.png"))
        try bsmPNG(width: 100, height: 100).write(to: dir.appendingPathComponent("board@2x.png"))
        try bsmPNG(width: 48, height: 48).write(to: dir.appendingPathComponent("ball@2x.png"))
        let art = BumpSoccerArt(cacheDirectory: dir, readsCache: true, usesNetwork: false)
        #expect(art.image(.skyDusk) != nil, "주입한 하늘을 못 읽었다")
        #expect(art.image(.ball) != nil)
        #expect(art.image(.board) == nil, "정사각 그림을 점수판(420×117)으로 받았다")
        #expect(art.image(.skyNight) == nil)
        #expect(art.sprites(for: .dusk).loadedCount == 2 && art.sprites(for: .night).loadedCount == 1)
        // ★ 기준선: 같은 폴더라도 캐시를 안 읽는 저장소(시험 기본값)는 아무것도 없다.
        let blind = BumpSoccerArt(cacheDirectory: dir, readsCache: false, usesNetwork: false)
        #expect(blind.image(.skyDusk) == nil)
        #expect(!BumpSoccerArt.shared.readsCache && !BumpSoccerArt.shared.usesNetwork, "시험 중 공용 저장소가 디스크 · 네트워크를 탄다")
        #expect(BumpSoccerArt.Kind.allCases.count == 10)
    }

    /// 없으면: 받는 주소가 버킷 · 폴더 · 배를 틀리거나, 404 · 서버 오류 · 이상한 그림의 판정이 뒤바뀌거나, 바꾼 그림이 화면에 안 서도 초록이다.
    @Test
    func theArtStoreFollowsConditionalResponses() throws {
        let dir = bsmTempDir("cond")
        let art = BumpSoccerArt(cacheDirectory: dir, readsCache: true, usesNetwork: false,
                                projectURL: URL(string: "https://example.invalid")!)
        #expect(art.remoteURL(.ball).absoluteString == "https://example.invalid/storage/v1/object/public/game-art/bump_soccer/ball@2x.png")
        #expect(BumpSoccerArt.Kind.skyNight.remotePath(scale: 3) == "bump_soccer/bg_prac_hard@3x.png")
        let good = bsmPNG(width: 128, height: 88)
        let bad = bsmPNG(width: 128, height: 128)
        #expect(BumpSoccerArt.outcome(status: 200, data: good, kind: .pong) == .replace)
        #expect(BumpSoccerArt.outcome(status: 200, data: bad, kind: .pong) == .keep)
        #expect(BumpSoccerArt.outcome(status: 404, data: Data(), kind: .pong) == .revert)
        #expect(BumpSoccerArt.outcome(status: 400, data: Data(#"{"error":"not_found"}"#.utf8), kind: .pong) == .revert)
        #expect(BumpSoccerArt.outcome(status: 400, data: Data(#"{"error":"bad"}"#.utf8), kind: .pong) == .keep)
        #expect(BumpSoccerArt.outcome(status: 503, data: good, kind: .pong) == .keep)

        #expect(art.image(.pong) == nil)
        let before = art.revision.count
        #expect(art.absorb(kind: .pong, status: 200, data: good, etag: "\"e1\"", lastModified: nil) == .replace)
        #expect(art.image(.pong) != nil && art.revision.count == before + 1, "받은 그림이 서지 않았다")
        #expect(art.conditionalRequest(.pong).value(forHTTPHeaderField: "If-None-Match") == "\"e1\"")
        #expect(art.conditionalRequest(.kick).value(forHTTPHeaderField: "If-None-Match") == nil, "캐시 없는 그림에 조건을 달았다")
        art.absorb(kind: .pong, status: 500, data: Data())
        #expect(art.image(.pong) != nil, "서버 오류에 그림을 버렸다")
        art.absorb(kind: .pong, status: 404, data: Data())
        #expect(art.image(.pong) == nil && !FileManager.default.fileExists(atPath: art.cacheFile(.pong).path), "없는 개체인데 캐시가 남았다")
    }

    // MARK: 사이드바 아홉째 문

    /// 없으면: 문이 목록 끝이 아니거나(자리표가 엉뚱한 문으로 감), 독립 창 등록이 빠져 미니게임 모니터가 이 창의 스페이스를 삼키거나,
    /// 없는 기호로 빈 칸이 그려지거나, 이름이 말줄임으로 잘려도 초록이다.
    @Test
    func theNinthDoorIsTheBumpSoccerDoor() {
        #expect(MiniGameDuelDoor.allCases.last == .bumpSoccer && MiniGameDuelDoor.allCases.count == 9)
        let layout = MiniGameWindowLayout.self
        #expect(layout.sidebarDuelRows == 9 && layout.sidebarDuelRowsHeight == 410)
        #expect(layout.sidebarDuelViewportHeight == 202, "혼자 하기 넷째 줄이 있는 가지라 같이 하기 칸은 202 그대로")
        #expect(layout.sidebarDuelRowsHeight + layout.sidebarDuelFadeHeight - layout.sidebarDuelViewportHeight == 224)
        #expect(MiniGameSpaceKey.standaloneWindowIDs.contains(CheckBumpSoccerWindowController.frameAutosaveName))
        #expect(CheckBumpSoccerWindowController.frameAutosaveName == "check.bump-soccer.window")
        #expect(MiniGameBumpSoccerEntryButton.title == "아잉 박치기 축구")
        #expect(NSImage(systemSymbolName: MiniGameBumpSoccerEntryButton.icon, accessibilityDescription: nil) != nil)
        #expect(MiniGameBumpSoccerEntryButton.icon != AlkkagiEntryIcon.resolved && MiniGameBumpSoccerEntryButton.icon != CrossyDuelEntryIcon.symbol)
        #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(bumpSoccer: true)) == .bumpSoccer)
        #expect(!MiniGameDuelInvites(alkkagi: true)[.bumpSoccer])

        // 이름 폭: 줄 글자 칸 = 줄 폭 − 여백(6+9) − 아이콘 − 사이 셋(10×3) − 새 창 표시(13).
        let room = layout.sidebarRowWidth - 15 - layout.sidebarIconSize - 30 - 13
        let width = (MiniGameBumpSoccerEntryButton.title as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width
        #expect(width > room, "★ 기준선: 줄임 없이도 들어간다면 줄임 하한이 필요 없다(\(width) ≤ \(room))")
        #expect(width * MiniGameBumpSoccerEntryButton.titleMinimumScale <= room, "줄여도 안 들어간다 — 말줄임이 된다(\(width) × 하한 > \(room))")
        let alkkagi = (MiniGameAlkkagiEntryButton.title as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width
        #expect(alkkagi <= room, "이웃 문은 줄이지 않고 들어간다")
    }

    /// 없으면: 문을 눌러도 창 고리를 안 부르거나, 미니게임 창이 남아 두 창이 겹치거나, 닫을 때 미니게임 창으로 못 돌아와도 초록이다.
    @Test(.gomokuDefaultsCleanup)
    func theDoorOpensTheWindowHookAndClosesTheMiniGamePanel() {
        let host = "bump-soccer-door-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in nil }
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: GomokuStubProtocol.session())
        let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: GomokuTestDefaults.make("bsm-door"), workspaceNotifications: nil)
        BSMRetention.stores.append(store)
        var presented = 0
        let saved = BumpSoccerWindowDoor.present
        BumpSoccerWindowDoor.present = { presented += 1 }
        defer { BumpSoccerWindowDoor.present = saved }
        store.isMiniGamePanelVisible = true
        store.openBumpSoccerFromMiniGame()
        #expect(presented == 1 && !store.isMiniGamePanelVisible && store.miniGameDuelReturn == .bumpSoccer)
        store.duelWindowDidClose(.bumpSoccer, byUser: false)
        #expect(store.miniGameDuelReturn == nil && !store.isMiniGamePanelVisible, "프로그램 닫기가 미니게임 창을 띄웠다")
        // ★ 기준선: 고리가 비어 있으면(시험 기본) 창은 안 뜨고 미니게임 창만 내려간다.
        BumpSoccerWindowDoor.present = nil
        store.isMiniGamePanelVisible = true
        store.openBumpSoccerFromMiniGame()
        #expect(presented == 1)
        store.closeMiniGamePanel()
    }

    // MARK: 소스 · 상표

    /// 없으면: 맥 화면 파일(이름 · 주석 · 문구)에 원작 이름이 끼거나, 판 그리기에 흐림 · 필터 · 리터럴 1/60 · 타이머가 들어와도 초록이다.
    @Test
    func macFilesCarryNoTrademarkAndNoForbiddenDrawing() throws {
        let root = CheckCoreSourceLayout.repoRoot
        let mac = root.appendingPathComponent("Sources/check", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: mac.path).filter { $0.contains("BumpSoccer") }.sorted()
        #expect(names.count >= 5, "\(names)")
        var files = names.map { mac.appendingPathComponent($0) }
        files.append(root.appendingPathComponent("Sources/CheckCore/BumpSoccerPracticeRun.swift"))
        files.append(root.appendingPathComponent("Sources/CheckCore/BumpSoccerPracticeText.swift"))
        files.append(URL(fileURLWithPath: #filePath))
        // ★ 기준선: 훑기가 금지어를 실제로 잡는다.
        #expect(BumpSoccerEngineTests.containsBanned("x " + ["Head", "Soccer"].joined(separator: " ")) != nil)
        for f in files {
            let text = try String(contentsOf: f, encoding: .utf8)
            #expect(BumpSoccerEngineTests.containsBanned(f.lastPathComponent) == nil, "파일 이름 \(f.lastPathComponent)")
            #expect(BumpSoccerEngineTests.containsBanned(text) == nil, "\(f.lastPathComponent) 에 금지어")
        }
        let forbidden = ["addFilter", "drawLayer", ".blur(", "1/60", "1.0 / 60", "Timer.", "CACurrentMediaTime", "repeatForever"]
        // ★ 기준선: 주석을 걷는 훑기가 코드 줄의 금지 낱말은 잡는다.
        #expect(V0317ShopTests.stripped("let t = Timer.scheduledTimer // x").contains("Timer."))
        for name in names {
            let code = V0317ShopTests.stripped(try String(contentsOf: mac.appendingPathComponent(name), encoding: .utf8))
            for word in forbidden {
                #expect(!code.contains(word), "\(name) 에 \(word)")
            }
        }
    }

    // MARK: 렌더(연습 세 하늘 × 판 중 · 골! · 결과)

    /// 없으면: 세 하늘이 같은 그림이거나, '골!' 이 안 서거나, 결과 카드가 판을 안 덮거나, 옆 카드 골 숫자가 판과 다른 색이어도 초록이다.
    /// 장면은 같은 씨앗 · 같은 사람 흉내로 세우고, 단언은 **값 하나만 다른 장면**(판 중 ↔ 골 · 결과 · 다른 하늘)과 맞댄다.
    @Test(.gomokuDefaultsCleanup)
    func rendersThreeSkiesTimesPlayingGoalAndResult() throws {
        let art = bsmArt()
        let players = BumpSoccerFaces.players()
        let me = ChessPlayerFace(name: "콩이", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
        var skyLuma: [BumpSoccerPracticeLevel: Double] = [:]
        for (index, level) in BumpSoccerPracticeLevel.allCases.enumerated() {
            var run = BumpSoccerPracticeRun(level: level, seed: bsmSeed + UInt64(index))
            var playing: BumpSoccerPracticeRun?
            var goal: BumpSoccerPracticeRun?
            var steps = 0
            while !run.isFinished && steps < 20_000 {
                bsmBot(&run)
                run.advance(nanoseconds: bsmOneTick)
                steps += 1
                if playing == nil, run.game.tickNo >= 700, run.game.phase == .live, !run.liveEffects.isEmpty { playing = run }
                if playing == nil, run.game.tickNo >= 1_100, run.game.phase == .live { playing = run }
                if goal == nil, run.game.ticksSinceGoal == 30 { goal = run }
            }
            let playingRun = try #require(playing)
            let goalRun = try #require(goal, "\(level) 판에 골이 없다")
            #expect(run.isFinished)

            func shot(_ r: BumpSoccerPracticeRun, _ name: String) throws -> BSMPixels {
                let model = bsmModel()
                model.setRunForTesting(r)
                if r.isFinished { model.unlockResultForTesting() }
                let view = BumpSoccerPanel(model: model, me: { me }, art: art, players: players)
                let rep = try #require(CheckRenderSettle.bitmap(view, scale: 2), "\(name) 렌더 실패")
                bsmSave(rep, name)
                return try #require(BSMPixels(rep))
            }
            let tag = "practice-\(level.rawValue)"
            let p = try shot(playingRun, "\(tag)-1-playing")
            let g = try shot(goalRun, "\(tag)-2-goal")
            let r = try shot(run, "\(tag)-3-result")
            #expect(p.width == 1_776 && p.height == 940, "창 888×470 @2x 가 아니다(\(p.width)×\(p.height))")

            // '골!' 크림 글자 — 골 장면 가운데에만.
            let popArea = bsmCanvasRect(CGRect(x: 106, y: 128, width: 80, height: 36))
            let cream = { (c: (Int, Int, Int)) in bsmNear(c, 0xFF, 0xF8, 0xEA, 18) }
            let goalCream = g.count(in: popArea) { cream(($0, $1, $2)) }
            let playCream = p.count(in: popArea) { cream(($0, $1, $2)) }
            print("[박치기 렌더] \(level) 골! 크림 \(goalCream)px · 판 중 \(playCream)px")
            #expect(goalCream > playCream + 150, "\(level) 골 장면에 '골!' 이 안 섰다(\(goalCream) vs \(playCream))")

            // 결과 카드 남색 안쪽 — 결과 장면에서만 넓게.
            let cardInner = bsmCanvasRect(CGRect(x: 40, y: 150, width: 150, height: 60))
            let navy = { (c: (Int, Int, Int)) in bsmNear(c, 0x1E, 0x21, 0x42, 14) }
            let resultNavy = r.count(in: cardInner) { navy(($0, $1, $2)) }
            let playNavy = p.count(in: cardInner) { navy(($0, $1, $2)) }
            #expect(resultNavy > playNavy + 4_000, "\(level) 결과 카드가 판을 안 덮었다(\(resultNavy) vs \(playNavy))")

            // 옆 카드 골 숫자 색 — 나(연보라)는 왼쪽 카드, 살구는 오른쪽 카드(골이 있을 때).
            let leftNumber = CGRect(x: 20, y: 72 + 200, width: 232, height: 70)
            let rightNumber = CGRect(x: 636, y: 72 + 200, width: 232, height: 70)
            let lilac = { (c: (Int, Int, Int)) in bsmNear(c, 0xBA, 0xA3, 0xFF, 22) }
            let apricot = { (c: (Int, Int, Int)) in bsmNear(c, 0xFF, 0xC9, 0x78, 22) }
            #expect(r.count(in: leftNumber) { lilac(($0, $1, $2)) } > 200, "왼쪽 카드 골 숫자가 연보라가 아니다")
            #expect(r.count(in: rightNumber) { lilac(($0, $1, $2)) } < 40, "오른쪽 카드에 연보라가 섰다")
            #expect(r.count(in: rightNumber) { apricot(($0, $1, $2)) } > 200, "오른쪽 카드 골 숫자가 살구가 아니다")

            skyLuma[level] = p.luma(in: bsmCanvasRect(CGRect(x: 30, y: 44, width: 232, height: 100)))
        }
        let morning = try #require(skyLuma[.easy]), dusk = try #require(skyLuma[.normal]), night = try #require(skyLuma[.hard])
        print("[박치기 렌더] 하늘 밝기 아침 \(morning) · 해질녘 \(dusk) · 밤 \(night)")
        #expect(morning > dusk + 0.08 && morning > night + 0.15, "세 하늘이 갈리지 않는다")
        #expect(dusk != night)
    }

    /// 없으면: 로비에 세기 단추가 없거나, 정지 가림막이 판을 덜 가려 가림막 뒤 판이 보여도 초록이다.
    @Test(.gomokuDefaultsCleanup)
    func rendersTheLobbyAndThePauseCover() throws {
        let art = bsmArt()
        let players = BumpSoccerFaces.players()
        let me = ChessPlayerFace(name: "콩이", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
        let lobby = bsmModel()
        let lobbyRep = try #require(CheckRenderSettle.bitmap(BumpSoccerPanel(model: lobby, me: { me }, art: art, players: players), scale: 2))
        bsmSave(lobbyRep, "practice-0-lobby")
        let lobbyPx = try #require(BSMPixels(lobbyRep))
        // 고른 세기(보통) 줄은 연보라 테 · 나머지는 아니다.
        let rowX = BumpSoccerWindowLayout.contentPadding + BumpSoccerWindowLayout.canvasSize.width + BumpSoccerWindowLayout.columnSpacing
        // 연보라(채도 — 파랑이 초록보다 60 넘게 큼): 흰 글자 가장자리(보랏빛 바탕에 섞인 회색)는 빼고 ▶ 기호만 센다.
        let lilac = { (c: (Int, Int, Int)) in bsmNear(c, 0xBA, 0xA3, 0xFF, 30) && c.2 - c.1 > 60 }
        let rowsTop: CGFloat = 72 + 18 + 70
        let rowStep = BumpSoccerWindowLayout.lobbyLevelRowHeight + 10
        let normalRow = CGRect(x: rowX, y: rowsTop + rowStep, width: 484, height: rowStep - 10)
        let easyRow = CGRect(x: rowX, y: rowsTop, width: 484, height: rowStep - 10)
        let n = lobbyPx.count(in: normalRow) { lilac(($0, $1, $2)) }, e = lobbyPx.count(in: easyRow) { lilac(($0, $1, $2)) }
        print("[박치기 렌더] 로비 보통 줄 연보라 \(n)px · 쉬움 줄 \(e)px")
        #expect(n > e + 100, "고른 세기 줄이 표시되지 않는다(\(n) vs \(e))")

        let model = bsmModel()
        model.makeSeed = { bsmSeed }
        model.start(.normal)
        for _ in 0..<120 { model.advance(nanoseconds: 25_000_000) }
        let playingRep = try #require(CheckRenderSettle.bitmap(BumpSoccerPanel(model: model, me: { me }, art: art, players: players), scale: 2))
        model.pause()
        let pausedRep = try #require(CheckRenderSettle.bitmap(BumpSoccerPanel(model: model, me: { me }, art: art, players: players), scale: 2))
        bsmSave(pausedRep, "practice-4-paused")
        let field = bsmCanvasRect(CGRect(x: 20, y: 230, width: 252, height: 60))
        let grass = { (c: (Int, Int, Int)) in c.1 > c.0 + 30 && c.1 > c.2 + 20 }
        let playGrass = try #require(BSMPixels(playingRep)).count(in: field) { grass(($0, $1, $2)) }
        let pausedGrass = try #require(BSMPixels(pausedRep)).count(in: field) { grass(($0, $1, $2)) }
        print("[박치기 렌더] 잔디 판 중 \(playGrass)px · 정지 \(pausedGrass)px")
        #expect(playGrass > 2_000 && pausedGrass == 0, "정지 가림막이 판을 다 가리지 않는다(\(pausedGrass))")
    }
}
