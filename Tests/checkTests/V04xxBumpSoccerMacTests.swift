import AppKit
import Foundation
import Observation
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

/// 창 한 장(연습만 도는 창 — 1:1 스토어 없음). 0.4.7 부터 창은 두 단계라(대기창 820×600 · 판 888×470) 렌더는 스냅샷 갈래로 그린다 —
/// 창이 없으니 창 단계를 알리지 않고(ImageRenderer 는 그 AppKit 뷰를 못 그린다) 대기창 칸을 잘라 그린다. 판 화면은 갈래와 상관없이 같다.
@MainActor
private func bsmPanel(_ model: BumpSoccerPracticeModel, me: ChessPlayerFace, art: BumpSoccerArt, players: BumpSoccerPlayers) -> some View {
    BumpSoccerPanel(model: model, me: { me }, art: art, players: players)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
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

/// 여러 스레드에서 쓰는 값 하나(관찰 콜백이 어느 스레드에서 불렸는가).
private final class BSMBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func set(_ value: Value) { lock.withLock { stored = value } }
}

/// 그림 받기 스텁 — 호스트별 응답기(바이트 · ETag · 늦춤 · 끊김) · 받은 요청 기록(방법 · 경로 · If-None-Match · 인증 머리).
/// 그림 저장소가 **진짜 받기 길**(`session.data(for:)` → `absorb`)을 밟게 한다 — 네트워크는 타지 않는다.
private final class BSMArtStub: URLProtocol {
    struct Reply: Sendable {
        var status = 200
        var data = Data()
        var etag: String?
        var delay: TimeInterval = 0
        var fails = false
    }

    struct Seen: Sendable, Equatable {
        let method: String
        let path: String
        let ifNoneMatch: String?
        let carriesCredential: Bool
    }

    typealias Handler = @Sendable (_ path: String, _ ifNoneMatch: String?) -> Reply

    private static let lock = NSLock()
    private nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    private nonisolated(unsafe) static var seenByHost: [String: [Seen]] = [:]

    static func register(host: String, handler: @escaping Handler) {
        lock.withLock {
            handlers[host] = handler
            seenByHost[host] = []
        }
    }

    static func seen(host: String) -> [Seen] { lock.withLock { seenByHost[host] ?? [] } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BSMArtStub.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let host = url.host ?? ""
        let ifNoneMatch = request.value(forHTTPHeaderField: "If-None-Match")
        let credential = request.value(forHTTPHeaderField: "Authorization") != nil || request.value(forHTTPHeaderField: "apikey") != nil
        let seen = Seen(method: request.httpMethod ?? "GET", path: url.path, ifNoneMatch: ifNoneMatch, carriesCredential: credential)
        let handler: Handler? = Self.lock.withLock {
            Self.seenByHost[host, default: []].append(seen)
            return Self.handlers[host]
        }
        let reply = handler?(url.path, ifNoneMatch) ?? Reply(status: 404)
        let job = BSMArtDelivery(proto: self, url: url, reply: reply)
        if reply.delay > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + reply.delay) { job.run() }
        } else {
            job.run()
        }
    }

    override func stopLoading() {}
}

private final class BSMArtDelivery: @unchecked Sendable {
    let proto: BSMArtStub
    let url: URL
    let reply: BSMArtStub.Reply

    init(proto: BSMArtStub, url: URL, reply: BSMArtStub.Reply) {
        self.proto = proto
        self.url = url
        self.reply = reply
    }

