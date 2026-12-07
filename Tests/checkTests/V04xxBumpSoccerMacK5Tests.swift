import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 박치기 축구 맥 — 12-07 제품 결정 K5 · K4(클라 쪽)을 결과로 잰다(같은 가짜 서버 · 가상 시계 · 메모리 채널 · 오프스크린 그림).
//  ① 핑을 8초 안에 하나도 못 받으면 느린 연결로 보고 경고 카드가 선다.
//  ② 판 상태 없는 앱의 lost_state 기권과 앞 실행의 최종 보고가 엇갈리면 서버가 `final_sent{state}` 로 거절한다 — 앱은 결과만 기다린다.
//  ③ 골대 기둥 · 크로스바 끝 캡은 몸 앞에 그린다(그물은 몸 뒤).
//  ④ 끝 사유의 '60초 끝' · '먼저 5골' 은 규칙 값에서 만든다.
//  ⑤ 최종 보고 뒤 다시 켠 앱의 점수판 · 시계는 '0:0 · 1:00' 이 아니라 '—'.
// 각 시험의 첫 줄 주석은 "없으면 어떤 결함이 초록으로 통과하는가" 다. 기준선은 같은 받침에서 값 하나만 다르다.

@MainActor
@discardableResult
private func bk5Steps(_ server: BSDServer, _ clock: BSDClock, _ stores: [BumpSoccerDuelStore], steps: Int,
                      deliver: () -> Void, until: () -> Bool) async -> Bool {
    for _ in 0..<steps {
        for store in stores { store.tick() }
        deliver()
        await bsdSettle(server, stores)
        if until() { return true }
        clock.advance(1.0 / 30)
    }
    return until()
}

private func bk5Kind(_ body: String) -> String? {
    ((try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any])?["p_kind"] as? String
}

/// sRGB 8비트 픽셀(좌표 pt · 위 → 아래 · 2배 그림).
private struct BK5Pixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ rep: NSBitmapImageRep) throws {
        let cg = try #require(rep.cgImage)
        width = cg.width
        height = cg.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                      bytesPerRow: cg.width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        #expect(ok)
        bytes = buffer
    }

    func count(in rect: CGRect, _ match: (Int, Int, Int) -> Bool) -> Int {
        let x0 = max(0, Int(rect.minX * 2)), x1 = min(width, Int(rect.maxX * 2))
        let y0 = max(0, Int(rect.minY * 2)), y1 = min(height, Int(rect.maxY * 2))
        var n = 0
        for y in y0..<max(y0, y1) {
            for x in x0..<max(x0, x1) {
                let i = (y * width + x) * 4
                if match(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { n += 1 }
            }
        }
        return n
    }
}

/// 받은 골대 그림 흉내 — 시안 비(102×240) 빨강 한 장. 앞 조각(기둥 · 캡)이 몸 위에 오면 몸 자리에 빨강이 보인다.
private func bk5RedGoal() -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 102, pixelsHigh: 240, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 102, height: 240).fill()
    NSGraphicsContext.restoreGraphicsState()
    let image = NSImage(size: NSSize(width: 102, height: 240))
    image.addRepresentation(rep)
    return image
}

@MainActor
private func bk5Field(_ scene: BumpSoccerScene, goal: NSImage?) throws -> BK5Pixels {
    let size = BumpSoccerPainter.logicalSize
    let view = Canvas(rendersAsynchronously: false) { ctx, canvasSize in
        BumpSoccerPainter.paint(scene, sprites: BumpSoccerSprites(goal: goal), players: .vector, in: ctx, size: canvasSize)
    }
    .frame(width: size.width, height: size.height)
    let rep = try #require(CheckRenderSettle.bitmap(view, scale: 2))
    return try BK5Pixels(rep)
}

