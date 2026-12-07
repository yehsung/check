import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 언덕 드라이브 1:1 창 — **렌더**(신청 · 3-2-1 · 달리는 중 유령 · 넘어짐 멈춤 · 결승 · 결과).
// 판은 진짜 스토어로 세운다: 스텁 서버 host(네트워크 없음) + 시험이 쥔 시계 + 같은 씨앗의 상대 엔진이 보낸 프레임. 판 화면은
// 스토어 `snapshot(at:)` 이 고른 상태를 그리고, 픽셀 단언은 **값 하나만 바꾼 기준선**과 맞대어 그 겹(글자 · 유령)이 실제로 그 자리에
// 그려졌는지 잰다. PNG 는 `CHECK_HILL_DUEL_RENDER_DIR`(없으면 임시 폴더 hill-duel)에 남긴다 — 사람이 직접 본다.

private struct HRRenderError: Error { let what: String }

@MainActor
private enum HRRetention { static var hosts: [HDSHost] = [] }

private let hrSeed: UInt64 = 20_261_206

@MainActor
private func hrMake(_ label: String, clock: HDSClock) -> HillDuelStore {
    // 이름표에 한글 · 빈칸(시험 인자 설명)이 들어오면 URL 이 안 선다 — 영숫자 · 줄표만 남긴다.
    let safe = String(label.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" })
    let host = "hill-duel-render-\(safe)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in nil }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = HDSHost(service: service, userID: hdwMe)
    HRRetention.hosts.append(owner)
    let store = HillDuelStore()
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.appBuild = { 500 }
    store.makeFrameChannel = { nil }
    return store
}

/// 상대 엔진(같은 씨앗 · 같은 규칙). `gasAfter` 초 뒤부터 가속을 밟는다.
private struct HROpponent {
    var game = HillGame(seed: hrSeed, mode: .duel(goalMeters: 1_000, limitTicks: 180 * HillGame.stepsPerSecond))
    let gasAfterTicks: Int
    var seq = 0

    init(gasAfter seconds: Double) {
        gasAfterTicks = Int((seconds * Double(HillGame.stepsPerSecond)).rounded())
        game.action()
    }

    mutating func run(to seconds: Double) {
        let target = Int(seconds * Double(HillGame.stepsPerSecond))
        while game.tick < target, game.phase == .running {
            if game.tick >= gasAfterTicks { game.setControls(gas: true, brake: false) }
            game.step()
        }
    }
}

/// 한 판: 상태를 받아 3초 카운트다운을 세우고, 0.2초 걸음으로 시계를 밀며 내 엔진을 따라잡고 상대 프레임을 먹인다.
@MainActor
private final class HRRace {
    let clock: HDSClock
    let store: HillDuelStore
    let start: Double
    let myGasAfter: Double?
    var opponent: HROpponent
    let feedsFrames: Bool
    private(set) var at: Double   // 출발 기준 초(음수 = 카운트다운)

    init(_ label: String, myGasAfter: Double?, opponentGasAfter: Double, feedsFrames: Bool = true) throws {
        let clock = HDSClock()
        let store = hrMake(label, clock: clock)
        let nowMs = clock.wallMs
        let state = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, stake: 5, opSeq: 1))
        self.clock = clock
        self.store = store
        start = clock.up + 3
        at = -3
        self.myGasAfter = myGasAfter
        opponent = HROpponent(gasAfter: opponentGasAfter)
        self.feedsFrames = feedsFrames
        store.applyState(state)
        if myGasAfter == 0 { store.pedal(gas: true, down: true) }   // 카운트다운 중에 밟아 둔다(출발과 함께 간다)
    }

    var now: Double { start + at }

    /// 출발 기준 `seconds` 까지 0.2초 걸음으로 민다.
    func run(to seconds: Double) {
        while at < seconds - 1e-9 {
            let next = min(seconds, at + 0.2)
            clock.advance(next - at)
            at = next
            if let gas = myGasAfter, gas > 0, at >= gas, !store.gasHeld { store.pedal(gas: true, down: true) }
            store.catchUpEngine(at: clock.up)
            if at >= 0, feedsFrames {
                opponent.run(to: at)
                opponent.seq += 1
                store.applyFrame(HillDuelFrame(game: opponent.game, seq: opponent.seq))
            }
        }
        // 따라잡기는 한 번에 2초까지라 마지막에 몇 번 더 민다(앱의 매 프레임 호출과 같다).
        for _ in 0..<4 { store.catchUpEngine(at: clock.up) }
        store.advanceGhost(at: clock.up)
    }

    var shot: HillDuelSnapshot { store.snapshot(at: clock.up) }
}