    func run() {
        if reply.fails {
            proto.client?.urlProtocol(proto, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        var headers = ["Content-Type": "image/png"]
        if let etag = reply.etag { headers["ETag"] = etag }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        proto.client?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !reply.data.isEmpty { proto.client?.urlProtocol(proto, didLoad: reply.data) }
        proto.client?.urlProtocolDidFinishLoading(proto)
    }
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

    /// 없으면: 끝난 판이 계속 걸음을 먹거나 루프 · App Nap 붙들기가 결과 화면에 남아도 초록이다 · 결과가 점수와 따로 놀아도 초록이다.
    /// (12-07: 판 하나의 승패를 박아 두면 코어가 AI 를 다듬을 때마다 깨진다 — K2 뒤 이 씨앗에서 가만히 선 사람이 어려움을 1:0 으로
    /// 이긴다(어려움 컴퓨터의 자책골 · 600판 셋에서 2~4%). 그래서 승패는 점수에서 따지고, 이김 · 짐이 둘 다 나오는지로 기준선을 가른다.)
    @Test
    func aFinishedMatchStopsTheLoopAndReportsTheOutcome() {
        func play(_ level: BumpSoccerPracticeLevel, _ seed: UInt64) -> BumpSoccerPracticeRun {
            var run = BumpSoccerPracticeRun(level: level, seed: seed)
            var frames = 0
            while !run.isFinished && frames < 20_000 {
                run.advance(nanoseconds: 33_333_333)
                frames += 1
            }
            return run
        }
        var run = play(.hard, bsmSeed)
        #expect(run.isFinished && run.game.isOver)
        #expect(!run.runsFrameLoop && !run.holdsActivity)
        #expect(run.advance(nanoseconds: 33_333_333) == 0)
        // 결과는 실제 점수에서 — 가만히 선 사람(어려움 한 판 + 쉬움 씨앗 여럿)은 이기기도 지기도 한다.
        var seen: Set<BumpSoccerOutcome> = []
        let games: [(BumpSoccerPracticeLevel, UInt64)] = [(.hard, bsmSeed)] + (0..<16).map { (.easy, bsmSeed &+ UInt64($0)) }
        for (level, seed) in games {
            let done = play(level, seed)
            let expected: BumpSoccerOutcome = done.myGoals > done.theirGoals ? .win : done.myGoals < done.theirGoals ? .loss : .draw
            #expect(done.isFinished && done.outcome == expected,
                    "\(level) \(seed): \(done.myGoals):\(done.theirGoals) \(String(describing: done.outcome))")
            #expect(done.resultLine.hasPrefix(BumpSoccerNoticeText.headline(expected)), "\(done.resultLine)")
            if let outcome = done.outcome { seen.insert(outcome) }
        }
        // ★ 기준선: 결과를 하나로 박는 결함(늘 짐 · 늘 이김)이면 둘 중 하나가 빈다.
        #expect(seen.contains(.win) && seen.contains(.loss), "이김 · 짐이 둘 다 안 나왔다 — \(seen)")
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
        // 맥 0.4.6 에서 윷놀이 · 줄다리기 · 언덕 1:1(서버 문) 뒤에 붙어 열두째 문. 0.4.4.1 에서 윷 · 줄다리기 줄을 내려(`hiddenFromSidebar`)
        // 레이아웃 줄은 아홉이다(언덕 1:1 은 줄 수에 없다 — 9×42 + 8×4 = 410).
        #expect(MiniGameDuelDoor.allCases.last == .bumpSoccer && MiniGameDuelDoor.allCases.count == 12)
        #expect(MiniGameDuelDoor.sidebarDoors.last == .bumpSoccer)
        let layout = MiniGameWindowLayout.self
        #expect(layout.sidebarDuelRows == 9 && layout.sidebarDuelRowsHeight == 410)
        #expect(layout.sidebarDuelViewportHeight == 202, "혼자 하기 넷째 줄이 있는 가지라 같이 하기 칸은 202 그대로")
        #expect(layout.sidebarDuelRowsHeight + layout.sidebarDuelFadeHeight - layout.sidebarDuelViewportHeight == 224)
        #expect(MiniGameSpaceKey.standaloneWindowIDs.contains(CheckBumpSoccerWindowController.frameAutosaveName))
        #expect(CheckBumpSoccerWindowController.frameAutosaveName == "check.bump-soccer.window")
        // S1: 사이드바는 짧은 이름(언덕 '언덕 드라이브' 와 같은 kind.shortTitle 꼴) · 창 머리글은 긴 이름.
        #expect(MiniGameBumpSoccerEntryButton.title == "박치기 축구")
        #expect(CheckBumpSoccerWindowController.windowTitle == "아잉 박치기 축구")
        #expect(NSImage(systemSymbolName: MiniGameBumpSoccerEntryButton.icon, accessibilityDescription: nil) != nil)
        #expect(MiniGameBumpSoccerEntryButton.icon != AlkkagiEntryIcon.resolved && MiniGameBumpSoccerEntryButton.icon != CrossyDuelEntryIcon.symbol)
        #expect(MiniGameDuelInvites.scrollTarget(from: nil, to: MiniGameDuelInvites(bumpSoccer: true)) == .bumpSoccer)
        #expect(!MiniGameDuelInvites(alkkagi: true)[.bumpSoccer])

        // 이름 폭: 줄 글자 칸 = 줄 폭 − 여백(6+9) − 아이콘 − 사이 셋(10×3) − 새 창 표시(13).
        let room = layout.sidebarRowWidth - 15 - layout.sidebarIconSize - 30 - 13
        let width = (MiniGameBumpSoccerEntryButton.title as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width
        #expect(width <= room, "짧은 이름이 줄이지 않고 들어가야 한다(\(width) > \(room))")
        #expect(MiniGameBumpSoccerEntryButton.titleMinimumScale == 1, "짧은 이름이라 줄임 하한이 필요 없다")
        let long = (BumpSoccerNoticeText.gameName as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width
        #expect(long > room, "★ 기준선: 긴 이름은 칸을 넘는다(그래서 짧은 이름 · \(long) ≤ \(room))")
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

    // MARK: 12-07 검토 — 키 굳음 · 그림 받기 · 서버 안 부름

    /// 없으면: → 를 누른 채 ⌘ 를 누르고 → 를 뗀 뒤(그 뗌이 사라지는 길) ⌘ 를 떼면 손 뗀 아잉이 혼자 달려도 초록이다. 수식키 사건에서
    /// `isARepeat` 를 읽어 앱이 죽어도, 수식키 사건을 삼켜 ⌘ 단축키가 죽어도, ⇧ 가 눌림을 놓아 달리다 서도 초록이다.
    /// 모니터와 같은 길(합성 NSEvent → `stroke(of:)` → `receive`)을 밟고, 기준선 둘(⌘ 없이 누른 채 · ⇧)과 엔진 값으로 맞댄다.
    @Test(.gomokuDefaultsCleanup)
    func aCommandPressReleasesHeldMovement() throws {
        #expect(BumpSoccerKeys.eventMask.contains(.flagsChanged), "모니터가 수식키 사건을 안 받는다")
        #expect(BumpSoccerKeys.eventMask.contains(.keyUp) && BumpSoccerKeys.eventMask.contains(.keyDown))
        func event(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags, keyCode: UInt16, isRepeat: Bool = false) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                          characters: "", charactersIgnoringModifiers: "", isARepeat: isRepeat, keyCode: keyCode))
        }
        // ★ 수식키 사건에서 isARepeat 를 읽으면 여기서 예외로 시험 프로세스가 죽는다(빨강).
        let command = try #require(BumpSoccerKeys.stroke(of: try event(.flagsChanged, [.command], keyCode: 55)))
        let shift = try #require(BumpSoccerKeys.stroke(of: try event(.flagsChanged, [.shift], keyCode: 56)))
        let lifted = try #require(BumpSoccerKeys.stroke(of: try event(.flagsChanged, [], keyCode: 55)))
        #expect(command == .modifiers(releasesHeld: true))
        #expect(shift == .modifiers(releasesHeld: false) && lifted == .modifiers(releasesHeld: false), "⇧ · 수식키 뗌이 눌림을 놓는다")
        #expect(BumpSoccerKeyRule.modifierReleasesHeld([.control]) && BumpSoccerKeyRule.modifierReleasesHeld([.option, .shift]))
        #expect(!BumpSoccerKeyRule.modifierReleasesHeld([.function, .numericPad]) && !BumpSoccerKeyRule.modifierReleasesHeld([.capsLock]),
                "화살표가 늘 달고 오는 깃발(fn · 숫자판)에 눌림을 놓는다 — 달리다 선다")
        let repeatDown = try #require(BumpSoccerKeys.stroke(of: try event(.keyDown, [], keyCode: 124, isRepeat: true)))
        #expect(repeatDown == .key(keyCode: 124, isUp: false, isRepeat: true, hasModifier: false, windowNumber: 0))
        let commandUp = try #require(BumpSoccerKeys.stroke(of: try event(.keyUp, [.command], keyCode: 124)))
        #expect(commandUp == .key(keyCode: 124, isUp: true, isRepeat: false, hasModifier: true, windowNumber: 0))

        let held = bsmModel("bsm-mod-held"), withCommand = bsmModel("bsm-mod-cmd"), withShift = bsmModel("bsm-mod-shift")
        for model in [held, withCommand, withShift] {
            model.makeSeed = { bsmSeed }
            model.start(.easy)
            for _ in 0..<60 { model.advance(nanoseconds: 25_000_000) }   // 시작 연출 지남
            model.apply(.press(.right, keyCode: 124))
            for _ in 0..<4 { model.advance(nanoseconds: 25_000_000) }
        }
        #expect(held.run?.game.bodyL.vx ?? 0 > 0, "전제: → 를 누르면 달린다")
        // 수식키 사건은 삼키지 않는다(⌘ 단축키가 살아야 한다) · 정지하지 않는다.
        #expect(!BumpSoccerKeys.receive(command, eventWindow: nil, gameWindow: nil, model: withCommand), "⌘ 사건을 삼켰다")
        #expect(!BumpSoccerKeys.receive(shift, eventWindow: nil, gameWindow: nil, model: withShift))
        #expect(withCommand.rightKeys.isEmpty && withCommand.phase == .playing, "⌘ 가 눌림을 안 놓았다 / 판을 멈췄다")
        #expect(withShift.rightKeys == [124])
        for model in [held, withCommand, withShift] {
            for _ in 0..<4 { model.advance(nanoseconds: 25_000_000) }
        }
        let heldVX = held.run?.game.bodyL.vx ?? 0, commandVX = withCommand.run?.game.bodyL.vx ?? -1
        #expect(heldVX > 0 && commandVX == 0, "⌘ 뒤에도 달린다(⌘ \(commandVX) · 누른 채 \(heldVX))")
        #expect(withShift.run?.game.fingerprint() == held.run?.game.fingerprint(), "⇧ 가 눌림을 놓았다")
        #expect(withCommand.run?.game.fingerprint() != held.run?.game.fingerprint())
    }