@MainActor
@Suite("박치기 축구 맥 K5 · K4 — 메아리 없음 = 느린 연결 · final_sent 엇갈림 · 골대 앞 조각 · 규칙 값 끝 사유 · 모르는 점수 '—'", .serialized)
struct V04xxBumpSoccerMacK5Tests {
    /// 없으면: 판 채널이 한 장도 안 건네는 망(방화벽 · 끊김)에서 두 앱이 8초 뒤 300ms(문턱 아래)로 준비해 느린 연결 경고 없이
    /// 3-2-1 로 들어간다 — 판은 시작하자마자 가림막 · 무효로 끝난다.
    @Test("핑 메아리가 8초 동안 하나도 없음 → 준비 왕복 8000 · 두 화면 느린 연결 카드(기준선: 같은 판 정상 망은 카드 없이 시작)",
          .gomokuDefaultsCleanup)
    func noEchoWithinEightSecondsWarnsSlowLink() async throws {
        #expect(LockstepPinger.fallbackRTTMs > 300, "메아리 없음이 느린 연결 문턱(300) 아래다 — \(LockstepPinger.fallbackRTTMs)")
        func race(dropsAll: Bool) async throws -> (slow: Bool, started: Bool, rtt: Int64?, serverRTT: Int?, readyAt: Double?) {
            let clock = BSDClock()
            let server = BSDServer(clock: clock)
            let hub = MemoryLockstepHub()
            let net = BSDDelivery(hub: hub, lag: 1)
            let label = dropsAll ? "k5-drop" : "k5-ok"
            let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(label)a")
            let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(label)b")
            try await bsdAcceptedPair(server, a: a, b: b)
            let begin = clock.up
            var readyAt: Double?
            var started = false
            let slow = await bk5Steps(server, clock, [a, b], steps: 30 * 14, deliver: {
                if dropsAll { hub.deliver(keep: { _ in false }) } else { net.step() }
            }, until: {
                if readyAt == nil, a.readySent { readyAt = clock.up - begin }
                if a.screen == .countdown || a.screen == .playing { started = true }
                return (a.screen == .slowLink && b.screen == .slowLink) || started
            })
            let result = (slow: slow && !started, started: started, rtt: a.readyRTTMs, serverRTT: server.snapshot().match?.slowRTT,
                          readyAt: readyAt)
            a.reset()
            b.reset()
            return result
        }
        let dropped = try await race(dropsAll: true)
        print("[박치기 K5] 메아리 없음 — 카드 \(dropped.slow) · 준비 왕복 \(dropped.rtt ?? -1) · 서버 \(dropped.serverRTT ?? -1) · 준비 \(dropped.readyAt ?? -1)초")
        #expect(dropped.slow, "메아리가 없는 망에서 느린 연결 카드가 안 섰다")
        #expect(dropped.rtt == LockstepPinger.fallbackRTTMs)
        #expect((dropped.serverRTT ?? 0) > 300, "서버가 느린 연결 왕복을 못 받았다(\(dropped.serverRTT ?? -1))")
        let readyAt = try #require(dropped.readyAt)
        #expect(readyAt >= LockstepPinger.patienceSeconds - 0.1 && readyAt < LockstepPinger.patienceSeconds + 1,
                "준비가 참을성(8초) 언저리가 아니다 — \(readyAt)초")
        // ★ 기준선: 같은 짝 · 같은 받침에서 망만 정상이면 카드 없이 판이 선다.
        let healthy = try await race(dropsAll: false)
        print("[박치기 K5] 정상 망 — 시작 \(healthy.started) · 준비 왕복 \(healthy.rtt ?? -1)")
        #expect(healthy.started && !healthy.slow, "기준선: 정상 망인데 판이 안 섰다")
        #expect((healthy.rtt ?? 9_999) < 300)
    }

    /// 없으면(앱): 서버가 `final_sent{state}` 로 기권을 거절해도 앱이 그 state 를 안 받으면 '곧 시작해요' · 기권 단추 켜짐으로 남는다.
    /// 없으면(서버 막음): 판 상태 없는 앱의 lost_state 기권이 앞 실행의 최종 보고(이겼을 수도 있다)보다 서버에 늦게 닿아도 상대 승으로 닫힌다.
    @Test("다시 켠 앱의 lost_state 기권과 앞 실행의 최종 보고가 엇갈림 → 서버 final_sent · 앱은 '결과 확인 중…' · 판정은 두 보고대로(기준선: 막음 없는 옛 서버는 상대 승 resign)",
          .gomokuDefaultsCleanup)
    func resignCrossingMyFinalWaitsForTheVerdict() async throws {
        #expect(BumpSoccerDuelStatus(rawValue: "final_sent") == .finalSent)
        #expect(BumpSoccerDuelText.status(.finalSent) == nil, "final_sent 는 띄울 글이 없다")
        func race(oldServer: Bool) async throws -> (store: BumpSoccerDuelStore?, resign: String?, line: String, canResign: Bool,
                                                    unknown: Bool, end: BumpSoccerEndReason?, outcome: BumpSoccerOutcome?) {
            let tag = oldServer ? "k5-old" : "k5-new"
            let clock = BSDClock()
            let server = BSDServer(clock: clock, liveTicks: 240)
            server.allowsResignAfterFinal = oldServer
            let hub = MemoryLockstepHub()
            let net = BSDDelivery(hub: hub)
            let (a, _, hostA) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(tag)a")
            let (b, _, hostB) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(tag)b")
            // A 의 최종 보고는 길 위에 머문다(앱이 꺼질 때 나가던 중) · B 의 최종 보고는 잠시 막힌다.
            let heldFinalA = BSDBox<String?>(nil)
            let blockB = BSDBox(true)
            GomokuStubProtocol.register(host: hostA) { [server] rpc, body, _ in
                if rpc == "bump_soccer_report", bk5Kind(body) == "final" {
                    if heldFinalA.value == nil { heldFinalA.value = body }
                    return GomokuStubProtocol.Reply(status: 503, body: "{}")
                }
                return server.handle(caller: bsdUserA, rpc: rpc, body: body)
            }
            GomokuStubProtocol.register(host: hostB) { [server] rpc, body, _ in
                if blockB.value, rpc == "bump_soccer_report", bk5Kind(body) == "final" { return GomokuStubProtocol.Reply(status: 503, body: "{}") }
                return server.handle(caller: bsdUserB, rpc: rpc, body: body)
            }
            try await bsdAcceptedPair(server, a: a, b: b)
            let held = await bk5Steps(server, clock, [a, b], steps: 30 * 40, deliver: { net.step() }, until: { heldFinalA.value != nil })
            #expect(held, "A 의 최종 보고가 안 나갔다")
            #expect(server.snapshot().match?.status == "active")
            a.reset()
            clock.advance(6)
            // 다시 켠 A: 서버엔 A 의 최종 보고가 아직 없다 → 기권(lost_state). 그 기권이 닿기 직전에 앞 실행의 최종 보고가 먼저 닿는다.
            let (revived, _, hostR) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(tag)r")
            GomokuStubProtocol.register(host: hostR) { [server] rpc, body, _ in
                if rpc == "bump_soccer_resign", let final = heldFinalA.take(nil) {
                    _ = server.handle(caller: bsdUserA, rpc: "bump_soccer_report", body: final)
                }
                return server.handle(caller: bsdUserA, rpc: rpc, body: body)
            }
            revived.isWindowVisible = true
            await revived.refreshDoor(force: true)
            await revived.loadLobby(users: true)
            await bsdSettle(server, [revived])
            await bsdWait("기권 답") { !server.calls(bsdUserA, rpc: "bump_soccer_resign").isEmpty && !revived.isWorking }
            await bsdSettle(server, [revived])
            let resign = server.calls(bsdUserA, rpc: "bump_soccer_resign").last?.status
            let line = BumpSoccerDuelText.waitingLine(revived.match)
            let canResign = revived.canResign
            let unknown = revived.scoreUnknown
            // B 의 보고가 닿는다 → 판정.
            blockB.value = false
            await bk5Steps(server, clock, [revived, b], steps: 30 * 10, deliver: { net.step() }, until: {
                revived.match?.isFinished == true && b.match?.isFinished == true
            })
            let end = revived.match?.endReason, outcome = revived.match?.outcome
            b.reset()
            return (revived, resign, line, canResign, unknown, end, outcome)
        }
        let guarded = try await race(oldServer: false)
        print("[박치기 K4] 막음 서버 — 기권 답 \(guarded.resign ?? "-") · 줄 \(guarded.line) · 끝 \(guarded.end?.rawValue ?? "-")")
        #expect(guarded.resign == "final_sent", "서버가 기권을 거절하지 않았다(\(guarded.resign ?? "-"))")
        #expect(guarded.line == BumpSoccerDuelText.resultChecking, "거절 뒤 화면이 결과 기다림이 아니다 — \(guarded.line)")
        #expect(!guarded.canResign, "결과를 기다리는 판에 기권 단추가 켜져 있다")
        #expect(guarded.unknown, "거절 뒤 점수판이 '—' 가 아니다")
        #expect(guarded.end.map { [.goals, .time, .golden].contains($0) } == true, "판정이 두 보고대로가 아니다 — \(guarded.end?.rawValue ?? "-")")
        #expect(guarded.store?.notice == nil, "final_sent 에 글이 떴다 — \(guarded.store?.notice ?? "")")
        guarded.store?.reset()
        // ★ 기준선: 막음 없는 옛 서버(같은 엇갈림)는 기권을 받아 상대 승으로 닫는다.
        let old = try await race(oldServer: true)
        print("[박치기 K4] 옛 서버 — 기권 답 \(old.resign ?? "-") · 끝 \(old.end?.rawValue ?? "-") · \(old.outcome?.rawValue ?? "-")")
        #expect(old.resign == "ok" && old.end == .resign && old.outcome == .loss, "기준선이 갈리지 않는다")
        old.store?.reset()
    }

    /// 없으면: 골문 입구에 선 아잉이가 기둥 · 크로스바 끝 캡 앞에 겹쳐 그려져 몸이 골대 밖으로 튀어나온 듯 보인다(맥 렌더 06 · 07).
    @Test("골대 기둥 · 크로스바 끝 캡은 몸 앞 · 그물은 몸 뒤(빨강 골대 그림 · 벡터 둘 다) — 기준선: 몸을 치운 같은 판")
    func goalFrontPiecesCoverTheBody() throws {
        let lilac = { (r: Int, g: Int, b: Int) in abs(r - 0xBA) < 30 && abs(g - 0xA3) < 30 && b > 220 }
        let red = { (r: Int, g: Int, b: Int) in r > 200 && g < 70 && b < 70 }
        // 앞 조각 자리는 시안 골대의 기둥 열(x 82/102~) · 캡(위 24/240) — 왼쪽 골대 기준.
        let pieces = BumpSoccerPainter.frontPieceRects()
        let post = pieces[0]
        #expect(post.minX > 19.5 && post.minX < 21 && post.maxX > 26.5 && post.maxX < 27.5, "기둥 열 자리 — \(post)")
        // 몸(벡터 아잉 · 지름 34)을 골문 입구 x 24 · 땅에 세운다. 상대 · 공은 멀리.
        let r = Double(BumpSoccerConst.bodyR) / Double(BumpSoccerConst.unit)
        let atPost = BumpSoccerPose(ballX: 146, ballY: 150, leftX: 24, leftY: r, rightX: 200, rightY: r)
        let away = BumpSoccerPose(ballX: 146, ballY: 150, leftX: 120, leftY: r, rightX: 200, rightY: r)
        let postBox = CGRect(x: post.minX + 1.2, y: 244, width: post.width - 2.4, height: 18)
        let netBox = CGRect(x: 13, y: 248, width: 6, height: 14)   // 몸 타원(가운데 x 24 · 반지름 17) 안 · 기둥 열(x 20.3~) 밖
        let body = try bk5Field(BumpSoccerScene(backdrop: .dusk, pose: atPost), goal: bk5RedGoal())
        let empty = try bk5Field(BumpSoccerScene(backdrop: .dusk, pose: away), goal: bk5RedGoal())
        let postRed = body.count(in: postBox, red), postLilac = body.count(in: postBox, lilac)
        let netLilac = body.count(in: netBox, lilac), netRed = body.count(in: netBox, red)
        print("[박치기 K5] 골대 앞 — 기둥 칸 빨강 \(postRed) · 연보라 \(postLilac) · 그물 칸 연보라 \(netLilac) · 빨강 \(netRed)")
        #expect(postRed > 200 && postLilac < 10, "몸이 기둥 앞에 그려졌다(빨강 \(postRed) · 연보라 \(postLilac))")
        #expect(netLilac > 200 && netRed < 10, "그물까지 몸 앞에 그려졌다(연보라 \(netLilac) · 빨강 \(netRed))")
        // ★ 기준선: 몸을 치우면 두 칸 다 골대(빨강)다 — 칸 고르기가 몸 자리를 제대로 짚는다.
        #expect(empty.count(in: netBox, red) > 200 && empty.count(in: netBox, lilac) == 0)
        // 오른쪽 골대(좌우 뒤집기)도 같다.
        let right = BumpSoccerPose(ballX: 146, ballY: 150, leftX: 120, leftY: r, rightX: 292 - 24, rightY: r)
        let mirrored = try bk5Field(BumpSoccerScene(backdrop: .dusk, pose: right), goal: bk5RedGoal())
        let apricot = { (r: Int, g: Int, b: Int) in r > 230 && abs(g - 0xC9) < 30 && abs(b - 0x78) < 40 }
        let rightPost = CGRect(x: 292 - postBox.maxX, y: postBox.minY, width: postBox.width, height: postBox.height)
        #expect(mirrored.count(in: rightPost, red) > 200 && mirrored.count(in: rightPost, apricot) < 10, "오른쪽 기둥이 몸 뒤다")
        // 벡터 골대(그림 못 받음): 끝 캡이 몸 위에 온다 — 점프해 캡 높이에 머리를 댄 몸.
        let capBox = CGRect(x: 20, y: 197, width: 6, height: 4)
        let jumping = BumpSoccerPose(ballX: 146, ballY: 150, leftX: 24, leftY: 272 - 199, rightX: 200, rightY: r)   // 몸 가운데 화면 y 199
        let vector = try bk5Field(BumpSoccerScene(backdrop: .dusk, pose: jumping), goal: nil)
        let capFill = { (r: Int, g: Int, b: Int) in abs(r - 232) < 14 && abs(g - 227) < 14 && b > 240 }
        print("[박치기 K5] 벡터 끝 캡 칸 \(vector.count(in: capBox, capFill)) · 연보라 \(vector.count(in: capBox, lilac))")
        #expect(vector.count(in: capBox, capFill) > 60 && vector.count(in: capBox, lilac) < 6, "벡터 끝 캡이 몸 뒤다")
    }

    /// 없으면: 규칙 값(판 시계 · 이길 골)이 바뀌어도 결과 카드가 '60초 끝 — …' · '먼저 5골을 …' 로 거짓을 말한다.
    @Test("끝 사유 — '60초 끝' · '먼저 5골' 은 규칙 값에서(1:1 판 행 · 연습 엔진) · 지금 값은 그대로")
    func endReasonReadsTheRules() {
        let T = BumpSoccerNoticeText.self
        // 지금 값(골든 results.json 과 같은 글).
        #expect(T.endReason(.time, outcome: .win) == "60초 끝 — 골이 더 많아요")
        #expect(T.endReason(.goals, outcome: .loss) == "상대가 먼저 5골을 넣었어요")
        #expect(T.endReason(.time, outcome: .win, rules: .practice) == "60초 끝 — 골이 더 많아요")
        // 판 행 값이 바뀌면 글도 바뀐다.
        let short = BumpSoccerRules(liveTicks: 240, goldenTicks: 600, winGoals: 3, introTicks: 60, goldenReset: true)
        #expect(T.endReason(.time, outcome: .win, rules: short) == "2초 끝 — 골이 더 많아요")
        #expect(T.endReason(.time, outcome: .loss, rules: short) == "2초 끝 — 상대 골이 더 많아요")
        #expect(T.endReason(.goals, outcome: .win, rules: short) == "먼저 3골을 넣었어요")
        let ninety = BumpSoccerRules(liveTicks: 10_800, goldenTicks: 3_600, winGoals: 7, introTicks: 60, goldenReset: true)
        #expect(T.endReason(.time, outcome: .win, rules: ninety) == "90초 끝 — 골이 더 많아요")
        #expect(T.endReason(.goals, outcome: .loss, rules: ninety) == "상대가 먼저 7골을 넣었어요")
        // 나누어떨어지지 않는 걸음 수는 올림(남은 시간 시계와 같은 셈).
        let odd = BumpSoccerRules(liveTicks: 7_201, goldenTicks: 3_600, winGoals: 5, introTicks: 60, goldenReset: true)
        #expect(T.clockLength(odd) == "61초")
        // 1:1 화면: 판 행 규칙(가짜 서버 liveTicks 240)이 결과 카드에 간다.
        let wire = BumpSoccerDuelRules(tickHz: 120, liveTicks: 240, goldenTicks: 600, winGoals: 5, introTicks: 60, goldenReset: true,
                                       capSeconds: 180)
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "00000000-0000-4000-8000-00000000c0de")
        m.rules = wire
        m.isFinished = true
        m.outcome = .win
        m.endReason = .time
        m.goalsL = 1
        m.goalsR = 0
        m.seat = .left
        store.match = m
        let scene = BumpSoccerDuelStage.scene(store: store, now: 0)
        #expect(scene.result?.reason == "2초 끝 — 골이 더 많아요", "1:1 결과가 판 행 규칙을 안 읽는다 — \(scene.result?.reason ?? "-")")
        // ★ 기준선: 판 행 규칙이 없으면 본판 값.
        m.rules = nil
        store.match = m
        #expect(BumpSoccerDuelStage.scene(store: store, now: 0).result?.reason == "60초 끝 — 골이 더 많아요")
    }

    /// 없으면: 상대 카드 작은 글자가 '1:1' 이라 판 화면에 '1:1' 이 머리 칩 · 캔버스 칩 · 상대 카드 · 오른쪽 아래 칸 네 번 나온다.
    @Test("상대 카드 작은 글자 = 상대 기기(맥 · 아이폰 · 안드로이드 · 모르면 없음)")
    func opponentBadgeIsTheDevice() {
        let T = BumpSoccerDuelText.self
        #expect(T.platformBadge("mac") == "맥" && T.platformBadge("ios") == "아이폰" && T.platformBadge("android") == "안드로이드")
        #expect(T.platformBadge("windows") == "윈도우" && T.platformBadge("MAC") == "맥")
        #expect(T.platformBadge(nil) == nil && T.platformBadge("tv") == nil)
        #expect(T.platformBadge("mac") != BumpSoccerNoticeText.duelChip)
    }
}