// MARK: - 그리기 · 픽셀

@MainActor
private func hrBitmap(_ view: some View, _ what: String) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.environment(\.colorScheme, .dark), scale: 2) else {
        throw HRRenderError(what: what)
    }
    return bitmap
}

@MainActor
private func hrPanel(_ race: HRRace) throws -> NSBitmapImageRep {
    try hrBitmap(HillDuelPanel(store: race.store, fixedNow: race.clock.up, clipsListInsteadOfScroll: true), "panel")
}

/// 판 그림 칸 하나(스토어 한 장 · 필요하면 한 장의 값만 바꿔서).
@MainActor
private func hrStage(_ race: HRRace, _ edit: (inout HillDuelSnapshot) -> Void = { _ in }) throws -> NSBitmapImageRep {
    var shot = race.shot
    edit(&shot)
    let view = HillDuelStage(store: race.store, shot: shot, now: race.clock.up)
        .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height)
    return try hrBitmap(view, "stage")
}

private func hrSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_HILL_DUEL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("hill-duel")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// sRGB 8비트 픽셀 읽기(좌표는 **pt** — 2배 그림이라 픽셀은 ×2).
private struct HRImage {
    let width: Int
    let height: Int
    private let bytes: [UInt8]
    private let bytesPerRow: Int
    private let samples: Int
    private let offset: Int

    init(_ rep: NSBitmapImageRep) throws {
        let srgb = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
        guard srgb.bitsPerSample == 8, !srgb.isPlanar, srgb.samplesPerPixel >= 3, let data = srgb.bitmapData else {
            throw HRRenderError(what: "pixel format")
        }
        width = srgb.pixelsWide
        height = srgb.pixelsHigh
        bytesPerRow = srgb.bytesPerRow
        samples = srgb.samplesPerPixel
        offset = srgb.bitmapFormat.contains(.alphaFirst) ? 1 : 0
        bytes = Array(UnsafeBufferPointer(start: data, count: bytesPerRow * height))
    }

    func rgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let i = y * bytesPerRow + x * samples + offset
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    func pixels(in rect: CGRect) -> [(x: Int, y: Int)] {
        let x0 = max(0, Int(rect.minX * 2)), x1 = min(width, Int(rect.maxX * 2))
        let y0 = max(0, Int(rect.minY * 2)), y1 = min(height, Int(rect.maxY * 2))
        guard x0 < x1, y0 < y1 else { return [] }
        var out: [(x: Int, y: Int)] = []
        out.reserveCapacity((x1 - x0) * (y1 - y0))
        for y in y0..<y1 { for x in x0..<x1 { out.append((x, y)) } }
        return out
    }

    func count(in rect: CGRect, _ test: ((r: Int, g: Int, b: Int)) -> Bool) -> Int {
        pixels(in: rect).reduce(0) { $0 + (test(rgb($1.x, $1.y)) ? 1 : 0) }
    }

    var all: CGRect { CGRect(x: 0, y: 0, width: CGFloat(width) / 2, height: CGFloat(height) / 2) }
}