    /// 없으면: 느린 받기가 첫 그리기를 막거나, 받은 그림이 안 서거나, 관찰 값이 메인 밖에서 올라 화면이 메인 밖에서 깨거나, 그림 받기가 공개 그림 말고
    /// 다른 서버 길(rpc · 인증 머리)을 타거나, 다음 실행의 조건부 요청 · 304 · 404 · 끊김 · 모양 틀린 그림이 캐시를 망가뜨려도 초록이다.
    /// 그림 저장소가 진짜 받기 길(세션 → `absorb`)을 밟는다 — 스텁 프로토콜이라 네트워크는 타지 않는다.
    @Test
    func theArtLoaderFetchesSlowlyOffTheDrawingPathAndOnlyPublicArt() async throws {
        let host = "bsm-art-\(UUID().uuidString.prefix(8))".lowercased()
        let dir = bsmTempDir("fetch")
        let sky = bsmPNG(width: 146, height: 151), ball = bsmPNG(width: 48, height: 48), square = bsmPNG(width: 100, height: 100)
        BSMArtStub.register(host: host) { path, _ in
            if path.hasSuffix("/bg_prac_normal@2x.png") { return .init(data: sky, etag: "\"s1\"", delay: 0.4) }
            if path.hasSuffix("/ball@2x.png") { return .init(data: ball, etag: "\"b1\"") }
            if path.hasSuffix("/board@2x.png") { return .init(data: square) }      // 모양이 틀린 그림
            if path.hasSuffix("/fx_pong@2x.png") { return .init(fails: true) }    // 끊김
            return .init(status: 404)
        }
        let art = BumpSoccerArt(cacheDirectory: dir, readsCache: true, usesNetwork: true,
                                projectURL: try #require(URL(string: "http://\(host)")), session: BSMArtStub.session())
        let bumpedOnMain = BSMBox<Bool?>(nil)
        withObservationTracking { _ = art.revision.count } onChange: { bumpedOnMain.set(Thread.isMainThread) }
        #expect(art.pendingRefresh == nil, "그림을 묻기도 전에 받기를 열었다")

        let clock = ContinuousClock()
        let started = clock.now
        #expect(art.image(.skyDusk) == nil, "받기 전인데 하늘이 있다")
        #expect(clock.now - started < .milliseconds(200), "첫 그리기가 느린 받기(0.4초)를 기다렸다")
        let task = try #require(art.pendingRefresh, "첫 조회가 받기를 안 열었다")
        _ = art.sprites(for: .dusk)
        #expect(art.pendingRefresh == task, "받기를 두 번 열었다")
        await task.value
        let deadline = clock.now + .seconds(3)
        while art.revision.count < 2 && clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(art.revision.count == 2, "바꾼 그림 둘(하늘 · 공)만큼 관찰 값이 안 올랐다(\(art.revision.count))")
        #expect(bumpedOnMain.value == true, "그림 관찰 값이 메인 밖에서 올랐다(\(String(describing: bumpedOnMain.value)))")
        #expect(art.image(.skyDusk) != nil && art.image(.ball) != nil, "받은 그림이 안 섰다")
        #expect(art.image(.board) == nil && art.image(.pong) == nil && art.image(.kick) == nil, "모양 틀림 · 끊김 · 404 가 그림을 세웠다")
        let seen = BSMArtStub.seen(host: host)
        #expect(seen.count == BumpSoccerArt.Kind.allCases.count, "받기 \(seen.count) 번(종류 \(BumpSoccerArt.Kind.allCases.count))")
        #expect(seen.allSatisfy { $0.method == "GET" && $0.path.hasPrefix("/storage/v1/object/public/game-art/bump_soccer/")
                    && $0.path.hasSuffix("@2x.png") && !$0.carriesCredential },
                "공개 그림 GET 말고 다른 길을 탔다: \(seen.filter { !$0.path.contains("/game-art/bump_soccer/") }.map(\.path))")
        #expect(seen.allSatisfy { $0.ifNoneMatch == nil }, "캐시 없는 첫 받기에 조건을 달았다")

