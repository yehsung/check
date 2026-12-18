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
    // 가속만 밟는 대본(1,000 m 결승 · 넘어짐 한 번)은 고전 코스 판에서 잰다 — 묘기 코스는 HillStuntGoldenTests.
    store.course = .classic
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
    var game: HillGame
    let gasAfterTicks: Int
    var seq = 0

    init(gasAfter seconds: Double, course: HillGame.Course = .classic) {
        game = HillGame(seed: hrSeed, mode: .duel(goalMeters: 1_000, limitTicks: 180 * HillGame.stepsPerSecond), course: course)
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
    /// 상대 프레임을 먹이는가 — 시험이 중간에 끈다(상대 앱이 끝난 뒤 1초 보내고 멎는 자리).
    var feedsFrames: Bool
    private(set) var at: Double   // 출발 기준 초(음수 = 카운트다운)

    init(_ label: String, myGasAfter: Double?, opponentGasAfter: Double, feedsFrames: Bool = true, course: HillGame.Course = .classic) throws {
        let clock = HDSClock()
        let store = hrMake(label, clock: clock)
        store.course = course
        let nowMs = clock.wallMs
        let state = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, stake: 5, opSeq: 1))
        self.clock = clock
        self.store = store
        start = clock.up + 3
        at = -3
        self.myGasAfter = myGasAfter
        opponent = HROpponent(gasAfter: opponentGasAfter, course: course)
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

    /// 12-18 묘기 코스 1:1(디자인 확인 장): 앱의 1:1 은 묘기 코스(HillCourse.current)다. 둘 다 가속 — 조각(점프대 · 웅덩이 등)이
    /// 화면에 선 첫 때를 찍는다. PNG `stunt-race`(CHECK_HILL_STUNT_RENDER_DIR 이 있으면 그 폴더에도).
    @Test
    func stuntCourseRace() throws {
        #expect(HillCourse.current == .stunt)
        let race = try HRRace("stunt-race", myGasAfter: 0.3, opponentGasAfter: 0, course: HillCourse.current)
        var shotAt: Double?
        var t = 1.0
        while t <= 30 {
            race.run(to: t)
            if let game = race.store.game, let course = game.terrain.stunt, game.phase == .running, race.shot.respawnSeconds == nil {
                let frame = HillFrame(game: game)
                let onScreen = course.zones.contains { z in
                    let feature: Int? = switch z.piece {
                    case .kicker, .pit: z.lipN
                    case .bridge: z.anchorN
                    case .loop: z.entryN
                    default: nil
                    }
                    guard let feature else { return false }
                    let x = frame.sx(CGFloat(feature) * 0.5)
                    return x > 190 && x < HillDrawing.logicalWidth - 40
                }
                if onScreen { shotAt = t; break }
            }
            t += 0.2
        }
        #expect(shotAt != nil, "30초 안에 점프대 · 웅덩이 · 다리 · 고리가 화면에 서는 때를 못 찾았다")
        let game = try #require(race.store.game)
        #expect(game.course == .stunt && game.terrain.stunt != nil)
        let panel = try hrPanel(race)
        hrSave(panel, "stunt-race")
        if let dir = ProcessInfo.processInfo.environment["CHECK_HILL_STUNT_RENDER_DIR"],
           let png = panel.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("mac-duel-race.png"))
        }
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

    /// 상대 결승 뒤(12-07 검토 F1): 상대 앱은 끝난 뒤 1초만 방송하고 멎는다 — 아직 달리는 내 판에 '연결 확인 중'이 뜨면 안 된다.
    /// 유령은 마지막 자리(결승선)에 흐리지 않고 서고, 이름표 옆에 '결승' 칩(유령 색 바탕)이 붙는다.
    /// ★ 기준선 둘: (가) 같은 장을 옛 규칙(멎음 = 끊김 — 흐림 · 상대 '달림')으로 그리면 아래에 빨간 '연결 확인 중' 알약이 선다.
    /// (나) 같은 장에서 상대 상태만 '달림'으로 바꾸면 칩이 없다 — 갈린 픽셀이 칩이고, 이름표 옆 유령 자리 위에 있다.
    @Test
    func opponentGoalIsNotStale() throws {
        // 둘 다 출발부터 밟다가 나만 결승 조금 전에 브레이크 — 상대는 85.36초에 결승하고 나는 결승 몇 m 앞에 선다(83.5초면 999 m ·
        // 유령은 2~3 m 앞 화면 안). 엔진이 바뀌어도 장면이 서게 몇 시각을 차례로 본다.
        var chosen: HRRace?
        for brakeAt in [83.5, 83.6, 83.4, 83.3, 83.7] {
            let race = try HRRace("opgoal-\(Int(brakeAt * 10))", myGasAfter: 0, opponentGasAfter: 0)
            race.run(to: brakeAt)
            race.store.pedal(gas: true, down: false)
            race.store.pedal(gas: false, down: true)
            race.run(to: 85.36 + 1.0)                  // 상대: 결승 + 1초 방송
            race.feedsFrames = false
            race.run(to: 85.36 + 2.6)                  // 그 뒤 1.6초 멎음
            guard let game = race.store.game, let pose = race.store.ghost.pose(), race.shot.myStatus != .finished,
                  !race.shot.waitingForResult else { race.store.reset(); continue }
            let frame = HillFrame(game: game)
            let sx = frame.sx(CGFloat(pose.x))
            if sx > 40, sx < HillDrawing.logicalWidth - 40 { chosen = race; break }
            race.store.reset()
        }
        let race = try #require(chosen, "상대 결승 뒤 내 차가 아직 달리고 유령이 화면 안에 서는 브레이크 시각을 못 찾았다")
        let shot = race.shot
        #expect(shot.screen == .playing && !shot.waitingForResult)
        #expect(race.store.ghost.isStale(at: race.clock.up), "방송이 1초 넘게 멎은 자리여야 한다")
        #expect(shot.opponentStatus == .finished && !shot.ghostStale, "상대 결승인데 끊김으로 그린다")
        #expect(race.store.ghost.pose()?.status == .finished && shot.opponentDistance == 1_000)
        hrSave(try hrPanel(race), "08-opponent-goal-chip")

        let fixed = try HRImage(try hrStage(race))
        let old = try HRImage(try hrStage(race) { $0.ghostStale = true; $0.opponentStatus = .running })     // ★ (가)
        let plain = try HRImage(try hrStage(race) { $0.opponentStatus = .running })                         // ★ (나)
        let size = HillDuelWindowLayout.canvasSize
        // (가): 옛 규칙의 '연결 확인 중' 빨간 글자(판 그림 아래 1/4)가 고친 그림에는 없다. 해질녘 하늘도 붉어 색만 세면 섞인다 — 갈린 픽셀만 센다.
        let pill = hrDiff(old, fixed).filter { $0.y > size.height * 0.75 && hrNear($0.a, 0xFF7375, tolerance: 36) }
        #expect(pill.count > 40, "옛 규칙의 '연결 확인 중' 알약이 고친 그림에도 있다 · 또는 ★ 기준선이 안 섰다(\(pill.count))")
        let diff = hrDiff(fixed, plain)
        #expect(diff.allSatisfy { $0.y < size.height / 2 }, "고친 그림 아래쪽에 겹이 있다(알약 · 흐림) — 칩만 달라야 한다")
        // (나): 칩 — 유령 색 **바탕**(꽉 찬 캡슐)만큼 유령 색 픽셀이 는다(이름표는 어두운 바탕 · 유령 색 글자라 자리만 옮겨도 이만큼 안 는다).
        // 갈린 픽셀은 유령 자리 위(이름표 높이)에 모여 있다.
        let goldColor = { (c: (r: Int, g: Int, b: Int)) in hrNear(c, 0xFFC978, tolerance: 40) }
        let goldGain = fixed.count(in: fixed.all, goldColor) - plain.count(in: plain.all, goldColor)
        #expect(diff.count > 150 && goldGain > 600, "'결승' 칩(유령 색 바탕)이 안 그려졌다(갈린 \(diff.count) · 유령 색 +\(goldGain))")
        let game = try #require(race.store.game)
        let pose = try #require(race.store.ghost.pose())
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        let hf = HillFrame(game: game)
        let ghostY = Double(t.origin.y + hf.sy(CGFloat(pose.y)) * t.scale)
        #expect(diff.allSatisfy { $0.y < ghostY }, "칩이 유령보다 아래에 그려졌다(유령 y \(ghostY) · 가장 아래 \(diff.map(\.y).max() ?? -1))")

        // 경계(12-07 검토 F1): 상대 결승 뒤 **내가 결승** — 브레이크를 풀고 밟아 마저 간다(판은 아직 안 닫힘 · 방송은 계속 멎음).
        // 판정 기다림만 서고 유령은 흐리지 않는다(상대 끝) · 상태는 둘 다 결승.
        race.store.pedal(gas: false, down: false)
        race.store.pedal(gas: true, down: true)
        var waited = 85.36 + 2.6
        while race.store.game?.endReason == nil, waited < 85.36 + 12 {
            waited += 0.4
            race.run(to: waited)
        }
        let mine = race.shot
        #expect(mine.myStatus == .finished && mine.waitingForResult && mine.screen == .playing, "상대 결승 뒤 내가 결승하지 못했다")
        #expect(mine.opponentStatus == .finished && !mine.ghostStale, "상대 결승 뒤 내 결승: 판정을 기다리는데 유령을 흐린다")
        race.store.reset()
    }

    /// 큰 거리 숫자(12-07 결정 · 안드로이드 ece57fd4 와 같은 뜻): 판 중 앱을 다시 켜면 새 엔진은 출발선부터라 판 그림의 큰 숫자가
    /// 엔진 거리(16 m), 진행 막대 · 결과 카드는 서버 거리(38 m)였다. 큰 숫자도 '내 거리'(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종).
    /// ★ 기준선: 같은 판 · 같은 엔진 · 같은 시각에 **서버 거리만 다른** 두 판 — 큰 숫자 자리(오른쪽 위)만 달라야 한다(엔진 거리를 그리면
    /// 두 그림이 똑같다). 결과도 같다 — 엔진 없는 끝난 판(다시 켠 앱이 받은 끝난 판)의 큰 숫자 = 결과 카드의 서버 최종.
    @Test
    func bigDistanceIsTheServerDistance() throws {
        /// 출발 2초 뒤에 다시 켠 앱(새 스토어 · 새 엔진) — 서버에는 `meDist` m 가 적혀 있다. 0.5초 더 흘려 엔진을 따라잡힌다.
        func resumed(_ label: String, meDist: Int) throws -> (store: HillDuelStore, clock: HDSClock) {
            let clock = HDSClock()
            let store = hrMake(label, clock: clock)
            let nowMs = clock.wallMs
            store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
                nowMs: nowMs, startMs: nowMs - 2_000, stake: 5, meSeq: meDist > 0 ? 9 : 1, meDist: meDist, opSeq: 1)))
            clock.advance(0.5)
            for _ in 0..<4 { store.catchUpEngine(at: clock.up) }
            return (store, clock)
        }
        func finished(_ label: String, finalMe: Int) throws -> (store: HillDuelStore, clock: HDSClock) {
            let clock = HDSClock()
            let store = hrMake(label, clock: clock)
            let nowMs = clock.wallMs
            store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
                status: "finished", nowMs: nowMs, startMs: nowMs - 90_000, stake: 5, meSeq: 30, meDist: finalMe, opDist: 1_000,
                opGoalMs: nowMs - 4_000, result: "win", winner: hdwPeer, reason: "goal", finalMe: finalMe, finalOp: 1_000)))
            return (store, clock)
        }
        func stageBitmap(_ s: (store: HillDuelStore, clock: HDSClock)) throws -> NSBitmapImageRep {
            let view = HillDuelStage(store: s.store, shot: s.store.snapshot(at: s.clock.up), now: s.clock.up)
                .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height)
            return try hrBitmap(view, "stage")
        }
        func stage(_ s: (store: HillDuelStore, clock: HDSClock)) throws -> HRImage { try HRImage(try stageBitmap(s)) }
        // 큰 숫자 자리: 논리 좌표 오른쪽 위(글자 끝 x 282 · 가운데 y 25 — 숫자 25pt · 그림자 한 겹) → 판 그림 칸 좌표.
        let size = HillDuelWindowLayout.canvasSize
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        let hud = CGRect(x: t.origin.x + 160 * t.scale, y: t.origin.y, width: 132 * t.scale, height: 42 * t.scale)
        func onlyNumber(_ a: HRImage, _ b: HRImage, _ what: String) {
            let diff = hrDiff(a, b)
            #expect(diff.count > 80, "\(what): 서버 거리만 다른 두 판의 큰 숫자가 같다 — 엔진 거리를 그린다(갈린 \(diff.count))")
            let outside = diff.filter { !hud.contains(CGPoint(x: $0.x, y: $0.y)) }
            #expect(outside.isEmpty, "\(what): 큰 숫자 자리 밖이 달라졌다(\(outside.count)) — 이 비교가 숫자만 재지 않는다")
        }

        let fresh = try resumed("bignum-fresh", meDist: 0)
        let revived = try resumed("bignum-revived", meDist: 38)
        let engine = try #require(revived.store.game).score
        #expect(engine < 38, "★ 기준선: 다시 켠 엔진(\(engine) m)이 서버 거리(38 m)보다 짧지 않다 — 이 장면이 결함을 재지 못한다")
        #expect(try #require(fresh.store.game).score == engine, "두 판의 엔진이 같은 자리가 아니다")
        let shot = revived.store.snapshot(at: revived.clock.up)
        #expect(shot.screen == .playing && shot.myDistance == 38, "진행 막대 값이 서버 거리가 아니다(\(shot.myDistance))")
        #expect(fresh.store.snapshot(at: fresh.clock.up).myDistance == engine)
        onlyNumber(try stage(revived), try stage(fresh), "다시 켠 판")
        hrSave(try hrBitmap(HillDuelPanel(store: revived.store, fixedNow: revived.clock.up, clipsListInsteadOfScroll: true), "panel"),
               "09-resumed-server-distance")

        // 결과(서버 최종): 엔진 없는 끝난 판 — 결과 카드의 712 m 가 판 그림 큰 숫자에도 선다(★ 기준선 = 서버 최종 0 m 판).
        let won = try finished("bignum-final", finalMe: 712)
        let zero = try finished("bignum-zero", finalMe: 0)
        #expect(won.store.game == nil, "끝난 판을 받은 다시 켠 앱에 엔진이 섰다 — 결과 장면이 엔진 없는 판을 재지 못한다")
        #expect(won.store.snapshot(at: won.clock.up).screen == .finished && won.store.snapshot(at: won.clock.up).myDistance == 712)
        onlyNumber(try stage(won), try stage(zero), "결과")
        // 창에서는 결과 카드가 판 그림 위 숫자 자리를 덮는다 — 사람이 보는 사진은 판 그림 칸만.
        hrSave(try stageBitmap(won), "10-result-server-final-stage")
        for s in [fresh, revived, won, zero] { s.store.reset() }
    }

    /// 판 끝(12-07 결정 G1): 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다 — 끝난 뒤 3초를 흘려도(화면 프레임이 엔진 · 유령을 미는
    /// 길 그대로) 창 그림이 한 픽셀도 안 바뀐다. 멈추지 않으면 결과 카드 뒤에서 손 뗀 차가 굴러가고 시계가 흘렀다.
    /// ★ 기준선: 끝나기 전 같은 3초는 창 그림이 바뀐다(차 · 땅 · 시계 · 유령).
    @Test
    func finishedBoardStandsStill() throws {
        let race = try HRRace("freeze", myGasAfter: 0, opponentGasAfter: 0.4)
        race.run(to: 17)
        let before = try HRImage(try hrPanel(race))
        race.run(to: 20)
        let live = try HRImage(try hrPanel(race))
        let moving = hrDiff(before, live).count
        #expect(moving > 2_000, "★ 기준선: 끝나기 전 3초인데 창 그림이 거의 안 바뀌었다(갈린 \(moving))")
        let shot = race.shot
        #expect(shot.screen == .playing && !shot.waitingForResult)
        // 서버 결과: 상대 기권(내 승 +5) — 판이 끝난 순간.
        let nowMs = race.clock.wallMs
        race.store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 20_000, stake: 5, meSeq: 99, meDist: shot.myDistance,
            opDist: shot.opponentDistance, result: "challenger_win", winner: hdwMe, reason: "resign",
            finalMe: shot.myDistance, finalOp: shot.opponentDistance)))
        let done = race.shot
        #expect(done.screen == .finished)
        let atEnd = try hrPanel(race)
        hrSave(atEnd, "11-finished-board-stands-still")
        race.run(to: 23)
        #expect(race.shot == done, "끝난 뒤 3초에 한 장이 바뀌었다")
        let later = try HRImage(try hrPanel(race))
        let drift = hrDiff(try HRImage(atEnd), later).count
        #expect(drift == 0, "끝난 뒤 3초에 결과 카드 뒤 판 그림 · 시계가 움직였다(갈린 \(drift))")
        race.store.reset()
    }

    /// 다시 켠 판(12-07 결정 G2): 출발 30초가 지나 다시 켠 앱은 다시 켠 자리(서버 거리)에서 멈춘다 — 판정 알약 · 결과 까닭이 '커피가
    /// 떨어졌어요' 대신 '앱을 다시 켜서 이 판은 여기서 멈췄어요'. ★ 기준선: 같은 장에서 '다시 켜서 멈춤'만 끈 그림(커피 글) — 알약 자리
    /// (판 그림 아래)만 갈린다 · 결과 카드는 까닭 줄만 갈린다.
    @Test
    func relaunchStoppedLine() throws {
        let clock = HDSClock()
        let store = hrMake("relaunch-stop", clock: clock)
        let nowMs = clock.wallMs
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: nowMs, startMs: nowMs - 40_000, stake: 5, meSeq: 9, meDist: 120, opDist: 260, opSeq: 30)))
        for _ in 0..<30 { store.catchUpEngine(at: clock.up) }
        let shot = store.snapshot(at: clock.up)
        #expect(shot.stoppedByRelaunch && shot.waitingForResult && shot.myStatus == .outOfCoffee && shot.myDistance == 120)
        hrSave(try hrBitmap(HillDuelPanel(store: store, fixedNow: clock.up, clipsListInsteadOfScroll: true), "panel"),
               "12-relaunch-stopped")
        func stage(_ s: HillDuelSnapshot) throws -> HRImage {
            try HRImage(try hrBitmap(HillDuelStage(store: store, shot: s, now: clock.up)
                .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height), "stage"))
        }
        var coffee = shot
        coffee.stoppedByRelaunch = false
        let pill = hrDiff(try stage(shot), try stage(coffee))
        let size = HillDuelWindowLayout.canvasSize
        #expect(pill.count > 200 && pill.allSatisfy { $0.y > size.height / 2 }, "알약 글이 판 그림 아래에서만 바뀌어야 한다(\(pill.count))")

        // 결과(둘 다 커피 끝 — fuel): 까닭 줄이 같은 글.
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 40_000, stake: 5, meSeq: 10, meDist: 120, opDist: 260,
            meOutMs: nowMs - 500, opOutMs: nowMs - 200, result: "opponent_win", winner: hdwPeer, reason: "fuel",
            finalMe: 120, finalOp: 260)))
        let done = store.snapshot(at: clock.up)
        #expect(done.screen == .finished && done.stoppedByRelaunch && done.myDistance == 120)
        hrSave(try hrBitmap(HillDuelPanel(store: store, fixedNow: clock.up, clipsListInsteadOfScroll: true), "panel"),
               "13-relaunch-stopped-result")
        var coffeeDone = done
        coffeeDone.stoppedByRelaunch = false
        func card(_ s: HillDuelSnapshot) throws -> HRImage {
            try HRImage(try hrBitmap(HillDuelResultCard(store: store, shot: s).frame(width: 460, height: 260), "card"))
        }
        let relaunchCard = try card(done), coffeeCard = try card(coffeeDone)
        let reasonDiff = hrDiff(relaunchCard, coffeeCard)
        // (카드 폭은 까닭 줄 길이를 따라 바뀐다 — 테두리도 옮겨지므로 갈린 자리는 재지 않고 수만 잰다. 글은 13번 그림으로 직접 본다.)
        #expect(reasonDiff.count > 100, "결과 까닭 줄이 다시 켬 글로 안 바뀌었다(\(reasonDiff.count))")
        store.reset()
    }

    /// 없으면(12-07 안드로이드 검토 999383cb — 맥 시험이 이 자리를 안 쟀다): 유령이 판 오른쪽 끝에 걸려 있으면 이름표만 판 안에 가두고
    /// 칩을 그 오른쪽에 붙이면 칩이 판 밖으로 잘린다. 이름표 + 칩 **묶음**을 가둬야 칩이 온전히 선다(`drawGhost` 의 group). 긴 이름으로
    /// 판 가운데와 오른쪽 끝에서 칩이 더한 유령 색(칩 바탕) 픽셀을 견준다 — 끝에서도 가운데만큼 서고, 유령 색은 판 안에서 끝난다.
    /// ★ 기준선: 오른쪽 끝 자리는 정말 판 끝이다 — 가운데에서 잰 묶음 폭의 절반을 유령 자리에 더하면 판 폭을 넘는다.
    @Test
    func ghostNameTagAndChipStayWholeAtTheRightEdge() throws {
        var game = HillGame(seed: hrSeed, mode: .duelStandard)
        game.action()
        for _ in 0..<240 { game.step() }
        let frame = HillFrame(game: game)
        let size = HillDuelWindowLayout.canvasSize
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        func pose(_ sx: CGFloat) -> HillDuelGhost.Pose {
            HillDuelGhost.Pose(x: Double(frame.camX + (sx - CGFloat(HillGame.screenAnchorX)) / frame.ppm), y: Double(frame.cy),
                               angle: 0, status: .running, distance: 300)
        }
        let gold = { (c: (r: Int, g: Int, b: Int)) in hrNear(c, 0xFFC978, tolerance: 40) }
        func boardBitmap(_ sx: CGFloat, _ status: HillGame.DuelStatus?) throws -> NSBitmapImageRep {
            let view = Canvas(rendersAsynchronously: false) { context, size in
                HillDuelDrawing.draw(&context, size: size, game: game, goal: 1_000, ghost: pose(sx), ghostName: "아주긴이름을가진상대",
                                     ghostStale: false, ghostStatus: status, mascot: nil, shownDistance: 0)
            }
            .frame(width: size.width, height: size.height)
            return try hrBitmap(view, "ghost-edge")
        }
        func board(_ sx: CGFloat, _ status: HillGame.DuelStatus?) throws -> HRImage { try HRImage(try boardBitmap(sx, status)) }
        // 이름표 줄(유령 위 1.85 m · 높이 16 논리 px)의 띠 — 판의 다른 금빛(해질녘 · 컵)을 섞지 않는다.
        let tagY = t.origin.y + (frame.sy(frame.cy) - 1.85 * frame.ppm) * t.scale
        let tagBand = CGRect(x: 0, y: tagY - 11 * t.scale, width: size.width, height: 22 * t.scale)
        func goldX(_ img: HRImage) -> (min: Double, max: Double) {
            var lo = Double.infinity, hi = -Double.infinity
            for p in img.pixels(in: tagBand) where gold(img.rgb(p.x, p.y)) {
                lo = min(lo, Double(p.x) / 2)
                hi = max(hi, Double(p.x) / 2)
            }
            return (lo, hi)
        }
        let middle: CGFloat = 170
        let edge = HillDrawing.logicalWidth - 8
        let plainMiddle = try board(middle, nil), plainEdge = try board(edge, nil)
        for status in [HillGame.DuelStatus.finished, .outOfCoffee] {
            let chipMiddle = try board(middle, status), chipEdge = try board(edge, status)
            let gainMiddle = chipMiddle.count(in: chipMiddle.all, gold) - plainMiddle.count(in: plainMiddle.all, gold)
            let gainEdge = chipEdge.count(in: chipEdge.all, gold) - plainEdge.count(in: plainEdge.all, gold)
            // ★ 기준선: 가운데에서 잰 묶음(이름표 + 칩) 폭의 절반을 끝 유령 자리에 더하면 판 폭을 넘는다 — 가두지 않으면 잘리는 자리다.
            let span = goldX(chipMiddle)
            let groupWidth = span.max - span.min
            let edgeX = Double(t.origin.x + edge * t.scale)
            #expect(edgeX + groupWidth / 2 > Double(size.width) + 20,
                    "★ 기준선: 끝 자리가 판 끝이 아니다(유령 \(edgeX) + 묶음 반폭 \(groupWidth / 2) · 판 폭 \(size.width))")
            #expect(gainMiddle > 300, "\(status): 가운데 칩이 안 그려졌다(\(gainMiddle))")
            #expect(Double(gainEdge) > Double(gainMiddle) * 0.8,
                    "\(status): 오른쪽 끝에서 칩이 판 밖으로 잘렸다 — 칩 유령 색 끝 \(gainEdge) · 가운데 \(gainMiddle)")
            #expect(goldX(chipEdge).max < Double(size.width) - 1, "\(status): 유령 색이 판 오른쪽 끝에 닿았다(잘림)")
            if status == .outOfCoffee { hrSave(try boardBitmap(edge, status), "14-ghost-chip-right-edge") }
        }
    }

    // MARK: 12-07 결정 H1 · H2 · H4

    /// 받은 신청 줄(12-07 결정 H1 → 맥 0.4.7 대기창 한 모양 · 인계 §4 ② · §9): 이름 줄 아래에 '5 · 이기면 +5 · 42초' 줄이 선다(루비 그림 +
    /// 숫자 — 옛 카드의 '구름빵님의 신청' / '판돈 5루비 · 이기면 +5 · 42초 남음'은 대기창 열두 창 같은 꼴로 바뀌었다. 창 밖 글 · 폰 글은 코어 그대로).
    /// 판돈 없는 신청은 '판돈 없이 · 42초'(H5). 만료 시각을 모르면 판돈 마디만.
    /// ★ 기준선 둘(같은 줄에서 값 하나씩): 이름만 바꾸면 이름 줄만, 판돈만 0 으로 바꾸면 둘째 줄만 갈린다 — 둘째 줄이 이름 **아래**에 있다.
    @Test
    func incomingCardTitleAboveStakeLine() throws {
        let clock = HDSClock()
        let store = hrMake("incoming-card", clock: clock)
        let nowMs = clock.wallMs
        func row(name: String, stake: Int) -> HillDuelInviteRow {
            HillDuelInviteRow(matchId: "bbbbbbbb-0000-4000-8000-0000000000bb",
                              from: HillDuelPeerRow(id: hdwPeer, displayName: name, character: "fox"),
                              stake: stake, expiresAtMs: nowMs + 41_200, terrainVersion: 2, physicsVersion: 2)
        }
        let paid = HillDuelIncomingRow(store: store, row: row(name: "구름빵", stake: 5), serverNowMs: nowMs)
        let free = HillDuelIncomingRow(store: store, row: row(name: "구름빵", stake: 0), serverNowMs: nowMs)
        let renamed = HillDuelIncomingRow(store: store, row: row(name: "솜사탕", stake: 5), serverNowMs: nowMs)
        #expect(paid.name == "구름빵" && paid.line(serverNowMs: nowMs) == "5 · 42초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(free.line(serverNowMs: nowMs) == "판돈 없이 · 42초", "판돈 없는 신청의 둘째 줄(H5) — \(free.line(serverNowMs: nowMs))")
        #expect(HillDuelPanelText.incomingLine(stake: 3, secondsLeft: nil) == "3", "만료 시각을 모르면 판돈 마디만")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(HillDuelPanelText.incomingLine(stake: 5, secondsLeft: 65) == "5 · 1분 05초", "남은 시간은 공용 글(§9)")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(paid.lockReason == nil, "★ 기준선: 받을 수 있는 신청에 까닭 줄이 섰다")
        func card(_ view: HillDuelIncomingRow) throws -> NSBitmapImageRep {
            try hrBitmap(view.frame(width: DuelLobbyLayout.columnWidth).padding(13).background(DuelLobbyTheme.surface), "incoming-card")
        }
        let paidImage = try card(paid), freeImage = try card(free)
        hrSave(paidImage, "15-incoming-card")
        hrSave(freeImage, "15-incoming-card-free")
        let a = try HRImage(paidImage)
        // 얼굴(왼쪽 13 + 16 + 40pt)은 이름 글자를 따라 바뀌므로 글자 열(얼굴 오른쪽 · 단추 왼쪽)만 본다.
        let textColumn = { (d: (x: Double, y: Double, a: (r: Int, g: Int, b: Int), b: (r: Int, g: Int, b: Int))) in d.x >= 78 && d.x < 260 }
        let titleDiff = hrDiff(a, try HRImage(try card(renamed))).filter(textColumn)
        let stakeDiff = hrDiff(a, try HRImage(freeImage)).filter(textColumn)
        #expect(titleDiff.count > 60 && stakeDiff.count > 60, "★ 기준선: 이름 · 판돈만 바꿨는데 줄이 안 갈렸다(\(titleDiff.count) · \(stakeDiff.count))")
        let titleBottom = titleDiff.map(\.y).max() ?? 0, stakeTop = stakeDiff.map(\.y).min() ?? 0
        #expect(stakeTop > titleBottom, "판돈 줄이 이름 줄 아래에 따로 서지 않는다(이름 바닥 \(titleBottom) · 판돈 줄 꼭대기 \(stakeTop))")
        // 이 앱 판 번호로 못 받는 신청 — [수락] 대신 줄 아래 '앱 업데이트가 필요해요'(옛 카드의 주황 '앱 업데이트 필요' 자리 · §9 같은 글).
        var newer = row(name: "구름빵", stake: 5)
        newer.physicsVersion = HillDuelWire.physicsVersion + 1
        let outdated = HillDuelIncomingRow(store: store, row: newer, serverNowMs: nowMs)
        #expect(outdated.lockReason == DuelLobbyText.updateRequired)
        let outdatedImage = try card(outdated)
        hrSave(outdatedImage, "15-incoming-card-outdated")
        #expect(outdatedImage.pixelsHigh > paidImage.pixelsHigh, "판 번호가 다른 신청에 까닭 줄이 안 섰다")
        store.reset()
    }

    /// 다른 기기 판 겹(12-07 결정 H2 · 아이폰 7cc8be12): 제목 '다른 기기에서 이 판을 하고 있어요'만 — '곧 출발해요' 부제가 없다.
    /// ★ 기준선: 이 기기 판의 준비 기다림 겹(제목 + 부제)은 한 줄 더 높다. 겹은 같은 장에서 겹만 끈 그림과 갈린 픽셀로 잰다.
    @Test
    func otherDeviceWaitingHasNoSubtitle() throws {
        let clock = HDSClock()
        func overlayHeight(_ store: HillDuelStore) throws -> Double {
            let shot = store.snapshot(at: clock.up)
            #expect(shot.screen == .waiting)
            func stage(_ s: HillDuelSnapshot) throws -> HRImage {
                try HRImage(try hrBitmap(HillDuelStage(store: store, shot: s, now: clock.up)
                    .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height), "stage"))
            }
            var plain = shot
            plain.screen = .finished
            let diff = hrDiff(try stage(shot), try stage(plain))
            return (diff.map(\.y).max() ?? 0) - (diff.map(\.y).min() ?? 0)
        }
        let other = hrMake("other-device", clock: clock)
        other.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, stake: 5, meSeq: 9, meDist: 200, opDist: 180, myDevice: "other",
            frames: false)))
        #expect(other.match?.otherDevice == true && other.game == nil)
        hrSave(try hrBitmap(HillDuelPanel(store: other, fixedNow: clock.up, clipsListInsteadOfScroll: true), "panel"),
               "16-other-device-waiting")
        let here = hrMake("this-device", clock: clock)
        here.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: nil, stake: 5, meReady: true, opReady: false, meSeq: 1)))
        let otherHeight = try overlayHeight(other), hereHeight = try overlayHeight(here)
        #expect(otherHeight > 20, "다른 기기 겹이 안 그려졌다(\(otherHeight))")
        #expect(otherHeight + 12 < hereHeight, "다른 기기 겹에 부제 줄이 있다(다른 기기 \(otherHeight) · ★ 기준선 이 기기 \(hereHeight))")
        other.reset()
        here.reset()
    }

    /// 3분 뒤 다시 켠 앱(12-07 결정 H4): 다시 켠 엔진이 따라잡다 커피가 떨어져도 끝 알약은 3분 끝 글 — 같은 장을 '3분 끝 그대로 달리던 판'
    /// (내 상태 달림)으로 그린 알약과 한 픽셀도 안 다르다. 남은 시간 0:00.
    /// ★ 기준선: 같은 장에서 '3분 뒤 다시 켬'만 끄면 커피 글 알약이라 판 그림 아래가 갈린다.
    @Test
    func relaunchAfterTimeUpPill() throws {
        let clock = HDSClock()
        let store = hrMake("relaunch-timeup", clock: clock)
        let nowMs = clock.wallMs
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: nowMs, startMs: nowMs - 181_000, stake: 5, meSeq: 60, meDist: 640, opDist: 700, opSeq: 70)))
        for _ in 0..<30 { store.catchUpEngine(at: clock.up) }
        let shot = store.snapshot(at: clock.up)
        #expect(shot.relaunchedAfterTimeUp && shot.waitingForResult && shot.myStatus == .outOfCoffee && shot.remainingSeconds == 0)
        hrSave(try hrBitmap(HillDuelPanel(store: store, fixedNow: clock.up, clipsListInsteadOfScroll: true), "panel"),
               "17-relaunch-after-time-up")
        func stage(_ s: HillDuelSnapshot) throws -> HRImage {
            try HRImage(try hrBitmap(HillDuelStage(store: store, shot: s, now: clock.up)
                .frame(width: HillDuelWindowLayout.canvasSize.width, height: HillDuelWindowLayout.canvasSize.height), "stage"))
        }
        var timeUp = shot
        timeUp.relaunchedAfterTimeUp = false
        timeUp.myStatus = .running
        var coffee = shot
        coffee.relaunchedAfterTimeUp = false
        let drawn = try stage(shot)
        #expect(hrDiff(drawn, try stage(timeUp)).isEmpty, "3분 뒤 다시 켠 앱의 알약이 3분 끝 알약과 다르다")
        let pill = hrDiff(drawn, try stage(coffee))
        let size = HillDuelWindowLayout.canvasSize
        #expect(pill.count > 200 && pill.allSatisfy { $0.y > size.height / 2 },
                "★ 기준선: '3분 뒤 다시 켬'만 끈 장(커피 글)과 알약 자리가 안 갈렸다(\(pill.count))")
        store.reset()
    }

    // MARK: 12-07 결정 H6 · H7 · H8

    /// 창 밖 받은 신청 글(12-07 결정 H6 — 아이폰 받은 신청 카드 글에 게임 이름): 팝오버 배너 두 줄이 '구름빵님의 1:1 언덕 드라이브 신청' /
    /// '판돈 5루비 · 이기면 +5'(판돈 없으면 '판돈 없이'), 메뉴바 점 사유 '1:1 언덕 드라이브 신청', 말풍선은 배너 첫 줄과 같은 글
    /// (긴 이름이면 점 사유 글). 옛 맥 배너는 '…님이 언덕 드라이브 1:1을 신청했어요' / '1:1 · 판돈 5루비'였다.
    /// ★ 기준선: 판돈만 0 으로 바꾼 배너는 둘째 줄 자리에서만 갈린다(첫 줄 · 단추 줄은 같다) — 그림이 글을 실제로 그린다.
    @Test
    func outsideInviteText() throws {
        func row(name: String?, stake: Int) -> HillDuelInviteRow {
            HillDuelInviteRow(matchId: "bbbbbbbb-0000-4000-8000-0000000000bb",
                              from: HillDuelPeerRow(id: hdwPeer, displayName: name, character: "fox"),
                              stake: stake, expiresAtMs: 1_800_000_041_200, terrainVersion: 2, physicsVersion: 2)
        }
        let paid = HillDuelInviteBanner(room: row(name: "구름빵", stake: 5), onJoin: {}, onDecline: {}, onOpen: {})
        let free = HillDuelInviteBanner(room: row(name: "구름빵", stake: 0), onJoin: {}, onDecline: {}, onOpen: {})
        #expect(paid.title == "구름빵님의 1:1 언덕 드라이브 신청" && paid.subtitle == "판돈 5루비 · 이기면 +5",
                "배너 글: \(paid.title) / \(paid.subtitle)")
        #expect(free.title == "구름빵님의 1:1 언덕 드라이브 신청" && free.subtitle == "판돈 없이", "판돈 없는 배너 둘째 줄: \(free.subtitle)")
        #expect(HillDuelInviteBanner(room: row(name: " ", stake: 3), onJoin: {}, onDecline: {}).title == "사용자님의 1:1 언덕 드라이브 신청")
        #expect(HillDuelNoticeText.dotReason == "1:1 언덕 드라이브 신청" && HillDuelInviteText.dotReason == HillDuelNoticeText.dotReason)
        #expect(HillDuelInviteText.bubbleText(name: "구름빵") == paid.title, "말풍선이 배너 첫 줄과 다르다")
        #expect(HillDuelInviteText.bubbleText(name: String(repeating: "가", count: 40)).hasSuffix(HillDuelNoticeText.dotReason))
        func banner(_ view: HillDuelInviteBanner) throws -> NSBitmapImageRep {
            try hrBitmap(view.frame(width: CheckMenuView.contentColumnWidth).padding(8).background(Color(red: 0.11, green: 0.12, blue: 0.15)),
                         "banner")
        }
        let paidImage = try banner(paid), freeImage = try banner(free)
        hrSave(paidImage, "18-invite-banner")
        hrSave(freeImage, "18-invite-banner-free")
        let height = Double(freeImage.pixelsHigh) / 2 - 16
        #expect(height <= Double(CheckMenuView.hillDuelInviteBannerHeight) + 1, "판돈 없는 배너가 \(height)pt — 높이 예산을 넘는다")
        // 셋째 판(decl-03 #3): 판돈 없는 신청은 둘째 줄('판돈 없이')이 통째로 빠져 한 줄 낮다 — 두 띠의 높이 차가 예산 차(92 − 86)와 같다.
        #expect(abs(Double(paidImage.pixelsHigh - freeImage.pixelsHigh) / 2
                    - Double(CheckMenuView.gomokuInviteBannerHeight - CheckMenuView.inviteBannerOneLineHeight)) <= 1,
                "판돈 없는 띠가 한 줄 낮아지지 않았다")
    }

    /// 보낸 신청 줄(12-07 결정 H7 → 맥 0.4.7 대기창 한 모양 · 인계 §4 ③ · §9): 이름 줄 아래에 '5 · 답을 기다려요 · 51초'
    /// (판돈 없으면 '판돈 없이 · 답을 기다려요 · 51초') · [취소]. 옛 줄은 '받는사람님의 대답을 기다려요' / '판돈 5루비 · 이기면 +5 · 51초 남음'.
    /// ★ 기준선 둘(같은 줄에서 값 하나씩): 이름만 바꾸면 이름 줄만, 판돈만 0 으로 바꾸면 둘째 줄만 갈린다 — 둘째 줄이 이름 **아래**에 있다.
    @Test
    func outgoingRowStakeLine() throws {
        let clock = HDSClock()
        let store = hrMake("outgoing-row", clock: clock)
        let nowMs = clock.wallMs
        func row(name: String, stake: Int) -> HillDuelInviteRow {
            HillDuelInviteRow(matchId: "cccccccc-0000-4000-8000-0000000000cc",
                              to: HillDuelPeerRow(id: hdwPeer, displayName: name, character: "aing"),
                              stake: stake, expiresAtMs: nowMs + 50_200, terrainVersion: 2, physicsVersion: 2)
        }
        let paid = HillDuelOutgoingRow(store: store, row: row(name: "받는사람", stake: 5), serverNowMs: nowMs)
        let free = HillDuelOutgoingRow(store: store, row: row(name: "받는사람", stake: 0), serverNowMs: nowMs)
        let renamed = HillDuelOutgoingRow(store: store, row: row(name: "솜사탕", stake: 5), serverNowMs: nowMs)
        #expect(paid.name == "받는사람" && paid.line(serverNowMs: nowMs) == "5 · 답을 기다려요 · 51초",
                "보낸 신청 줄: \(paid.line(serverNowMs: nowMs))")
        #expect(free.line(serverNowMs: nowMs) == "판돈 없이 · 답을 기다려요 · 51초", "판돈 없는 보낸 신청 줄: \(free.line(serverNowMs: nowMs))")
        #expect(HillDuelPanelText.outgoingLine(stake: 3, secondsLeft: nil) == "3 · 답을 기다려요", "만료 시각을 모르면 남은 초 마디를 뺀다")
        func line(_ view: HillDuelOutgoingRow) throws -> NSBitmapImageRep {
            try hrBitmap(view.frame(width: DuelLobbyLayout.columnWidth).padding(13).background(DuelLobbyTheme.surface), "outgoing-row")
        }
        let a = try HRImage(try line(paid))
        let textColumn = { (d: (x: Double, y: Double, a: (r: Int, g: Int, b: Int), b: (r: Int, g: Int, b: Int))) in d.x >= 78 && d.x < 300 }
        let titleDiff = hrDiff(a, try HRImage(try line(renamed))).filter(textColumn)
        let stakeDiff = hrDiff(a, try HRImage(try line(free))).filter(textColumn)
        #expect(titleDiff.count > 60 && stakeDiff.count > 60, "★ 기준선: 이름 · 판돈만 바꿨는데 줄이 안 갈렸다(\(titleDiff.count) · \(stakeDiff.count))")
        let titleBottom = titleDiff.map(\.y).max() ?? 0, stakeTop = stakeDiff.map(\.y).min() ?? 0
        #expect(stakeTop > titleBottom, "판돈 줄이 이름 줄 아래에 따로 서지 않는다(이름 바닥 \(titleBottom) · 판돈 줄 꼭대기 \(stakeTop))")
        // 로비 그림(보낸 신청 카드가 선 로비) — 사람 눈 확인용.
        store.doorOpen = true
        store.lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(
            nowMs: nowMs, outgoing: (id: "cccccccc-0000-4000-8000-0000000000cc", to: hdwPeer, expires: nowMs + 50_200)))
        #expect(store.outgoing != nil)
        hrSave(try hrBitmap(HillDuelPanel(store: store, clipsListInsteadOfScroll: true), "lobby-outgoing"), "19-outgoing-lobby")
        store.reset()
    }

    /// 다른 기기가 두는 판을 지켜보는 창(12-07 결정 H8 · 아이폰처럼): 오른쪽 열 맨 아래 [기권]이 없다. 붉은 글자 · 테두리를 열 아래 45pt 에서 센다.
    /// ★ 기준선: 같은 판을 이 기기가 두면 같은 자리에 [기권]이 붉게 선다.
    @Test
    func otherDeviceHasNoResign() throws {
        let clock = HDSClock()
        func column(device: String) throws -> HRImage {
            let store = hrMake("resign-\(device)", clock: clock)
            defer { store.reset() }
            store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
                nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, stake: 5, meSeq: 9, meDist: 200, opDist: 180, myDevice: device,
                frames: false)))
            #expect(store.match?.otherDevice == (device == "other"))
            let shot = store.snapshot(at: clock.up)
            #expect(!shot.waitingForResult && shot.screen != .finished)
            return try HRImage(try hrBitmap(HillDuelSideColumn(store: store, shot: shot, onResign: {})
                .frame(width: HillDuelWindowLayout.sideWidth, height: HillDuelWindowLayout.canvasSize.height)
                .background(HillDuelPalette.window), "side-\(device)"))
        }
        let other = try column(device: "other"), here = try column(device: "this")
        let bottom = CGRect(x: 0, y: HillDuelWindowLayout.canvasSize.height - 45, width: HillDuelWindowLayout.sideWidth, height: 45)
        let reddish = { (c: (r: Int, g: Int, b: Int)) in c.r > 150 && c.r - c.g > 60 && c.r - c.b > 60 }
        let redOther = other.count(in: bottom, reddish), redHere = here.count(in: bottom, reddish)
        #expect(redHere > 150, "★ 기준선: 이 기기 판에 [기권]이 안 그려졌다(\(redHere))")
        #expect(redOther < 5, "다른 기기 판을 지켜보는 창에 [기권]이 섰다(\(redOther))")
    }

    // MARK: - 아이폰 글 맞춤(⑪ 판 시작 말풍선 · ⑩ 기권 확인 카드 · 로비 불러오는 중)

    /// ⑪ 판 시작 말풍선의 마지막 접기가 아이폰 게임 이름 차례('1:1 언덕 드라이브 출발!' — 코어 title + go)다. 옛 '언덕 드라이브 1:1 출발!'이면 빨갛다.
    /// ★ 기준선: 짧은 이름은 접지 않고 '구름빵님과 언덕 드라이브가 시작돼요'.
    @Test
    func startBubbleFallbackMatchesPhone() {
        #expect(HillDuelInviteText.startBubbleText(name: "구름빵") == HillDuelNoticeText.matchStarted("구름빵"),
                "★ 기준선: 짧은 이름의 판 시작 말풍선이 접혔다")
        #expect(HillDuelInviteText.startFallback == "1:1 언덕 드라이브 출발!", "판 시작 말풍선 접기 글: \(HillDuelInviteText.startFallback)")
        let long = HillDuelInviteText.startBubbleText(name: String(repeating: "가", count: 60))
        #expect(long == HillDuelInviteText.startFallback || long.hasSuffix("님과 언덕 드라이브가 시작돼요"), "긴 이름 말풍선: \(long)")
    }

    /// ⑩ [기권] 확인 카드 글은 아이폰 판 화면과 글자까지 같다 — '기권하면 이 판은 지고 판돈 5루비를 잃어요'(판돈 없으면 '기권하면 이 판은 져요') ·
    /// [기권하기] [계속하기]. ★ 기준선: 판돈 있는 판의 제목에는 판돈이 든다.
    @Test
    func resignConfirmTextMatchesPhone() {
        let paid = HillDuelResignConfirmCard(stake: 5, onConfirm: {}, onCancel: {})
        #expect(paid.title == "기권하면 이 판은 지고 판돈 5루비를 잃어요", "★ 기준선: 판돈 있는 확인 제목: \(paid.title)")
        #expect(HillDuelResignConfirmCard(stake: 0, onConfirm: {}, onCancel: {}).title == "기권하면 이 판은 져요")
        #expect(HillDuelResignConfirmCard(stake: nil, onConfirm: {}, onCancel: {}).title == "기권하면 이 판은 져요")
        #expect(HillDuelPanelText.confirmResign == "기권하기" && HillDuelPanelText.keepPlaying == "계속하기")
    }

    /// ⑩ 오른쪽 열 [기권]은 바로 기권하지 않고 확인 카드만 연다(스토어에 기권 요청이 안 간다). 카드는 살아 있는 이 기기 판에서만 —
    /// 끝난 판 · 결과 기다림 · 다른 기기 판이면 숨는다. ★ 기준선: 띄운 확인 · 이 기기 판 · 살아 있는 판이면 카드가 선다.
    @Test
    func resignGoesThroughConfirmCard() throws {
        let clock = HDSClock()
        let store = hrMake("resign-confirm-flow", clock: clock)
        defer { store.reset() }
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, stake: 5, meSeq: 9, meDist: 200, opDist: 180, frames: false)))
        let match = try #require(store.match)
        let shot = store.snapshot(at: clock.up)
        var asked = 0
        HillDuelSideColumn(store: store, shot: shot, onResign: { asked += 1 }).resignTapped()
        #expect(asked == 1, "[기권]이 확인 카드를 열지 않았다")
        #expect(!store.isWorking && store.match?.isFinished == false, "[기권]이 확인 없이 기권 요청을 보냈다")
        #expect(HillDuelMatchView.showsResignConfirm(requested: true, match: match, shot: shot), "★ 기준선: 살아 있는 이 기기 판에 확인 카드가 안 선다")
        #expect(!HillDuelMatchView.showsResignConfirm(requested: false, match: match, shot: shot))
        var other = match; other.otherDevice = true
        #expect(!HillDuelMatchView.showsResignConfirm(requested: true, match: other, shot: shot), "다른 기기 판에 기권 확인이 섰다")
        var ended = match; ended.isFinished = true
        #expect(!HillDuelMatchView.showsResignConfirm(requested: true, match: ended, shot: shot), "끝난 판에 기권 확인이 섰다")
        var waiting = shot; waiting.waitingForResult = true
        #expect(!HillDuelMatchView.showsResignConfirm(requested: true, match: match, shot: waiting), "결과를 기다리는 판에 기권 확인이 섰다")
        var finishedShot = shot; finishedShot.screen = .finished
        #expect(!HillDuelMatchView.showsResignConfirm(requested: true, match: match, shot: finishedShot))
    }

    /// ⑩ 렌더: 확인을 띄운 판 화면 가운데에 카드([기권하기] 붉은 단추)가 서고, 다른 기기 판에는 띄워도 안 선다. 판돈 없는 카드 제목은
    /// '기권하면 이 판은 져요'라 판돈 카드 제목 줄의 70% 아래 잉크다. ★ 기준선: 확인을 안 띄운 같은 판 가운데에는 붉은 단추가 없다.
    @Test
    func resignConfirmCardRender() throws {
        let clock = HDSClock()
        func screen(_ label: String, stake: Int, device: String, confirming: Bool) throws -> NSBitmapImageRep {
            let store = hrMake("resign-card-\(label)", clock: clock)
            defer { store.reset() }
            store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
                nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, stake: stake, meSeq: 9, meDist: 200, opDist: 180, myDevice: device,
                frames: false)))
            return try hrBitmap(HillDuelMatchView(store: store, now: clock.up, confirmingResign: confirming)
                .padding(HillDuelWindowLayout.padding)
                .frame(width: HillDuelWindowLayout.contentSize.width, height: HillDuelWindowLayout.contentSize.height)
                .background(HillDuelPalette.window).foregroundStyle(Color.white), "match-\(label)")
        }
        let onRep = try screen("on", stake: 5, device: "this", confirming: true)
        let freeRep = try screen("free", stake: 0, device: "this", confirming: true)
        hrSave(onRep, "20-resign-confirm")
        hrSave(freeRep, "20-resign-confirm-free")
        let on = try HRImage(onRep), off = try HRImage(try screen("off", stake: 5, device: "this", confirming: false))
        let other = try HRImage(try screen("other", stake: 5, device: "other", confirming: true))
        // [기권하기] 단추 자리 — 카드(가로 340 · 창 가운데)의 왼쪽 단추(카드 안쪽 여백 24 · 두 단추 사이 10 · 높이 33, 제목 아래).
        // 가운데 넓은 칸(300×140)으로 세면 오른쪽 열 상대 여우 얼굴(주황)이 붉게 세어져 안 띄운 판도 1,139 였다 — 단추 자리만 센다.
        let confirmButton = CGRect(x: on.all.midX - 146, y: on.all.midY - 2, width: 141, height: 38)
        // [기권하기] 붉은색(FF7375 — 초록 · 파랑이 거의 같다). 같은 자리 판 그림의 커피 칩 컵 띠(168,104,60 · 안 띄운 판 65점)는 빼고 센다.
        let warningRed = { (c: (r: Int, g: Int, b: Int)) in c.r > 150 && c.r - c.g > 60 && abs(c.g - c.b) <= 20 }
        let redOn = on.count(in: confirmButton, warningRed), redOff = off.count(in: confirmButton, warningRed)
        let redOther = other.count(in: confirmButton, warningRed)
        // 12-08 실측: 띄움 1,955 · 안 띄움 0 · 다른 기기 0.
        #expect(redOff < 60, "★ 기준선: 확인을 안 띄운 판 [기권하기] 자리에 붉은 단추가 있다(\(redOff))")
        #expect(redOn > 1_000, "확인을 띄운 판 가운데에 [기권하기] 카드가 없다(\(redOn) / 안 띄움 \(redOff))")
        #expect(redOther < 60, "다른 기기 판에 기권 확인 카드가 섰다(\(redOther))")
        // 카드 제목 줄 잉크(밝은 글자) — 두 카드만 그려 견준다(판돈 칩이 있는 머리줄은 빼고).
        func card(_ stake: Int) throws -> HRImage {
            try HRImage(try hrBitmap(HillDuelResignConfirmCard(stake: stake, onConfirm: {}, onCancel: {})
                .padding(8).background(HillDuelPalette.window).foregroundStyle(Color.white), "card-\(stake)"))
        }
        let paidCard = try card(5), freeCard = try card(0)
        let titleBand = CGRect(x: 0, y: 8, width: paidCard.all.width, height: 44)
        let light = { (c: (r: Int, g: Int, b: Int)) in min(c.r, c.g, c.b) > 150 }
        let inkPaid = paidCard.count(in: titleBand, light), inkFree = freeCard.count(in: titleBand, light)
        // 12-08 실측: 판돈 5 제목 5,007 · 판돈 없음 2,449(0.49).
        #expect(inkFree > 1_200 && Double(inkFree) < Double(inkPaid) * 0.7, "판돈 없는 확인 제목이 짧은 한 줄이 아니다 — 잉크 \(inkFree) / \(inkPaid)")
    }

    /// 로비 '상대 고르기' 칸(옛 '신청할 사람')이 빌 때: 로비를 아직 못 받았으면 '상대 목록을 불러오고 있어요'(아이폰과 같은 글), 못 받아
    /// 실패했으면 '연결을 확인해 주세요', 받은 로비에 사람이 없을 때만 '지금 신청할 수 있는 사람이 없어요'. ★ 기준선: 사람이 있는 로비는 목록이 선다.
    @Test
    func lobbyEmptyPeopleText() throws {
        let clock = HDSClock()
        let store = hrMake("lobby-empty", clock: clock)
        defer { store.reset() }
        func empty() -> String { HillDuelOpponentList.emptyText(store) }
        #expect(store.lobby == nil && empty() == "상대 목록을 불러오고 있어요", "로비 받기 전: \(empty())")
        hrSave(try hrBitmap(HillDuelPanel(store: store, clipsListInsteadOfScroll: true), "lobby-loading"), "22-lobby-loading")
        store.lobbyLoadFailed = true
        #expect(empty() == HillDuelNoticeText.checkConnection)
        store.lobbyLoadFailed = false
        store.lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(nowMs: clock.wallMs, users: false))
        #expect(store.visibleUsers.isEmpty && empty() == HillDuelNoticeText.noPeople, "받은 로비에 사람 없음: \(empty())")
        store.lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(nowMs: clock.wallMs, users: true))
        #expect(!store.visibleUsers.isEmpty, "★ 기준선: 사람이 있는 로비에 목록이 안 선다")
    }
}