/// 두 그림에서 갈린 픽셀(채널 합 차 > 24) — pt 좌표와 앞 그림의 색.
private func hrDiff(_ a: HRImage, _ b: HRImage) -> [(x: Double, y: Double, a: (r: Int, g: Int, b: Int), b: (r: Int, g: Int, b: Int))] {
    guard a.width == b.width, a.height == b.height else { return [] }
    var out: [(x: Double, y: Double, a: (r: Int, g: Int, b: Int), b: (r: Int, g: Int, b: Int))] = []
    for p in a.pixels(in: a.all) {
        let ca = a.rgb(p.x, p.y), cb = b.rgb(p.x, p.y)
        if abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b) > 24 {
            out.append((Double(p.x) / 2, Double(p.y) / 2, ca, cb))
        }
    }
    return out
}

private func hrNear(_ c: (r: Int, g: Int, b: Int), _ hex: Int, tolerance: Int) -> Bool {
    abs(c.r - (hex >> 16 & 0xFF)) <= tolerance && abs(c.g - (hex >> 8 & 0xFF)) <= tolerance && abs(c.b - (hex & 0xFF)) <= tolerance
}

/// 넘어짐이 처음 나는 시각(초) — 같은 씨앗 · 출발부터 가속. 렌더 시각을 이 값에서 잡는다(손으로 적은 시각이면 엔진이 바뀔 때 엉뚱한 장면이 된다).
private func hrFirstCrashSeconds() -> Double? {
    var game = HillGame(seed: hrSeed, mode: .duel(goalMeters: 1_000, limitTicks: 180 * HillGame.stepsPerSecond))
    game.setControls(gas: true, brake: false)
    game.action()
    while game.phase == .running, game.tick < 180 * HillGame.stepsPerSecond {
        game.step()
        if game.respawnTicksLeft > 0 { return Double(game.tick) / Double(HillGame.stepsPerSecond) }
    }
    return nil
}

// MARK: - 시험