        // 공 아이콘(머리글 · 옆 카드)처럼 `image(_:)` 하나만 읽은 화면도 받은 그림이 서면 깨어난다(그 화면은 `sprites(for:)` 를 안 거친다).
        let iconWoke = BSMBox(false)
        withObservationTracking { _ = art.image(.kick) } onChange: { iconWoke.set(true) }
        #expect(art.absorb(kind: .kick, status: 200, data: bsmPNG(width: 128, height: 119)) == .replace)
        #expect(iconWoke.value, "image(_:) 만 읽은 화면(공 아이콘)이 받은 그림에 안 깨어난다 — 프로세스 내내 벡터로 남는다")
        #expect(art.image(.kick) != nil)

        // 다음 실행(새 저장소 · 같은 캐시): 캐시에서 바로 그리고, 받은 그림만 조건을 달고, 304 = 그대로 · 404 = 캐시를 지우고 벡터 · 끊김 = 그대로.
        let host2 = "bsm-art2-\(UUID().uuidString.prefix(8))".lowercased()
        BSMArtStub.register(host: host2) { path, ifNoneMatch in
            if path.hasSuffix("/bg_prac_normal@2x.png") { return ifNoneMatch == "\"s1\"" ? .init(status: 304) : .init(data: square) }
            if path.hasSuffix("/ball@2x.png") { return .init(status: 404) }
            return .init(fails: true)
        }
        let next = BumpSoccerArt(cacheDirectory: dir, readsCache: true, usesNetwork: true,
                                 projectURL: try #require(URL(string: "http://\(host2)")), session: BSMArtStub.session())
        #expect(next.image(.skyDusk) != nil && next.image(.ball) != nil, "다음 실행이 캐시에서 바로 안 그린다")
        await next.pendingRefresh?.value
        let seen2 = BSMArtStub.seen(host: host2)
        #expect(seen2.first { $0.path.hasSuffix("/bg_prac_normal@2x.png") }?.ifNoneMatch == "\"s1\"", "하늘 받기에 조건이 없다")
        #expect(seen2.first { $0.path.hasSuffix("/ball@2x.png") }?.ifNoneMatch == "\"b1\"")
        #expect(seen2.first { $0.path.hasSuffix("/fx_kick2@2x.png") }?.ifNoneMatch == nil, "ETag 없이 받은 그림에 조건을 달았다")
        #expect(seen2.first { $0.path.hasSuffix("/fx_dizzy@2x.png") }?.ifNoneMatch == nil, "캐시 없는 그림에 조건을 달았다")
        #expect(next.image(.kick) != nil, "끊김에 캐시를 버렸다")
        #expect(next.image(.skyDusk) != nil, "304 에 하늘을 버렸다")
        #expect(next.image(.ball) == nil && !FileManager.default.fileExists(atPath: next.cacheFile(.ball).path), "404 인데 공 캐시가 남았다")
    }

