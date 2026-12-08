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
//  ⑥ (검토 12-07) 판 세션 없이 받은 결과도 — 서버 점수 없는 끝(기권 · 무효)은 점수판 · 결과 카드 · 옆 카드 '—', 서버 점수가 있으면
//     점수판은 그 점수 · 시계만 '—'. 시작 전에 끝난 판은 '0:0 · 1:00' 그대로.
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

    /// 두 그림이 갈린 픽셀 수(채널 차 합 > 60 · 같은 크기 그림끼리).
    func differs(from other: BK5Pixels, in rect: CGRect) -> Int {
        let x0 = max(0, Int(rect.minX * 2)), x1 = min(width, Int(rect.maxX * 2))
        let y0 = max(0, Int(rect.minY * 2)), y1 = min(height, Int(rect.maxY * 2))
        var n = 0
        for y in y0..<max(y0, y1) {
            for x in x0..<max(x0, x1) {
                let i = (y * width + x) * 4
                let d = abs(Int(bytes[i]) - Int(other.bytes[i])) + abs(Int(bytes[i + 1]) - Int(other.bytes[i + 1]))
                    + abs(Int(bytes[i + 2]) - Int(other.bytes[i + 2]))
                if d > 60 { n += 1 }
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

/// 1:1 판 창 한 장(오프스크린 · 2배). 이름을 주면 `CHECK_BUMP_SOCCER_DUEL_RENDER_DIR` 에 남긴다(직접 보는 렌더).
@MainActor
private func bk5Panel(_ store: BumpSoccerDuelStore, _ name: String?) throws -> BK5Pixels {
    let me = ChessPlayerFace(name: "도전자", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
    let art: BumpSoccerArt
    if let dir = ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_ART_DIR"] {
        art = BumpSoccerArt(cacheDirectory: URL(fileURLWithPath: dir, isDirectory: true), readsCache: true, usesNetwork: false)
    } else {
        art = BumpSoccerArt(cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("bk5-no-art-\(UUID().uuidString)"),
                            readsCache: false, usesNetwork: false)
    }
    let view = BumpSoccerPanel(model: BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bk5-panel")), me: { me }, art: art,
                               players: BumpSoccerFaces.players(), duel: store)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
    let rep = try #require(CheckRenderSettle.bitmap(view, scale: 2))
    if let name, let dir = ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_DUEL_RENDER_DIR"],
       let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent("\(name).png"))
    }
    return try BK5Pixels(rep)
}

@MainActor
@Suite("박치기 축구 맥 K5 · K4 — 메아리 없음 = 느린 연결 · final_sent 엇갈림 · 골대 앞 조각 · 규칙 값 끝 사유 · 모르는 점수 '—'", .serialized)
struct V04xxBumpSoccerMacK5Tests {
    /// 없으면(K5): 상대가 보인 뒤 메아리가 8초 동안 하나도 없는 망에서 두 앱이 300ms(문턱 아래)로 준비해 느린 연결 경고 없이
    /// 3-2-1 로 들어간다 — 판은 시작하자마자 가림막 · 무효로 끝난다.
    /// 없으면(12-08): 참을성 시계가 내 첫 핑부터 흘러, 상대가 판 채널에 늦게 들어오면 멀쩡한 연결인데도 상대를 보기 전에 8초가 다 가
    /// 메아리 없음(8000)으로 준비 → 두 화면에 느린 연결 카드가 선다.
    @Test("참을성 8초는 상대 핑을 처음 본 뒤부터 — 9초 늦게 들어온 상대 · 멀쩡한 망은 카드 없이 시작(기준선: 같은 늦음 · 메아리만 없는 망은 본 뒤 8초에 준비 8000 · 두 화면 카드 '응답이 없어요')",
          .gomokuDefaultsCleanup)
    func patienceStartsWhenThePeerShowsUp() async throws {
        #expect(LockstepPinger.fallbackRTTMs > 300, "메아리 없음이 느린 연결 문턱(300) 아래다 — \(LockstepPinger.fallbackRTTMs)")
        let lateSeconds = 9.0
        func race(echoes: Bool) async throws -> (slow: Bool, started: Bool, rtt: Int64?, serverRTT: Int?, readyAt: Double?,
                                                  seenAt: Double?, card: String?) {
            let clock = BSDClock()
            let server = BSDServer(clock: clock)
            let hub = MemoryLockstepHub()
            let net = BSDDelivery(hub: hub, lag: 1)
            let label = echoes ? "k5-late" : "k5-noecho"
            let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(label)a")
            let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(label)b")
            try await bsdAcceptedPair(server, a: a, b: b)
            let begin = clock.up
            var readyAt: Double?
            var started = false
            let slow = await bk5Steps(server, clock, [a, b], steps: 30 * 22, deliver: {
                if clock.up - begin < lateSeconds {
                    hub.deliver(keep: { _ in false })   // 상대가 아직 판 채널에 없다 — 내 장은 받을 사람 없이 사라진다
                } else if echoes {
                    net.step()
                } else {
                    // 메아리만 없는 망: 메아리를 실은 핑(e ≥ 1)은 잃는다 — 서로 보이기는 한다(첫 핑은 e = −1).
                    hub.deliver(keep: { env in
                        guard case .frame(let f)? = LockstepChannelWire.event(text: env.text, topic: env.topic, joinRef: nil) else { return true }
                        return !(LockstepPinger.isPing(f) && f.echo >= 1)
                    })
                }
            }, until: {
                if readyAt == nil, a.readySent { readyAt = clock.up - begin }
                if a.screen == .countdown || a.screen == .playing { started = true }
                return (a.screen == .slowLink && b.screen == .slowLink) || started
            })
            let seenAt = a.pinger?.startedAt.map { $0 - begin }
            let card = BumpSoccerDuelText.slowRTTLine(a.match?.slowLink?.rttMs ?? a.readyRTTMs)
            let result = (slow: slow && !started, started: started, rtt: a.readyRTTMs, serverRTT: server.snapshot().match?.slowRTT,
                          readyAt: readyAt, seenAt: seenAt, card: card)
            a.reset()
            b.reset()
            return result
        }
        let late = try await race(echoes: true)
        print("[박치기 12-08] 늦게 들어온 상대 · 멀쩡한 망 — 시작 \(late.started) · 카드 \(late.slow) · 준비 왕복 \(late.rtt ?? -1) · 본 때 \(late.seenAt ?? -1)초 · 준비 \(late.readyAt ?? -1)초")
        #expect(late.started && !late.slow, "상대가 늦게 들어왔을 뿐인데 느린 연결 카드가 섰다(준비 왕복 \(late.rtt ?? -1))")
        #expect((late.rtt ?? 9_999) < 300, "늦게 들어온 상대와의 왕복이 메아리 없음 값이다 — \(late.rtt ?? -1)")
        #expect((late.seenAt ?? 0) >= lateSeconds - 0.1, "참을성 시계가 상대를 보기 전에 열렸다 — \(late.seenAt ?? -1)초")
        // ★ 기준선: 같은 짝 · 같은 늦음에서 메아리만 없으면 — 본 뒤 8초에 8000 으로 준비 · 두 화면 느린 연결 카드 · 왕복 자리 '응답이 없어요'.
        let dropped = try await race(echoes: false)
        print("[박치기 12-08] 메아리 없음 — 카드 \(dropped.slow) · 준비 왕복 \(dropped.rtt ?? -1) · 서버 \(dropped.serverRTT ?? -1) · 본 때 \(dropped.seenAt ?? -1)초 · 준비 \(dropped.readyAt ?? -1)초 · 카드 글 \(dropped.card ?? "-")")
        #expect(dropped.slow, "메아리가 없는 망에서 느린 연결 카드가 안 섰다")
        #expect(dropped.rtt == LockstepPinger.fallbackRTTMs)
        #expect((dropped.serverRTT ?? 0) > 300, "서버가 느린 연결 왕복을 못 받았다(\(dropped.serverRTT ?? -1))")
        let seenAt = try #require(dropped.seenAt), readyAt = try #require(dropped.readyAt)
        #expect(seenAt >= lateSeconds - 0.1 && seenAt < lateSeconds + 1, "상대를 본 때가 늦음 언저리가 아니다 — \(seenAt)초")
        #expect(readyAt - seenAt >= LockstepPinger.patienceSeconds - 0.1 && readyAt - seenAt < LockstepPinger.patienceSeconds + 1,
                "준비가 본 뒤 참을성(8초) 언저리가 아니다 — 본 때 \(seenAt)초 · 준비 \(readyAt)초")
        #expect(dropped.card == BumpSoccerDuelText.slowNoEcho, "메아리 없는 카드에 잰 적 없는 숫자를 쓴다 — \(dropped.card ?? "-")")
        // 잰 왕복은 숫자 그대로(카드 글 기준선) · 값이 없으면 안 그린다.
        #expect(BumpSoccerDuelText.slowRTTLine(450) == "왕복 450ms" && BumpSoccerDuelText.slowRTTLine(nil) == nil)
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
            // 기권 답 뒤로는 판 조회를 잠시 막는다(검토 12-07) — 결과 기다림이 기권 답(`final_sent{state}`) 하나로 서는지 잰다.
            // 막지 않으면 뒤따른 판 조회가 화면을 바로잡아 '기권 답의 state 를 버리는' 결함이 초록으로 지난다(K5 변이 시험에서 살아남음).
            let resignAnswered = BSDBox(false)
            let holdState = BSDBox(true)
            GomokuStubProtocol.register(host: hostR) { [server] rpc, body, _ in
                if rpc == "bump_soccer_resign", let final = heldFinalA.take(nil) {
                    _ = server.handle(caller: bsdUserA, rpc: "bump_soccer_report", body: final)
                }
                if rpc == "bump_soccer_state", resignAnswered.value, holdState.value {
                    // 막은 조회는 state 없는 답(실패가 아니다 — 503 이면 '연결을 확인해 주세요'가 떠 아래 '글 없음' 판정을 가린다).
                    return GomokuStubProtocol.Reply(status: 200, body: #"{"status":"stale"}"#)
                }
                let reply = server.handle(caller: bsdUserA, rpc: rpc, body: body)
                if rpc == "bump_soccer_resign" { resignAnswered.value = true }
                return reply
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
            // 판 조회를 다시 연다 · B 의 보고가 닿는다 → 판정.
            holdState.value = false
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

    /// 없으면: 판 세션 없이 결과를 받은 앱(판 도중 · 최종 보고 뒤 다시 켠 앱 · 다른 기기 판)의 머리 점수판 · 시계가 '0:0 · 1:00' 으로
    /// 돌아가고, 서버 점수가 없는 끝(기권 · 무효 · 자리 비움 패)은 결과 카드 · 옆 카드까지 '0 : 0' 이라는 거짓 점수를 그린다.
    @Test("세션 없이 받은 결과 — 서버 점수 없는 끝(lost_state 기권)은 점수판 · 시계 · 결과 카드 '—' · 서버 점수가 있으면 점수판은 그 점수 · 시계 '—'(기준선: 판을 본 앱 · 시작 전에 끝난 판)",
          .gomokuDefaultsCleanup)
    func resultWithoutSessionKeepsTheScoreHonest() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = BSDDelivery(hub: hub)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "k5u-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5u-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        let playing = await bk5Steps(server, clock, [a, b], steps: 30 * 8, deliver: { net.step() }, until: {
            a.screen == .playing && b.screen == .playing
        })
        #expect(playing, "판까지 못 갔다 — \(a.screen)")
        // B 앱이 판 도중 꺼졌다가 시작 5초를 넘겨 다시 켜진다 → lost_state 기권 → 서버 점수 없는 끝(resign).
        b.reset()
        clock.advance(6)
        let (revived, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5u-r")
        revived.isWindowVisible = true
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await bsdWait("기권 lost_state") { !server.calls(bsdUserB, rpc: "bump_soccer_resign").isEmpty }
        await bsdSettle(server, [revived])
        await revived.refreshState()
        let lost = try #require(revived.match)
        #expect(lost.isFinished && lost.endReason == .resign && lost.outcome == .loss, "기권으로 안 닫혔다 — \(lost.endReason?.rawValue ?? "-")")
        #expect(lost.goalsL == nil && lost.startAtServerMs != nil && revived.session == nil)
        #expect(revived.scoreUnknown, "서버 점수 없는 끝인데 점수를 안다고 한다")
        let unknown = BumpSoccerDuelStage.scene(store: revived, now: clock.up)
        #expect(unknown.scoreUnknown && unknown.clockText == BumpSoccerDuelText.unknownScore, "점수판 · 시계 — \(unknown.clockText)")
        #expect(unknown.result?.scoreUnknown == true, "결과 카드가 '0 : 0' 을 그린다")
        // 그림: 같은 장면에서 '모름' 깃발만 끈 그림('0:0 · 1:00' · 결과 '0 : 0')과 점수판 · 시계 · 결과 카드 점수 자리가 갈린다.
        var told = unknown
        told.scoreUnknown = false
        told.clockText = "1:00"
        told.result?.scoreUnknown = false
        let drawn = try bk5Field(unknown, goal: nil), lie = try bk5Field(told, goal: nil)
        let board = CGRect(x: 120, y: 6, width: 52, height: 26), clockChip = CGRect(x: 248, y: 4, width: 36, height: 22)
        let cardScore = CGRect(x: 44, y: 156, width: 112, height: 40)
        let dBoard = drawn.differs(from: lie, in: board), dClock = drawn.differs(from: lie, in: clockChip)
        let dCard = drawn.differs(from: lie, in: cardScore)
        print("[박치기 K5 검토] 세션 없는 결과 — 점수판 갈림 \(dBoard) · 시계 \(dClock) · 결과 카드 점수 \(dCard)")
        #expect(dBoard > 40 && dClock > 20 && dCard > 150, "'—' 가 안 그려졌다(점수판 \(dBoard) · 시계 \(dClock) · 결과 카드 \(dCard))")
        revived.resultUnlocked = true
        let unknownPanel = try bk5Panel(revived, "13-restart-result-unknown")

        // ★ 기준선 ①: 판을 끝까지 본 앱(A — 세션이 있다)은 같은 끝에서도 제 점수 · 시계를 쓴다.
        let aDone = await bk5Steps(server, clock, [a], steps: 30 * 8, deliver: { net.step() }, until: { a.match?.isFinished == true })
        #expect(aDone, "A 가 결과를 못 받았다")
        #expect(a.session != nil && !a.scoreUnknown, "판을 본 앱이 점수를 모른다고 한다")
        let seen = BumpSoccerDuelStage.scene(store: a, now: clock.up)
        #expect(!seen.scoreUnknown && seen.clockText != BumpSoccerDuelText.unknownScore && seen.result?.scoreUnknown == false)

        // ★ 기준선 ②: 서버 점수가 있는 끝(두 보고대로 정산) — 세션 없는 앱이라도 점수판 · 결과 카드는 서버 점수, 시계만 '—'.
        var settled = lost
        settled.endReason = .goals
        settled.outcome = .loss
        settled.goalsL = settled.seat == .right ? 5 : 2
        settled.goalsR = settled.seat == .right ? 2 : 5
        revived.match = settled
        #expect(!revived.scoreUnknown)
        let known = BumpSoccerDuelStage.scene(store: revived, now: clock.up)
        #expect(!known.scoreUnknown && known.myGoals == 2 && known.theirGoals == 5, "점수판이 서버 점수가 아니다 — \(known.myGoals):\(known.theirGoals)")
        #expect(known.clockText == BumpSoccerDuelText.unknownScore, "세션 없는 앱이 남은 시간을 안다고 한다 — \(known.clockText)")
        #expect(known.result?.scoreUnknown == false && known.result?.mine == 2 && known.result?.theirs == 5)
        // 옆 카드 골 자리: '—'(모름) 과 서버 점수(2 · 5)가 갈린다(카드 얼굴 · 이름 자리는 같다).
        let knownPanel = try bk5Panel(revived, "14-restart-result-server-score")
        let L = BumpSoccerWindowLayout.self
        let top = L.canvasRect.minY, inner = L.sideColumnWidth - 80
        let mySide = CGRect(x: L.contentPadding + 40, y: top + 200, width: inner, height: 70)
        let theirSide = CGRect(x: L.canvasRect.maxX + L.columnSpacing + 40, y: top + 200, width: inner, height: 70)
        let face = CGRect(x: L.contentPadding + 40, y: top + 40, width: inner, height: 100)
        let dMine = unknownPanel.differs(from: knownPanel, in: mySide), dTheirs = unknownPanel.differs(from: knownPanel, in: theirSide)
        let dFace = unknownPanel.differs(from: knownPanel, in: face)
        print("[박치기 K5 검토] 옆 카드 골 자리 갈림 — 나 \(dMine) · 상대 \(dTheirs) · 얼굴(같아야) \(dFace)")
        #expect(dMine > 150 && dTheirs > 150, "옆 카드 골 자리가 '—' 와 서버 점수로 안 갈린다(나 \(dMine) · 상대 \(dTheirs))")
        #expect(dFace < 40, "옆 카드 얼굴까지 바뀌었다 — 칸 고르기가 틀렸다(\(dFace))")

        // ★ 기준선 ③: 시작 전에 끝난 판(준비 안 함 — 시작 시각 없음)은 '0:0 · 1:00' 이 맞다.
        var early = lost
        early.startAtServerMs = nil
        early.endReason = .noShow
        early.outcome = .draw
        revived.match = early
        #expect(!revived.scoreUnknown)
        let before = BumpSoccerDuelStage.scene(store: revived, now: clock.up)
        #expect(!before.scoreUnknown && before.clockText == bk5HeaderClock(early.rules?.engineRules ?? .duel) && before.myGoals == 0
                    && before.result?.scoreUnknown == false, "시작 전에 끝난 판 — \(before.clockText)")

        // ★ 기준선 ④: 다른 기기가 두는 판 — 시작했으면 '—', 시작 전이면 '0:0'.
        var watching = lost
        watching.isFinished = false
        watching.otherDevice = true
        revived.match = watching
        #expect(revived.scoreUnknown, "다른 기기 판(시작 뒤) 점수를 안다고 한다")
        watching.startAtServerMs = nil
        revived.match = watching
        #expect(!revived.scoreUnknown)
        a.reset()
        revived.reset()
    }

    /// 없으면(12-08): 준비 안 함 · 느린 연결로 끝난(판이 열리지 않은) 결과 카드가 둔 적 없는 '0 : 0' 을 그린다(아이폰은 숨긴다) ·
    /// 머리 소개 글이 판 행 규칙과 다른 고정 숫자('60초 · 먼저 5골')를 말한다 · 일일 미션 박치기 축구 줄이 별로 떨어진다.
    @Test("판이 열리지 않은 끝은 결과 카드 점수 줄을 숨김 · 머리 소개 글은 판 행 규칙 값 · 일일 미션 축구 기호(기준선: 기권 끝 · 본판 규칙 · 이웃 게임)",
          .gomokuDefaultsCleanup)
    func notOpenedResultHidesScoreAndHeaderFollowsRules() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "k5n-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5n-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        let base = try #require(a.match)

        // ① 결과 카드 — 준비 안 함 · 느린 연결은 점수 줄(숫자 · 이름표)을 숨긴다. 기준선: 같은 판 기권 끝은 숫자를 그린다.
        func ended(_ reason: BumpSoccerEndReason) -> BumpSoccerScene {
            var m = base
            m.isFinished = true
            m.startAtServerMs = nil
            m.endReason = reason
            m.outcome = reason == .resign ? .win : .draw
            a.match = m
            return BumpSoccerDuelStage.scene(store: a, now: clock.up)
        }
        let noShow = ended(.noShow), slowEnd = ended(.slowLink), resigned = ended(.resign)
        #expect(noShow.result?.hidesScore == true && slowEnd.result?.hidesScore == true, "판이 열리지 않은 끝이 점수 줄을 그린다")
        #expect(resigned.result?.hidesScore == false, "기준선: 기권 끝까지 점수 줄을 숨긴다")
        var shown = noShow
        shown.result?.hidesScore = false
        let cardScore = CGRect(x: 44, y: 156, width: 112, height: 56)
        let hidden = try bk5Field(noShow, goal: nil), lie = try bk5Field(shown, goal: nil)
        let dScore = hidden.differs(from: lie, in: cardScore)
        // 숨긴 카드에는 점수 값이 새지 않는다 — 같은 숨긴 카드에서 점수만 바꿔도 카드 그림이 같다(점수 줄 숨긴 카드는 낮아 머리 글
        // 자리가 옮겨 가니 — 12-08 — 점수 줄 있는 그림과는 견주지 않는다. 높이 · 가운데 · 빈칸은 `hiddenScoreCardHasNoGap`).
        var leaked = noShow
        leaked.result?.mine = 3
        leaked.result?.theirs = 1
        let dHeadline = hidden.differs(from: try bk5Field(leaked, goal: nil), in: CGRect(x: 22, y: 70, width: 248, height: 190))
        print("[박치기 12-08] 준비 안 함 결과 카드 — 점수 줄 갈림 \(dScore) · 머리 글(같아야) \(dHeadline)")
        #expect(dScore > 150, "점수 줄이 안 숨었다(\(dScore))")
        #expect(dHeadline < 20, "숨긴 카드에 점수 값이 샌다(\(dHeadline))")
        var noShowMatch = base
        noShowMatch.isFinished = true
        noShowMatch.startAtServerMs = nil
        noShowMatch.endReason = .noShow
        noShowMatch.outcome = .draw
        noShowMatch.meReady = true
        a.match = noShowMatch
        a.resultUnlocked = true
        _ = try bk5Panel(a, "16-result-no-show")

        // ② 느린 연결 카드 — 메아리 없음(8000)은 '응답이 없어요'(그림으로 본다).
        var slow = base
        slow.slowLink = BumpSoccerDuelSlowLink(rttMs: LockstepPinger.fallbackRTTMs, deadlineMs: nil, me: nil, opponent: nil)
        a.match = slow
        #expect(a.screen == .slowLink)
        _ = try bk5Panel(a, "15-slow-link-no-echo")

        // ③ 머리 소개 글 — 판 행 규칙 값에서. 본판 값은 옛 글과 한 글자도 같고, 다른 규칙이면 다른 숫자.
        #expect(BumpSoccerNoticeText.rulesLine(.duel) == "60초 · 먼저 5골 · 같으면 연장 30초")
        #expect(BumpSoccerDuelText.tagline == BumpSoccerNoticeText.rulesLine(.duel))
        #expect(BumpSoccerPracticeText.lobbyRules == BumpSoccerNoticeText.rulesLine(.practice))
        let odd = BumpSoccerRules(liveTicks: 10_800, goldenTicks: 2_400, winGoals: 3, introTicks: 60, goldenReset: true)
        #expect(BumpSoccerNoticeText.rulesLine(odd) == "90초 · 먼저 3골 · 같으면 연장 20초", "\(BumpSoccerNoticeText.rulesLine(odd))")
        var waiting = base
        waiting.rules = BumpSoccerDuelRules(tickHz: 120, liveTicks: 10_800, goldenTicks: 2_400, winGoals: 3, introTicks: 60,
                                            goldenReset: true, capSeconds: 180)
        a.match = waiting
        let oddPanel = try bk5Panel(a, nil)
        waiting.rules = .standard
        a.match = waiting
        let standardPanel = try bk5Panel(a, nil)
        let L = BumpSoccerWindowLayout.self
        let subtitle = CGRect(x: L.contentPadding + 46, y: L.contentPadding, width: 300, height: L.headerHeight)
        let board = L.canvasRect
        // 판 가운데 '연결을 재는 중…' 카드의 돌아가는 고리는 실제 시간으로 돈다 — 두 장의 고리 각도가 달라 규칙과 상관없이 갈린다
        // (12-08 첫 실행 87 · 260). 고리 칸은 빼고 잰다.
        let spinner = CGRect(x: board.midX - 23, y: board.minY + 131, width: 46, height: 46)
        // 판 안 시계 칩(오른쪽 위)은 머리 글과 같은 판 시간이라 같이 바뀌어야 한다(12-08 — 90초 판이면 1:30). 판 그림 칸 = 논리 292 폭을
        // 캔버스에 맞춰 늘린 것(가운데 맞춤).
        let logical = BumpSoccerPainter.logicalSize
        let k = min(board.width / logical.width, board.height / logical.height)
        let ox = board.minX + (board.width - logical.width * k) / 2, oy = board.minY + (board.height - logical.height * k) / 2
        let clockChip = CGRect(x: ox + 244 * k, y: oy + 4 * k, width: 44 * k, height: 24 * k)
        let dSubtitle = oddPanel.differs(from: standardPanel, in: subtitle)
        let dClock = oddPanel.differs(from: standardPanel, in: clockChip)
        let dBoard = oddPanel.differs(from: standardPanel, in: board) - oddPanel.differs(from: standardPanel, in: spinner) - dClock
        print("[박치기 12-08] 머리 소개 글 — 판 행 규칙 바꿈 갈림 \(dSubtitle) · 판 안 시계 \(dClock) · 그 밖 판(같아야) \(dBoard)")
        #expect(dSubtitle > 40, "판 행 규칙이 달라도 머리 소개 글이 같다 — 고정 글자다(\(dSubtitle))")
        #expect(dClock > 40, "머리 글은 바뀌는데 판 안 시계가 그대로다(\(dClock))")
        #expect(dBoard < 40, "머리 · 시계 말고 판까지 바뀌었다(\(dBoard))")

        // ④ 일일 미션 줄 기호 — 사이드바 문 · 아이폰 `MeText.dailyMissionIcon` 과 같은 soccerball.
        #expect(DailyMissionCopy.icon(game: "bump_soccer") == "soccerball")
        #expect(DailyMissionCopy.icon(game: "bump_soccer") == MiniGameBumpSoccerEntryButton.icon)
        #expect(DailyMissionCopy.icon(game: "bump_soccer_typo") == AchievementCopy.fallbackIcon, "기준선: 모르는 게임은 별")
        #expect(NSImage(systemSymbolName: DailyMissionCopy.icon(game: "bump_soccer"), accessibilityDescription: nil) != nil)
        a.reset()
        b.reset()
    }
}