@MainActor
@Suite("언덕 드라이브 1:1 렌더 — 신청 · 3-2-1 · 유령 · 넘어짐 · 결승 · 결과", .serialized)
struct V04xxHillDuelRenderTests {
    /// 신청: 팝오버 배너(높이 예산 92pt 안) · 창 로비(받은 신청 줄).
    @Test
    func invite() throws {
        let lobbyJSON = hdwLobbyJSON(incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdwPeer, name: "시험사용자2",
                                                 expires: 1_800_000_050_000)])
        let lobby = try hdwDecode(HillDuelLobbyResponse.self, lobbyJSON)
        let room = try #require(lobby.me?.incoming?.first)
        let banner = try hrBitmap(
            HillDuelInviteBanner(room: room, onJoin: {}, onDecline: {}, onOpen: {})
                .frame(width: CheckMenuView.contentColumnWidth)
                .padding(8)
                .background(Color(red: 0.11, green: 0.12, blue: 0.15)),
            "banner")
        hrSave(banner, "01-invite-banner")
        let bannerHeight = Double(banner.pixelsHigh) / 2 - 16
        #expect(bannerHeight <= Double(CheckMenuView.hillDuelInviteBannerHeight) + 1,
                "배너가 \(bannerHeight)pt — 팝오버 높이 예산(\(CheckMenuView.hillDuelInviteBannerHeight)pt)을 넘는다")

        let clock = HDSClock()
        let store = hrMake("lobby", clock: clock)
        store.doorOpen = true
        store.lobby = lobby
        let withInvite = try hrBitmap(HillDuelPanel(store: store, clipsListInsteadOfScroll: true), "lobby")
        hrSave(withInvite, "02-invite-lobby")
        #expect(store.visibleInvites.count == 1)
        // ★ 기준선: 같은 로비에서 받은 신청만 뺀다 — 그림이 갈려야 받은 신청 줄이 실제로 그려진 것이다.
        store.lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON())
        let without = try hrBitmap(HillDuelPanel(store: store, clipsListInsteadOfScroll: true), "lobby-baseline")
        let diff = hrDiff(try HRImage(withInvite), try HRImage(without))
        #expect(diff.count > 1_500, "받은 신청 줄이 로비에 안 그려졌다(갈린 픽셀 \(diff.count))")
        store.reset()
    }

    /// 3-2-1: 시작 2.4초 전 — 스토어가 카운트다운을 고르고, 판 그림 가운데에 흰 숫자가 선다.
    @Test
    func countdown() throws {
        let race = try HRRace("countdown", myGasAfter: 0, opponentGasAfter: 0)
        race.run(to: -2.4)
        let shot = race.shot
        #expect(shot.screen == .countdown)
        #expect(Int((shot.countdown ?? 0).rounded(.up)) == 3, "카운트다운 \(String(describing: shot.countdown))")
        hrSave(try hrPanel(race), "03-countdown")
        let stage = try HRImage(try hrStage(race))
        // ★ 기준선: 같은 장에서 겹만 끈다(.finished 는 겹이 없다).
        let plain = try HRImage(try hrStage(race) { $0.screen = .finished })
        let diff = hrDiff(stage, plain)
        let size = HillDuelWindowLayout.canvasSize
        // 숫자는 출발선의 차 위로 `countdownLift` 만큼 올라가 선다 — 그 자리의 상자(가운데 그대로면 아잉이 얼굴을 덮었다).
        let lift = HillDuelWindowLayout.countdownLift
        let center = CGRect(x: size.width / 2 - 70, y: size.height / 2 - lift - 65, width: 140, height: 130)
        let inCenter = diff.filter { center.contains(CGPoint(x: $0.x, y: $0.y)) }
        let white = inCenter.filter { $0.a.r > 225 && $0.a.g > 225 && $0.a.b > 225 }
        #expect(white.count > 400, "가운데 흰 숫자가 없다(흰 픽셀 \(white.count))")
        #expect(Double(inCenter.count) >= Double(diff.count) * 0.9, "숫자가 가운데가 아닌 곳에 그려졌다")
        // ★ 기준선: 같은 숫자가 올리기 전 자리(가운데 아래쪽 절반)에는 거의 없다 — 차 · 얼굴 자리를 비웠다.
        let carBand = CGRect(x: size.width / 2 - 70, y: size.height / 2 + 10, width: 140, height: 60)
        let onCar = diff.filter { carBand.contains(CGPoint(x: $0.x, y: $0.y)) }
        #expect(Double(onCar.count) <= Double(diff.count) * 0.05, "숫자가 출발선의 차를 덮는다(\(onCar.count)/\(diff.count))")
        race.store.reset()
    }

    /// 달리는 중: 상대 프레임이 오면 유령(#FFC978 · 0.38)이 그 자리에 그려진다. 기준선 = 같은 장에서 유령만 뺀 그림.
    @Test
    func runningWithGhost() throws {
        let crash = try #require(hrFirstCrashSeconds(), "같은 씨앗 · 가속만으로는 3분 안에 안 넘어진다 — 넘어짐 장면을 못 잡는다")
        let at = min(12, crash - 1.5)
        #expect(at > 3, "첫 넘어짐이 너무 이르다(\(crash)초)")
        // 나는 0.6초 늦게 밟는다 → 상대(바로 밟음)가 앞서지만 유령은 250ms 늦게 그려지므로 화면 안 조금 앞에 선다.
        var chosen: HRRace?
        for delay in [0.6, 0.45, 0.3, 0.0] {
            let race = try HRRace("running-\(delay)", myGasAfter: delay, opponentGasAfter: 0)
            race.run(to: at)
            guard let game = race.store.game, let pose = race.store.ghost.pose() else { continue }
            let frame = HillFrame(game: game)
            let sx = frame.sx(CGFloat(pose.x)), carX = frame.sx(frame.cx)
            if sx > 40, sx < HillDrawing.logicalWidth - 40, abs(sx - carX) > 30 { chosen = race; break }
            race.store.reset()
        }
        let race = try #require(chosen, "유령이 화면 안 · 내 차와 떨어진 자리에 서는 출발 차이를 못 찾았다")
        let shot = race.shot
        #expect(shot.screen == .playing && shot.respawnSeconds == nil && !shot.waitingForResult)
        #expect(shot.hasGhost && !shot.ghostStale, "프레임이 방금 왔는데 유령이 없거나 흐리다")
        #expect(shot.opponentDistance > 0 && shot.myDistance > 0)
        hrSave(try hrPanel(race), "04-running-ghost")

        let withGhost = try HRImage(try hrStage(race))
        let saved = race.store.ghost
        race.store.ghost = HillDuelGhost()          // ★ 기준선: 유령만 뺀다(엔진 · 시각 그대로)
        let noGhost = try HRImage(try hrStage(race))
        race.store.ghost = saved
        let diff = hrDiff(withGhost, noGhost)
        #expect(diff.count > 400, "유령이 안 그려졌다(갈린 픽셀 \(diff.count))")
        // 갈린 픽셀은 주황 쪽으로 기운다(유령 #FFC978 — 빨강이 파랑보다 더 오른다).
        let warm = diff.filter { ($0.a.r - $0.b.r) > ($0.a.b - $0.b.b) }
        #expect(Double(warm.count) >= Double(diff.count) * 0.6, "갈린 픽셀이 유령 색이 아니다(\(warm.count)/\(diff.count))")
        // 자리: 갈린 픽셀의 가운데가 유령의 화면 자리(엔진 좌표 → 캔버스)와 가깝다.
        let game = try #require(race.store.game)
        let pose = try #require(race.store.ghost.pose())
        let t = MiniGameProjection(container: HillDuelWindowLayout.canvasSize, logicalSize: MiniGameCanvas.logicalSize)
        let expectedX = Double(t.origin.x + HillFrame(game: game).sx(CGFloat(pose.x)) * t.scale)
        let meanX = diff.map(\.x).reduce(0, +) / Double(max(diff.count, 1))
        #expect(abs(meanX - expectedX) < 45, "유령이 엉뚱한 자리에 그려졌다(가운데 \(meanX) · 기대 \(expectedX))")
        race.store.reset()
    }

    /// 넘어짐: 스토어가 3초 멈춤을 고르고, 판 그림 아래에 '3초 뒤 다시 출발' 알약이 #FFC978 글자로 선다.
    @Test
    func crashPause() throws {
        let crash = try #require(hrFirstCrashSeconds())
        let race = try HRRace("crash", myGasAfter: 0, opponentGasAfter: 0.3)
        race.run(to: crash + 0.5)
        let shot = race.shot
        #expect(shot.screen == .playing)
        #expect(shot.myStatus == .respawning, "넘어진 시각 0.5초 뒤인데 멈춤 상태가 아니다(\(shot.myStatus))")
        #expect(shot.respawnSeconds == 3, "남은 멈춤 \(String(describing: shot.respawnSeconds))초 — 3초 멈춤의 0.5초 지점이면 3")
        #expect(shot.myCrashes == 1)
        hrSave(try hrPanel(race), "05-crash-pause")
        let pause = try HRImage(try hrStage(race))
        let plain = try HRImage(try hrStage(race) { $0.respawnSeconds = nil })   // ★ 기준선: 멈춤 값만 뺀다
        let diff = hrDiff(pause, plain)
        let size = HillDuelWindowLayout.canvasSize
        let lowerHalf = diff.filter { $0.y > size.height / 2 }
        #expect(diff.count > 300 && Double(lowerHalf.count) >= Double(diff.count) * 0.95, "멈춤 알약이 아래에 없다")
        let tint = diff.filter { hrNear($0.a, 0xFFC978, tolerance: 40) }
        #expect(tint.count > 40, "'다시 출발' 글자가 유령 색이 아니다(\(tint.count))")
        race.store.reset()
    }

    /// 결승: 1,000 m 에 닿으면 엔진이 멈추고 '판정 중' 알약 · 결과를 기다린다. 이어서 서버 결과(이김 · +5) → 결과 카드.
    @Test
    func goalThenResult() throws {
        // 결승은 85.36초(씨앗 20261206 · 가속만 — 왕복 시험과 같은 값). 상대는 0.4초 늦게 밟아 아직 결승 전이다.
        let race = try HRRace("goal", myGasAfter: 0, opponentGasAfter: 0.4)
        race.run(to: 85.6)
        let shot = race.shot
        #expect(shot.screen == .playing && shot.waitingForResult, "결승 뒤인데 결과 기다림이 아니다")
        #expect(shot.myStatus == .finished && shot.myDistance == 1_000, "내 거리 \(shot.myDistance) · \(shot.myStatus)")
        #expect(shot.opponentDistance < 1_000, "0.4초 늦게 출발한 상대가 이미 결승이다")
        hrSave(try hrPanel(race), "06-goal")
        let waiting = try HRImage(try hrStage(race))
        let plain = try HRImage(try hrStage(race) { $0.waitingForResult = false })   // ★ 기준선
        let diff = hrDiff(waiting, plain)
        #expect(diff.count > 300 && diff.allSatisfy { $0.y > HillDuelWindowLayout.canvasSize.height / 2 },
                "결승 알약이 판 그림 아래에 없다(\(diff.count))")
        #expect(diff.filter { $0.a.r > 225 && $0.a.g > 225 && $0.a.b > 225 }.count > 40, "결승 글자가 흰색이 아니다")

        // 서버 결과: 내가 이김 · 판돈 5.
        let nowMs = race.clock.wallMs
        race.store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 85_600, stake: 5, meSeq: 99, meDist: 1_000,
            opDist: shot.opponentDistance, meGoalMs: nowMs - 240, result: "win", winner: hdwMe, reason: "goal",
            finalMe: 1_000, finalOp: shot.opponentDistance)))
        let match = try #require(race.store.match)
        #expect(match.outcome == .win && match.rubyDelta == 5 && match.endReason == .goal)
        #expect(race.shot.screen == .finished)
        hrSave(try hrPanel(race), "07-result")

        // 결과 카드: 이김 제목은 유령 색(#FFC978) · 루비는 초록. ★ 기준선 = 같은 판을 진 카드(제목 흰색 · 루비 빨강).
        let won = try HRImage(try hrBitmap(HillDuelResultCard(store: race.store, shot: race.shot), "won"))
        let loser = hrMake("result-loss", clock: HDSClock())
        loser.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 85_600, stake: 5, meSeq: 99, meDist: shot.opponentDistance,
            opDist: 1_000, opGoalMs: nowMs - 240, result: "win", winner: hdwPeer, reason: "goal",
            finalMe: shot.opponentDistance, finalOp: 1_000)))
        #expect(loser.match?.outcome == .loss && loser.match?.rubyDelta == -5)
        let lost = try HRImage(try hrBitmap(HillDuelResultCard(store: loser, shot: loser.snapshot(at: 0)), "lost"))
        let gold = { (c: (r: Int, g: Int, b: Int)) in hrNear(c, 0xFFC978, tolerance: 36) }
        let green = { (c: (r: Int, g: Int, b: Int)) in hrNear(c, 0x5EE0A0, tolerance: 36) }
        let red = { (c: (r: Int, g: Int, b: Int)) in hrNear(c, 0xFF7375, tolerance: 36) }
        let wonGold = won.count(in: won.all, gold), lostGold = lost.count(in: lost.all, gold)
        #expect(wonGold > lostGold + 150, "이김 제목이 유령 색이 아니다(이김 \(wonGold) · 짐 \(lostGold))")
        #expect(won.count(in: won.all, green) > 20 && lost.count(in: lost.all, green) < 5, "+5루비가 초록으로 안 섰다")
        #expect(lost.count(in: lost.all, red) > 20 && won.count(in: won.all, red) < 5, "-5루비가 빨강으로 안 섰다")
        race.store.reset()
        loser.reset()
    }
}