    /// 없으면: 연습 한 판(사이드바 문 → 판 → 끝 → 다시 하기 → 그만하기 → 창 닫힘)이 서버를 불러 순위 · 루비 · 미션에 세도 초록이다.
    /// 스토어는 부름을 적는 스텁 서버에 묶는다. ★ 기준선: 같은 스텁이 그 호스트의 부름을 실제로 센다.
    @Test(.gomokuDefaultsCleanup)
    func aWholePracticeMatchNeverCallsTheServer() async throws {
        let host = "bump-soccer-quiet-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in nil }
        let service = SupabaseWorkService(projectURL: try #require(URL(string: "http://\(host)")), anonKey: "anon-test-key",
                                          session: GomokuStubProtocol.session())
        let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                                   defaults: GomokuTestDefaults.make("bsm-quiet"), workspaceNotifications: nil)
        BSMRetention.stores.append(store)
        let model = bsmModel("bsm-quiet-model")
        model.makeSeed = { bsmSeed }
        var now: TimeInterval = 500
        model.uptime = { now }
        let saved = BumpSoccerWindowDoor.present
        BumpSoccerWindowDoor.present = { model.start(.hard) }
        defer { BumpSoccerWindowDoor.present = saved }
        try await Task.sleep(for: .milliseconds(200))   // 스토어가 만들어지며 여는 일이 있으면 먼저 끝나게
        let before = GomokuStubProtocol.calls(host: host).count