/// 머리 소개 글(`rulesLine`)의 판 시간('60초')을 판 안 시계 글('1:00')로.
@MainActor
private func bk5HeaderClock(_ rules: BumpSoccerRules) -> String {
    let line = BumpSoccerNoticeText.rulesLine(rules)
    let seconds = Int(line.prefix(while: { $0.isNumber })) ?? -1
    return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
}

/// 결과 카드 남색 안쪽 판(BumpSoccerInk.navy 1E2142) 픽셀인가.
private func bk5Navy(_ r: Int, _ g: Int, _ b: Int) -> Bool { abs(r - 0x1E) <= 6 && abs(g - 0x21) <= 6 && abs(b - 0x42) <= 6 }

// MARK: - 12-08 맥 남은 고침(시작 전 시계 · 점수 줄 숨긴 카드 높이 · 기다리는 앱 '—')

extension V04xxBumpSoccerMacK5Tests {
    /// 없으면(12-08): 판이 서기 전 판 안 시계가 판 행 규칙과 상관없이 늘 '1:00' — 머리 글은 '90초' 인데 시계는 1:00.
    @Test("판이 서기 전 판 안 시계 = 머리 글의 판 시간 — 서버가 판 행 규칙을 바꾸면 두 숫자가 같이 바뀐다(기준선: 옛 고정 '1:00')",
          .gomokuDefaultsCleanup)
    func preStartClockFollowsRules() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "k5c-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5c-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        let base = try #require(a.match)
        #expect(a.session == nil && base.startAtServerMs == nil && a.screen == .waiting, "판이 서기 전이 아니다")
        var lines: [String] = []
        // 서버 값 그대로 · 90초 · 45.5초(올림 46초) · 60초.
        for live in [Int64?.none, 10_800, 5_460, 7_200] {
            var m = base
            if let live {
                var r = base.rules ?? .standard
                r.liveTicks = live
                m.rules = r
            }
            a.match = m
            let rules = m.rules?.engineRules ?? .duel
            let header = bk5HeaderClock(rules)
            let waiting = BumpSoccerDuelStage.scene(store: a, now: clock.up)
            print("[박치기 12-08] 시작 전 시계 \(waiting.clockText) · 머리 글 '\(BumpSoccerNoticeText.rulesLine(rules))'")
            #expect(waiting.clockText == header, "판 안 시계 \(waiting.clockText) ≠ 머리 글 \(BumpSoccerNoticeText.rulesLine(rules))")
            lines.append(waiting.clockText)
            // 판이 열리지 않은 끝(준비 안 함 — 결과 카드 뒤 판)도 같은 시계.
            m.isFinished = true
            m.endReason = .noShow
            m.outcome = .draw
            a.match = m
            let ended = BumpSoccerDuelStage.scene(store: a, now: clock.up)
            #expect(ended.clockText == header, "준비 안 함 끝 시계 \(ended.clockText) ≠ 머리 글")
        }
        #expect(lines[1] == "1:30" && lines[2] == "0:46" && lines[3] == "1:00", "규칙 값 시계 — \(lines)")
        // 그림: 90초 판과 60초 판의 시계 칩이 갈린다(같은 장면에서 규칙만 다름).
        var m90 = base, m60 = base
        var r90 = base.rules ?? .standard, r60 = base.rules ?? .standard
        r90.liveTicks = 10_800
        r60.liveTicks = 7_200
        m90.rules = r90
        m60.rules = r60
        a.match = m90
        let p90 = try bk5Field(BumpSoccerDuelStage.scene(store: a, now: clock.up), goal: nil)
        a.match = m60
        let p60 = try bk5Field(BumpSoccerDuelStage.scene(store: a, now: clock.up), goal: nil)
        let clockChip = CGRect(x: 248, y: 4, width: 36, height: 22)
        let dClock = p90.differs(from: p60, in: clockChip)
        print("[박치기 12-08] 시계 칩 90초 vs 60초 갈림 \(dClock)")
        #expect(dClock > 20, "시계 칩이 규칙을 따라 안 바뀐다(\(dClock))")
        a.match = m90
        _ = try bk5Panel(a, "17-waiting-clock-90s")
        a.reset()
        b.reset()
    }

    /// 없으면(12-08): 준비 안 함 · 느린 연결 결과 카드가 점수 줄을 숨긴 자리(60pt)를 빈칸으로 남긴다.
    @Test("점수 줄 숨긴 결과 카드는 그 줄만큼 낮다 — 사유와 줄 사이 빈칸 없음 · 가운데 · 글 그대로(기준선: 점수 줄 있는 카드)")
    func hiddenScoreCardHasNoGap() throws {
        func scene(hides: Bool) -> BumpSoccerScene {
            var s = BumpSoccerScene(backdrop: .dusk, pose: BumpSoccerDuelStage.kickoffPose)
            s.chipText = BumpSoccerNoticeText.duelChip
            s.result = BumpSoccerScene.Result(outcome: .draw, mine: 0, theirs: 0, reason: "상대가 준비하지 않아 판돈 없는 판이에요",
                                              footnote: "판돈 없는 판 · 전적에 남아요", theirsCaption: BumpSoccerDuelText.opponentShort,
                                              hidesScore: hides)
            return s
        }
        let compact = try bk5Field(scene(hides: true), goal: nil), full = try bk5Field(scene(hides: false), goal: nil)
        // 카드 위 · 아래 = 왼쪽 밝은 테(크림 → 연보라 5pt · x 23~25)가 있는 첫 줄 · 끝 줄. 둘레 판은 어둡게 덮여 밝지 않다.
        func rows(_ p: BK5Pixels) -> (top: Int, bottom: Int, longestBlank: Int) {
            let bright = { (r: Int, g: Int, b: Int) in (r + g + b) / 3 > 180 }
            var ring: [Int] = []
            for y in 0..<(Int(BumpSoccerPainter.logicalSize.height) * 2) {
                if p.count(in: CGRect(x: 23, y: CGFloat(y) / 2, width: 2, height: 0.5), bright) >= 3 { ring.append(y) }
            }
            guard let top = ring.first, let bottom = ring.last else { return (0, 0, 0) }
            // 글 칸(왼쪽 글 열 x 44~180)이 통째로 남색인 줄이 가장 길게 이어진 길이(머리 글 아래 ~ 아랫줄 위).
            var longest = 0, run = 0
            for y in (top + 40)..<(bottom - 20) {
                let band = CGRect(x: 44, y: CGFloat(y) / 2, width: 136, height: 0.5)
                if p.count(in: band, bk5Navy) >= 136 * 2 - 2 { run += 1; longest = max(longest, run) } else { run = 0 }
            }
            return (top, bottom, longest)
        }
        let c = rows(compact), f = rows(full)
        let cHeight = Double(c.bottom - c.top) / 2, fHeight = Double(f.bottom - f.top) / 2
        let cCenter = Double(c.bottom + c.top) / 4, fCenter = Double(f.bottom + f.top) / 4
        print("[박치기 12-08] 결과 카드 — 낮은 카드 높이 \(cHeight) · 가운데 \(cCenter) · 빈 줄 \(Double(c.longestBlank) / 2)pt / 점수 줄 카드 높이 \(fHeight) · 가운데 \(fCenter) · 빈 줄 \(Double(f.longestBlank) / 2)pt")
        #expect(fHeight > 150, "기준선: 점수 줄 있는 카드 안쪽 판을 못 찾았다(\(fHeight))")
        #expect(cHeight <= fHeight - 50, "점수 줄 숨긴 카드가 안 낮아졌다(\(cHeight) vs \(fHeight))")
        #expect(abs(cCenter - fCenter) <= 2, "카드 가운데가 옮겨 갔다(\(cCenter) vs \(fCenter))")
        #expect(c.longestBlank <= f.longestBlank + 4, "숨긴 점수 줄 자리가 빈칸으로 남았다(\(c.longestBlank / 2)pt vs 기준선 \(f.longestBlank / 2)pt)")
    }

    /// 없으면(12-08): 판 도중 다시 켠 앱이 기권 답(또는 결과)을 기다리는 동안 점수판 · 시계 · 옆 카드가 '0:0 · 1:00' — 모르는 점수를 안다고 한다.
    @Test("다시 켠 앱이 결과를 기다리는 동안(lost_state 기권 답 전) 점수판 · 시계 '—'(기준선: 판을 보는 앱 · 시작 전 판은 숫자)",
          .gomokuDefaultsCleanup)
    func restartedAppWaitingShowsUnknownScore() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = BSDDelivery(hub: hub)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "k5w-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5w-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        #expect(!a.scoreUnknown, "기준선: 시작 전 판(시작 시각 없음)은 0:0 이 맞다")
        let playing = await bk5Steps(server, clock, [a, b], steps: 30 * 8, deliver: { net.step() }, until: {
            a.screen == .playing && b.screen == .playing
        })
        #expect(playing, "판까지 못 갔다 — \(a.screen)")
        #expect(a.session != nil && !a.scoreUnknown, "기준선: 판을 보는 앱이 점수를 모른다고 한다")
        // B 앱이 판 도중 꺼졌다가 시작 5초를 넘겨 다시 켜진다. 기권(lost_state) 답이 오지 않는다(망 오류) — 판은 진행 중 그대로.
        b.reset()
        clock.advance(6)
        let (revived, _, hostR) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "k5w-r")
        let resigns = BSDBox(0)
        GomokuStubProtocol.register(host: hostR) { [server] rpc, body, _ in
            if rpc == "bump_soccer_resign" {
                resigns.value += 1
                return GomokuStubProtocol.Reply(status: 503, body: "{}")
            }
            return server.handle(caller: bsdUserB, rpc: rpc, body: body)
        }
        revived.isWindowVisible = true
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await bsdWait("기권 시도") { resigns.value > 0 }
        await bsdSettle(server, [revived])
        let m = try #require(revived.match)
        #expect(!m.isFinished && !m.meFinalSent && m.startAtServerMs != nil && revived.session == nil, "결과 기다림 자리가 아니다")
        #expect(revived.scoreUnknown, "다시 켠 앱이 결과를 기다리는 동안 점수를 안다고 한다('0:0 · 1:00')")
        let waiting = BumpSoccerDuelStage.scene(store: revived, now: clock.up)
        #expect(waiting.scoreUnknown && waiting.clockText == BumpSoccerDuelText.unknownScore, "점수판 · 시계 — \(waiting.clockText)")
        var told = waiting
        told.scoreUnknown = false
        told.clockText = bk5HeaderClock(m.rules?.engineRules ?? .duel)
        let drawn = try bk5Field(waiting, goal: nil), lie = try bk5Field(told, goal: nil)
        let board = CGRect(x: 120, y: 6, width: 52, height: 26), clockChip = CGRect(x: 248, y: 4, width: 36, height: 22)
        let dBoard = drawn.differs(from: lie, in: board), dClock = drawn.differs(from: lie, in: clockChip)
        print("[박치기 12-08] 결과 기다리는 다시 켠 앱 — 점수판 갈림 \(dBoard) · 시계 \(dClock)")
        #expect(dBoard > 40 && dClock > 20, "'—' 가 안 그려졌다(점수판 \(dBoard) · 시계 \(dClock))")
        // 가운데 카드(12-08 · 세 기기 같은 글): 기권 답을 기다리는 동안은 결과 기다림 — 최종 보고 뒤 다시 켠 앱(final_sent)과 같은 두 줄.
        #expect(m.lostStateResignSent, "기권(lost_state)을 낸 판인데 판 값에 안 실렸다")
        #expect(BumpSoccerDuelText.waitingLine(m) == BumpSoccerDuelText.resultChecking, "가운데 카드 — \(BumpSoccerDuelText.waitingLine(m))")
        #expect(BumpSoccerDuelText.waitingSubline(m) == BumpSoccerDuelText.resultSoon, "아랫줄 — \(BumpSoccerDuelText.waitingSubline(m) ?? "-")")
        #expect(revived.screen == .waiting, "가운데 카드 자리가 아니다 — \(revived.screen)")
        // 다음 판 조회(state 다시 적용)에도 남는다 — 판 값은 state 마다 새로 짓는다.
        await revived.refreshState(matchID: m.id)
        #expect(revived.match?.lostStateResignSent == true, "판 조회 한 번에 결과 기다림이 풀렸다")
        // 〔12-08 기권 단추 · 세 기기 같은 규칙〕 기권 답을 기다리는 동안 [기권]은 꺼진다(코어 `canResign` — `awaitsResult` 와 같은 값).
        #expect(!revived.canResign, "'결과 확인 중…' 카드 아래 [기권]이 켜져 있다")
        let waitingPanel = try bk5Panel(revived, "18-restart-waiting-unknown")
        // ★ 기준선: 같은 판에서 기권 깃발만 끄면 옛 글 '곧 시작해요' · '…시작돼요'(다시 켠 앱이 결과를 기다리는데 판이 시작된다고 했다).
        var plain = try #require(revived.match)
        plain.lostStateResignSent = false
        #expect(BumpSoccerDuelText.waitingLine(plain) == BumpSoccerDuelText.getReady)
        #expect(BumpSoccerDuelText.waitingSubline(plain) == BumpSoccerDuelText.matchStarted(plain.opponentName))
        revived.match = plain
        let plainPanel = try bk5Panel(revived, nil)
        let canvasRect = BumpSoccerWindowLayout.canvasRect
        let card = CGRect(x: canvasRect.minX + 60, y: canvasRect.midY - 70, width: canvasRect.width - 120, height: 140)
        let dCard = waitingPanel.differs(from: plainPanel, in: card)
        print("[박치기 12-08] 결과 기다리는 다시 켠 앱 — 가운데 카드 갈림 \(dCard)")
        #expect(dCard > 1_000, "가운데 카드 글이 안 바뀌었다(\(dCard))")
        // [기권] 단추(왼쪽 열 — 내 카드 아래): 기준선(깃발만 끈 같은 판)은 켜짐, 기다림은 꺼짐 — 왼쪽 열은 단추 하나만 갈린다.
        #expect(revived.canResign, "★ 기준선: 깃발만 끈 같은 판에 [기권]이 꺼져 있다")
        let leftColumn = CGRect(x: 0, y: canvasRect.minY, width: max(0, canvasRect.minX - 2), height: canvasRect.height)
        let dResign = waitingPanel.differs(from: plainPanel, in: leftColumn)
        print("[박치기 12-08] 결과 기다리는 다시 켠 앱 — [기권] 칸 갈림 \(dResign)")
        #expect(dResign > 150, "[기권] 단추가 결과 기다림 동안에도 같은 모양이다(\(dResign))")
        a.reset()
        revived.reset()
    }
}