        store.isMiniGamePanelVisible = true
        store.openBumpSoccerFromMiniGame()
        #expect(model.screen == .match && model.run?.level == .hard, "문이 연습 판을 안 열었다")
        var frames = 0
        while model.phase != .finished && frames < 30_000 {
            if frames % 7 == 0 { model.apply(.press(.kick, keyCode: 49)) }
            model.advance(nanoseconds: 33_333_333)
            frames += 1
        }
        #expect(model.phase == .finished && model.run?.outcome != nil, "판이 안 끝났다(\(frames) 프레임)")
        now += 2
        #expect(model.again(), "결과 뒤 [다시 하기]")
        for _ in 0..<200 { model.advance(nanoseconds: 33_333_333) }
        model.quit()
        store.duelWindowDidClose(.bumpSoccer, byUser: false)
        try await Task.sleep(for: .milliseconds(300))   // 떼어 낸 작업이 부를 틈
        let during = GomokuStubProtocol.calls(host: host).count - before
        #expect(during == 0, "연습 한 판이 서버를 \(during) 번 불렀다: \(GomokuStubProtocol.calls(host: host).suffix(during).map(\.rpc))")

        // ★ 기준선: 이 스텁은 그 호스트의 부름을 센다.
        _ = try? await GomokuStubProtocol.session().data(from: try #require(URL(string: "http://\(host)/rest/v1/rpc/bsm_probe")))
        #expect(GomokuStubProtocol.count(host: host, rpc: "bsm_probe") == 1, "스텁이 부름을 못 센다 — 위 0 이 아무것도 안 잰다")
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
                let view = bsmPanel(model, me: me, art: art, players: players)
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

    /// 없으면: 로비에 세기 칸이 없거나(고른 세기가 표시되지 않거나), 정지 가림막이 판을 덜 가려 가림막 뒤 판이 보여도 초록이다.
    /// 0.4.7 대기창(820×600 · 공용 틀): 세기는 왼쪽 칸 연습 카드의 세 칸 고르기 — 고른 칸은 이름이 강조색(공용 토큰)이고 칸이 밝다.
    @Test(.gomokuDefaultsCleanup)
    func rendersTheLobbyAndThePauseCover() throws {
        let art = bsmArt()
        let players = BumpSoccerFaces.players()
        let me = ChessPlayerFace(name: "콩이", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
        let lobby = bsmModel()
        let lobbyRep = try #require(CheckRenderSettle.bitmap(bsmPanel(lobby, me: me, art: art, players: players), scale: 2))
        bsmSave(lobbyRep, "practice-0-lobby")
        let lobbyPx = try #require(BSMPixels(lobbyRep))
        #expect(lobbyPx.width == 1_640 && lobbyPx.height == 1_200, "대기창 820×600 @2x 가 아니다(\(lobbyPx.width)×\(lobbyPx.height))")
        // 고른 세기(보통) 칸은 이름이 강조색 · 나머지는 아니다. 세기 칸 = 연습 카드(그림 띠 · '연습' 머리 · 줄 60 아래) 고르기 58.
        let accent = try #require(NSColor(DuelLobbyTheme.accent).usingColorSpace(.sRGB))
        let tone = (Int(accent.redComponent * 255), Int(accent.greenComponent * 255), Int(accent.blueComponent * 255))
        let accentInk = { (c: (Int, Int, Int)) in bsmNear(c, tone.0, tone.1, tone.2, 18) }
        let normalCell = CGRect(x: 150, y: 296, width: 118, height: 54)
        let easyCell = CGRect(x: 34, y: 296, width: 116, height: 54)
        let n = lobbyPx.count(in: normalCell) { accentInk(($0, $1, $2)) }, e = lobbyPx.count(in: easyCell) { accentInk(($0, $1, $2)) }
        print("[박치기 렌더] 로비 보통 칸 강조색 \(n)px · 쉬움 칸 \(e)px")
        #expect(n > e + 30, "고른 세기 칸이 표시되지 않는다(\(n) vs \(e))")

        let model = bsmModel()
        model.makeSeed = { bsmSeed }
        model.start(.normal)
        for _ in 0..<120 { model.advance(nanoseconds: 25_000_000) }
        let playingRep = try #require(CheckRenderSettle.bitmap(bsmPanel(model, me: me, art: art, players: players), scale: 2))
        model.pause()
        let pausedRep = try #require(CheckRenderSettle.bitmap(bsmPanel(model, me: me, art: art, players: players), scale: 2))
        bsmSave(pausedRep, "practice-4-paused")
        let field = bsmCanvasRect(CGRect(x: 20, y: 230, width: 252, height: 60))
        let grass = { (c: (Int, Int, Int)) in c.1 > c.0 + 30 && c.1 > c.2 + 20 }
        let playGrass = try #require(BSMPixels(playingRep)).count(in: field) { grass(($0, $1, $2)) }
        let pausedGrass = try #require(BSMPixels(pausedRep)).count(in: field) { grass(($0, $1, $2)) }
        print("[박치기 렌더] 잔디 판 중 \(playGrass)px · 정지 \(pausedGrass)px")
        #expect(playGrass > 2_000 && pausedGrass == 0, "정지 가림막이 판을 다 가리지 않는다(\(pausedGrass))")
    }

    /// 없으면: 1배 모니터(외장 FHD 등)에서 카드 · 단추 테두리가 반 픽셀씩 두 열에 걸쳐 반 밝기로 번져(흐린 테) 보여도 초록이다.
    /// 잣대 = 테 열이 안팎 두 바탕보다 얼마나 밝은가(가장 밝은 열). 같은 색 · 같은 바탕의 기준 카드 둘과 맞댄다.
    /// ★ 기준선: 1배에서 `stroke`(모서리 선을 가운데로 걸침)는 `strokeBorder`(안쪽 한 열)의 절반쯤 — 이 잣대가 둘을 가른다.
    @Test(.gomokuDefaultsCleanup)
    func rendersCrispEdgesAtOneX() throws {
        let reference = HStack(spacing: 20) {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                .frame(width: 60, height: 80)
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
                .frame(width: 60, height: 80)
        }
        .padding(20)
        .background(CheckTheme.background)
        let refRep = try #require(CheckRenderSettle.bitmap(reference, scale: 1))
        let ref = try #require(BSMPixels(refRep, scale: 1))
        let straddled = bsmEdgeColumns(ref, y: 60, from: 16, to: 24), inset = bsmEdgeColumns(ref, y: 60, from: 96, to: 104)
        print("[박치기 1배] 기준선 stroke \(straddled) · strokeBorder \(inset)")
        #expect(inset.peak >= 20 && Double(straddled.peak) <= Double(inset.peak) * 0.65,
                "잣대가 걸친 테(\(straddled))와 안쪽 테(\(inset))를 못 가른다")
        let crisp = { (edge: BSMEdge) in edge.peak >= inset.peak - 4 }

        let art = bsmArt()
        let players = BumpSoccerFaces.players()
        let me = ChessPlayerFace(name: "콩이", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
        let model = bsmModel()
        model.makeSeed = { bsmSeed }
        model.start(.normal)
        for _ in 0..<120 { model.advance(nanoseconds: 25_000_000) }
        let rep = try #require(CheckRenderSettle.bitmap(bsmPanel(model, me: me, art: art, players: players), scale: 1))
        bsmSave(rep, "practice-1x-playing")
        let px = try #require(BSMPixels(rep, scale: 1))
        #expect(px.width == 888 && px.height == 470)
        let layout = BumpSoccerWindowLayout.self
        let rightCardX = Int(layout.contentPadding + layout.sideColumnWidth * 2 + layout.columnSpacing * 2 + layout.canvasSize.width - layout.sideColumnWidth)
        let leftCard = bsmEdgeColumns(px, y: 240, from: 16, to: 24)
        let rightCard = bsmEdgeColumns(px, y: 240, from: rightCardX - 4, to: rightCardX + 4)
        let hintX = rightCardX
        let hintY = Int(72 + layout.sideCardHeight + layout.sideSpacing + layout.actionRowHeight / 2)
        let hint = bsmEdgeColumns(px, y: hintY, from: hintX - 4, to: hintX + 4)
        print("[박치기 1배] 옆 카드 왼쪽 \(leftCard) · 오른쪽 \(rightCard) · 세기 안내 칸 \(hint)")
        #expect(crisp(leftCard) && crisp(rightCard), "옆 카드 테가 1배에서 번진다(\(leftCard) · \(rightCard) · 기준 \(inset))")
        #expect(crisp(hint), "세기 안내 칸 테가 1배에서 번진다(\(hint) · 기준 \(inset))")

        model.quit()
        let lobbyRep = try #require(CheckRenderSettle.bitmap(bsmPanel(model, me: me, art: art, players: players), scale: 1))
        bsmSave(lobbyRep, "practice-1x-lobby")
        let lobbyPx = try #require(BSMPixels(lobbyRep, scale: 1))
        #expect(lobbyPx.width == 820 && lobbyPx.height == 600)
        // 0.4.7 대기창: 연습 카드는 왼쪽 칸(x 18)의 공용 카드(`DuelLobbyCardBackground` — 면 surface · 테 흰 10% · 바탕 남색).
        // 색이 옛 카드와 달라 같은 색 기준 카드(안쪽 테 `strokeBorder`)와 맞댄다. ★ 기준선: 같은 색 걸친 테는 그 절반쯤.
        let kitReference = HStack(spacing: 20) {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(DuelLobbyTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DuelLobbyTheme.stroke, lineWidth: 1))
                .frame(width: 60, height: 80)
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(DuelLobbyTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DuelLobbyTheme.stroke, lineWidth: 1))
                .frame(width: 60, height: 80)
        }
        .padding(20)
        .background(DuelLobbyTheme.background)
        let kitRefRep = try #require(CheckRenderSettle.bitmap(kitReference, scale: 1))
        let kitRef = try #require(BSMPixels(kitRefRep, scale: 1))
        let kitStraddled = bsmEdgeColumns(kitRef, y: 60, from: 16, to: 24), kitInset = bsmEdgeColumns(kitRef, y: 60, from: 96, to: 104)
        print("[박치기 1배] 공용 카드 기준선 stroke \(kitStraddled) · strokeBorder \(kitInset)")
        #expect(kitInset.peak >= 12 && Double(kitStraddled.peak) <= Double(kitInset.peak) * 0.7,
                "잣대가 공용 색의 걸친 테(\(kitStraddled))와 안쪽 테(\(kitInset))를 못 가른다")
        let cardX = Int(DuelLobbyLayout.sidePadding)
        let lobbyCard = bsmEdgeColumns(lobbyPx, y: 330, from: cardX - 4, to: cardX + 4)
        print("[박치기 1배] 로비 카드 \(lobbyCard)")
        // 공용 카드 테는 `stroke`(가운데 걸침)라 1배에서 번진다 — 공용 틀(`DuelLobbyKit.swift`)의 몫이라 게임 쪽에서 우회하지 않는다
        // (맥 화면 개선에 `strokeBorder` 로 고쳐 달라고 올림). 공용 틀이 고쳐지면 이 알려진 문제가 사라져 빨강이 된다 — 그때 이 감쌈을 걷는다.
        withKnownIssue("공용 대기창 카드 테가 stroke — 1배에서 두 열에 반 밝기로 번진다(공용 틀 고침 요청)") {
            #expect(lobbyCard.peak >= kitInset.peak - 4, "로비 연습 카드 테가 1배에서 번진다(\(lobbyCard) · 공용 색 기준 \(kitInset))")
        }
    }
}

/// 1배 렌더의 한 줄(y)에서 세로 테 하나 — 바깥(`x0`) · 안(`x1`) 두 바탕 중 밝은 쪽보다 테 열이 얼마나 더 밝은가(가장 밝은 열 · 0…255)와
/// 그보다 2 넘게 밝은 열 수. 또렷한 1pt 테 = 한 열에 제 밝기 · 모서리 선을 가운데로 걸친 1pt 테 = 두 열에 반 밝기씩(가장 밝은 열이 절반쯤).
private func bsmEdgeColumns(_ px: BSMPixels, y: Int, from x0: Int, to x1: Int) -> BSMEdge {
    func luma(_ x: Int) -> Double {
        let p = px.rgb(x, y)
        return 0.299 * Double(p.0) + 0.587 * Double(p.1) + 0.114 * Double(p.2)
    }
    let ground = max(luma(x0), luma(x1))
    let lift = (x0 + 1..<x1).map { luma($0) - ground }
    return BSMEdge(columns: lift.filter { $0 > 2 }.count, peak: Int((lift.max() ?? 0).rounded()))
}

private struct BSMEdge: CustomStringConvertible {
    let columns: Int
    let peak: Int
    var description: String { "\(columns)열·밝기 +\(peak)" }
}
