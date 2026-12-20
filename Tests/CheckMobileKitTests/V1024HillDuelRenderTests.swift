import AppKit
@testable import CheckCore
import CheckMobileShared
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 언덕 드라이브 1:1 — 폰 **렌더**(신청 · 대기방 · 3-2-1 · 달리는 중 유령 · 넘어짐 · 결승 · 결과 · 유령 끊김) × 다크 · 라이트.
// 판은 진짜 코어 스토어로 세운다(스텁 host · 네트워크 없음 · 시험이 쥔 시계 · 같은 씨앗의 상대 엔진이 보낸 프레임). 판 화면 몸통은
// 폰 판 화면과 **같은 함수**(`GamesHillDuelMatchModel.make` → `GamesHillDuelMatchBody`)로 그린다. 픽셀 단언은 값 하나만 바꾼 기준선과
// 맞대어 그 겹(글자 · 유령 · 단추)이 실제로 그 자리에 그려졌는지 잰다. PNG 는 `CHECK_SNAPSHOT_DIR`/hill/render-ios-duel 에 남긴다.
// ⚠️ macOS ImageRenderer 는 글자 스타일(.callout · .footnote)을 맥 크기로 잡는다 — 폰보다 글자가 조금 작게 나온다(배치 · 색 · 겹은 같다).

private let hdrSeed: UInt64 = 20_261_206
private let hdrPhoneWidth: CGFloat = 390
private let hdrBodyWidth: CGFloat = hdrPhoneWidth - 32
private let hdrStageSize = CGSize(width: hdrBodyWidth, height: hdrBodyWidth * MiniGameCanvas.logicalHeight / MiniGameCanvas.logicalWidth)

private struct HDRError: Error { let what: String }

/// 상대 엔진(같은 씨앗 · 같은 규칙). `gasAfter` 초 뒤부터 가속을 밟는다.
private struct HDROpponent {
    var game: HillGame
    let gasAfterTicks: Int
    var seq = 0

    init(gasAfter seconds: Double, course: HillGame.Course = .classic) {
        game = HillGame(seed: hdrSeed, mode: .duelStandard, course: course)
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
private final class HDRRace {
    let clock = HDPClock()
    let store: HillDuelStore
    let host: String
    let start: Double
    let myGasAfter: Double?
    var opponent: HDROpponent
    /// 상대 프레임을 먹이는가 — 시험이 중간에 끈다(상대 앱이 끝난 뒤 1초 보내고 멎는 자리).
    var feedsFrames = true
    private(set) var at: Double

    init(_ label: String, myGasAfter: Double?, opponentGasAfter: Double, opponentReady: Bool = true,
         course: HillGame.Course = .classic) throws {
        let (store, server, _) = hdpMake("render-\(label)", clock: clock)
        store.course = course
        self.store = store
        host = server.host
        let nowMs = clock.wallMs
        let state = try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: nowMs, startMs: opponentReady ? nowMs + 3_000 : nil, stake: 5, opReady: opponentReady, frames: false))
        start = clock.up + 3
        at = -3
        self.myGasAfter = myGasAfter
        opponent = HDROpponent(gasAfter: opponentGasAfter, course: course)
        store.applyState(state)
        if myGasAfter == 0 { store.pedal(gas: true, down: true) }   // 3-2-1 동안 밟아 둔다(출발과 함께 간다)
    }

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
        for _ in 0..<4 { store.catchUpEngine(at: clock.up) }
        store.advanceGhost(at: clock.up)
    }

    var model: GamesHillDuelMatchModel { GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing") }

    func finish() {
        store.reset()
        MobileStubURLProtocol.unregister(host: host)
    }
}

/// 넘어짐이 처음 나는 시각(초) — 같은 씨앗 · 출발부터 가속.
private func hdrFirstCrashSeconds() -> Double? {
    var game = HillGame(seed: hdrSeed, mode: .duelStandard)
    game.setControls(gas: true, brake: false)
    game.action()
    while game.phase == .running, game.tick < 180 * HillGame.stepsPerSecond {
        game.step()
        if game.respawnTicksLeft > 0 { return Double(game.tick) / Double(HillGame.stepsPerSecond) }
    }
    return nil
}

// MARK: - 그리기 · 픽셀

enum HDRScheme: String, CaseIterable, Sendable {
    case dark, light
    var scheme: ColorScheme { self == .dark ? .dark : .light }
    var background: Color { GamesHillDuelPalette.color(MobileThemePalette.background, scheme) }
}

/// 굳은 장(첫 두 장은 다른 경로로 구워진다 — 연속 두 장이 같을 때까지, 최소 3장 · 최대 6장).
@MainActor
private func hdrBitmap(_ view: some View, _ what: String) throws -> NSBitmapImageRep {
    var last: Data?
    var image: NSImage?
    var passes = 0
    while passes < 6 {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let next = renderer.nsImage else { break }
        passes += 1
        let bytes = next.tiffRepresentation
        image = next
        if passes >= 3, bytes == last { break }
        last = bytes
    }
    guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { throw HDRError(what: what) }
    return rep
}

private func hdrSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    let base = ProcessInfo.processInfo.environment["CHECK_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots", isDirectory: true)
    let dir = base.appendingPathComponent("hill/render-ios-duel", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// 폰 한 화면 폭(390pt)의 판 몸통 — 폰 판 화면과 같은 부품 · 같은 여백.
@MainActor
private func hdrPanel(_ model: GamesHillDuelMatchModel, _ mode: HDRScheme) -> some View {
    GamesHillDuelMatchBody(model: model, width: hdrBodyWidth, onPedal: { _, _ in }, onRelease: {}, onBack: {})
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(width: hdrPhoneWidth)
        .background(mode.background)
        .environment(\.colorScheme, mode.scheme)
}

/// 판 그림 칸 하나(한 장의 값 · 겹을 바꿔 기준선을 만든다).
@MainActor
private func hdrStage(_ model: GamesHillDuelMatchModel, overlay: GamesHillDuelOverlay? = nil,
                      _ edit: (inout HillDuelSnapshot) -> Void = { _ in }) throws -> HDRImage {
    var shot = model.shot
    edit(&shot)
    let view = GamesHillDuelStage(game: model.game, shot: shot, ghost: model.ghost, opponentName: model.opponentName,
                                  overlay: overlay ?? GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false))
        .frame(width: hdrStageSize.width, height: hdrStageSize.height)
        .environment(\.colorScheme, .dark)
    return try HDRImage(try hdrBitmap(view, "stage"))
}

/// sRGB 8비트 픽셀 읽기(좌표는 **pt** — 2배 그림이라 픽셀은 ×2).
private struct HDRImage {
    let width: Int
    let height: Int
    private let bytes: [UInt8]
    private let bytesPerRow: Int
    private let samples: Int
    private let offset: Int

    init(_ rep: NSBitmapImageRep) throws {
        let srgb = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
        guard srgb.bitsPerSample == 8, !srgb.isPlanar, srgb.samplesPerPixel >= 3, let data = srgb.bitmapData else {
            throw HDRError(what: "pixel format")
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

    func count(in rect: CGRect? = nil, _ test: ((r: Int, g: Int, b: Int)) -> Bool) -> Int {
        let r = rect ?? CGRect(x: 0, y: 0, width: CGFloat(width) / 2, height: CGFloat(height) / 2)
        let x0 = max(0, Int(r.minX * 2)), x1 = min(width, Int(r.maxX * 2))
        let y0 = max(0, Int(r.minY * 2)), y1 = min(height, Int(r.maxY * 2))
        guard x0 < x1, y0 < y1 else { return 0 }
        var n = 0
        for y in y0..<y1 { for x in x0..<x1 where test(rgb(x, y)) { n += 1 } }
        return n
    }
}

private typealias HDRDiffPixel = (x: Double, y: Double, a: (r: Int, g: Int, b: Int), b: (r: Int, g: Int, b: Int))

/// 두 그림에서 갈린 픽셀(채널 합 차 > 24) — pt 좌표와 두 그림의 색.
private func hdrDiff(_ a: HDRImage, _ b: HDRImage) -> [HDRDiffPixel] {
    guard a.width == b.width, a.height == b.height else { return [] }
    var out: [HDRDiffPixel] = []
    for y in 0..<a.height {
        for x in 0..<a.width {
            let ca = a.rgb(x, y), cb = b.rgb(x, y)
            if abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b) > 24 { out.append((Double(x) / 2, Double(y) / 2, ca, cb)) }
        }
    }
    return out
}

private func hdrNear(_ c: (r: Int, g: Int, b: Int), _ hex: Int, tolerance: Int) -> Bool {
    abs(c.r - (hex >> 16 & 0xFF)) <= tolerance && abs(c.g - (hex >> 8 & 0xFF)) <= tolerance && abs(c.b - (hex & 0xFF)) <= tolerance
}

private func hdrHex(_ pair: MobileThemePalette.Pair, _ mode: HDRScheme) -> Int {
    let rgb = mode == .dark ? pair.dark : pair.light
    return Int((rgb.r * 255).rounded()) << 16 | Int((rgb.g * 255).rounded()) << 8 | Int((rgb.b * 255).rounded())
}

/// 신청 카드의 사진 자리(앱은 `PersonAvatar` — 프로필 사진 · 얼굴 규칙: 목록은 사진). 렌더에선 같은 크기의 둥근 자리.
private struct HDRAvatar: View {
    let letter: String
    var body: some View {
        Circle().fill(Color(.sRGB, red: 0.55, green: 0.62, blue: 0.72, opacity: 1))
            .overlay(Text(letter).font(.system(size: 17, weight: .bold)).foregroundStyle(.white))
            .frame(width: 44, height: 44)
    }
}

// MARK: - 시험

@MainActor
@Suite("언덕 1:1 폰 렌더 — 신청 · 대기방 · 3-2-1 · 유령 · 넘어짐 · 결승 · 결과(다크 · 라이트)", .serialized)
struct V1024HillDuelRenderTests {
    /// 신청: 받은 신청 카드(사진 · 판돈 · 남은 시간 · [거절][수락]) + 보낸 신청 줄([취소]). ★ 기준선: 수락을 못 하는 카드(잔액 부족)는
    /// 같은 자리의 파란 채움이 사라진다.
    @Test("신청 카드 · 보낸 신청 줄 — 수락 단추만 파란 채움(기준선: 수락 못 하면 회색)", arguments: HDRScheme.allCases)
    func invite(mode: HDRScheme) throws {
        let now = 1_800_000_000_000.0
        let lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
            nowMs: now, incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdpPeer, name: "구름빵", expires: now + 42_000)],
            outgoing: (id: "cccccccc-0000-4000-8000-0000000000cc", to: "00000000-0000-4000-8000-000000000003", expires: now + 51_000)))
        let incoming = try #require(lobby.me?.incoming?.first)
        let outgoing = try #require(lobby.me?.outgoing)
        func view(canAccept: Bool) -> some View {
            VStack(spacing: 12) {
                GamesHillDuelInviteCard(row: incoming, serverNowMs: now, canAccept: canAccept, isWorking: false,
                                        avatar: HDRAvatar(letter: "구"), onAccept: {}, onDecline: {})
                GamesHillDuelOutgoingRow(row: outgoing, serverNowMs: now, isWorking: false, avatar: HDRAvatar(letter: "초"), onCancel: {})
            }
            .padding(16)
            .frame(width: hdrPhoneWidth)
            .background(mode.background)
            .environment(\.colorScheme, mode.scheme)
        }
        let on = try hdrBitmap(view(canAccept: true), "invite")
        hdrSave(on, "01-invite-\(mode.rawValue)")
        let off = try hdrBitmap(view(canAccept: false), "invite-baseline")
        let accent = hdrHex(MobileThemePalette.accentFill, mode)
        let a = try HDRImage(on), b = try HDRImage(off)
        let blueOn = a.count { hdrNear($0, accent, tolerance: 10) }, blueOff = b.count { hdrNear($0, accent, tolerance: 10) }
        #expect(blueOn > 2_000 && blueOff < 50, "수락 단추 파란 채움 — 켬 \(blueOn) · 끔 \(blueOff)")
        // 카드 바탕은 화면 모드의 surface(라이트 흰 · 다크 #2B2E3D) — 반대 모드 색은 거의 없다.
        let surface = hdrHex(MobileThemePalette.surface, mode)
        let other = hdrHex(MobileThemePalette.surface, mode == .dark ? .light : .dark)
        #expect(a.count { hdrNear($0, surface, tolerance: 3) } > 20_000)
        #expect(a.count { hdrNear($0, other, tolerance: 3) } < 2_000, "다른 모드의 카드 바탕색이 섞였다")
    }

    /// 대기방(준비 기다림): 상대가 아직 화면을 안 열었다 — 판 그림 가운데 '상대를 기다려요' 겹 · 페달은 흐리게(아직 안 듣는다).
    @Test("대기방: 가운데 기다림 겹 · 페달은 흐리다(기준선: 3-2-1 은 페달을 듣는다)", arguments: HDRScheme.allCases)
    func waitingRoom(mode: HDRScheme) throws {
        let race = try HDRRace("waiting-\(mode.rawValue)", myGasAfter: nil, opponentGasAfter: 0, opponentReady: false)
        defer { race.finish() }
        let model = race.model
        #expect(model.shot.screen == .waiting && !model.acceptsPedals)
        guard case .waiting(let title, _) = model.overlay else { Issue.record("기다림 겹이 아니다: \(model.overlay)"); return }
        #expect(title == HillDuelNoticeText.waitingReady)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "waiting"), "02-waiting-room-\(mode.rawValue)")
        let stage = try hdrStage(model)
        let plain = try hdrStage(model, overlay: GamesHillDuelOverlay.none)
        let diff = hdrDiff(stage, plain)
        let rise = hdrStageSize.height * GamesHillDuelStage.overlayRise
        let upper = diff.filter { abs($0.x - hdrStageSize.width / 2) < 160 && abs($0.y - rise) < 60 }
        #expect(diff.count > 1_000 && Double(upper.count) >= Double(diff.count) * 0.95, "기다림 겹이 위쪽에 없다(\(upper.count)/\(diff.count))")
        // ★ 기준선: 출발선의 차 · 아잉이 얼굴 자리(그림 높이 50~70%)는 비웠다(가운데에 세우면 이 줄이 빨갛다).
        let carBand = diff.filter { $0.y > hdrStageSize.height * 0.5 && $0.y < hdrStageSize.height * 0.7 }
        #expect(Double(carBand.count) <= Double(diff.count) * 0.02, "기다림 카드가 출발선의 차를 덮는다(\(carBand.count)/\(diff.count))")
        #expect(diff.filter { $0.a.r > 225 && $0.a.g > 225 && $0.a.b > 225 }.count > 150, "기다림 글자가 흰색이 아니다")
        // 페달: 같은 판이 3-2-1 로 넘어가면(듣는다) 페달 줄이 밝아진다.
        var counting = model
        counting.acceptsPedals = true
        let dim = try HDRImage(try hdrBitmap(hdrPanel(model, mode), "dim"))
        let lit = try HDRImage(try hdrBitmap(hdrPanel(counting, mode), "lit"))
        #expect(dim.height == lit.height)
        let pedalBand = CGRect(x: 0, y: CGFloat(dim.height) / 2 - 12 - GamesHillPedalRow.height, width: hdrPhoneWidth,
                               height: GamesHillPedalRow.height)
        let changed = hdrDiff(dim, lit).filter { pedalBand.contains(CGPoint(x: $0.x, y: $0.y)) }
        #expect(changed.count > 2_000, "흐린 페달과 듣는 페달이 같다(갈린 픽셀 \(changed.count))")
    }

    /// 3-2-1: 시작 2.4초 전 — 스토어가 카운트다운을 고르고, 판 그림 위쪽(출발선의 차 위)에 흰 숫자가 선다.
    @Test("3-2-1: 흰 숫자가 출발선의 차 위에 선다(기준선: 겹만 끈 같은 장)", arguments: HDRScheme.allCases)
    func countdown(mode: HDRScheme) throws {
        let race = try HDRRace("countdown-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0)
        defer { race.finish() }
        race.run(to: -2.4)
        let model = race.model
        #expect(model.shot.screen == .countdown && model.overlay == .countdown("3") && model.acceptsPedals && model.gasHeld)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "countdown"), "03-countdown-\(mode.rawValue)")
        let diff = hdrDiff(try hdrStage(model), try hdrStage(model, overlay: GamesHillDuelOverlay.none))
        let band = CGRect(x: hdrStageSize.width / 2 - 70, y: hdrStageSize.height * 0.30 - 55, width: 140, height: 110)
        let inBand = diff.filter { band.contains(CGPoint(x: $0.x, y: $0.y)) }
        #expect(inBand.filter { $0.a.r > 225 && $0.a.g > 225 && $0.a.b > 225 }.count > 400, "위쪽 흰 숫자가 없다")
        #expect(Double(inBand.count) >= Double(diff.count) * 0.9, "숫자가 위쪽이 아닌 곳에 그려졌다(\(inBand.count)/\(diff.count))")
    }

    /// 달리는 중: 상대 프레임이 오면 유령(#FFC978 · 0.38)이 그 자리에 그려진다 · 1초 넘게 끊기면 흐려지고(0.2) '연결 확인 중'.
    /// 12-18 묘기 코스 1:1(디자인 확인 장): 앱의 1:1 은 묘기 코스다. 둘 다 가속 — 조각이 화면에 선 첫 때를 찍는다.
    @Test("묘기 코스 1:1: 조각이 판에 선 장(어두운 · 밝은 — 같은 장면)", arguments: HDRScheme.allCases)
    func stuntCourseRace(mode: HDRScheme) throws {
        let race = try HDRRace("stunt-\(mode.rawValue)", myGasAfter: 0.3, opponentGasAfter: 0, course: HillCourse.current)
        defer { race.finish() }
        var found = false
        var t = 1.0
        while t <= 30 {
            race.run(to: t)
            if let game = race.store.game, let course = game.terrain.stunt, game.phase == .running, race.model.shot.respawnSeconds == nil {
                let frame = GamesHillFrame(game: game)
                found = course.zones.contains { z in
                    let feature: Int? = switch z.piece {
                    case .kicker, .pit: z.lipN
                    case .bridge: z.anchorN
                    case .loop: z.entryN
                    default: nil
                    }
                    guard let feature else { return false }
                    let x = frame.sx(CGFloat(feature) * 0.5)
                    return x > 190 && x < GamesHillDrawing.logicalWidth - 40
                }
                if found { break }
            }
            t += 0.2
        }
        #expect(found, "30초 안에 점프대 · 웅덩이 · 다리 · 고리가 화면에 서는 때를 못 찾았다")
        #expect(race.store.game?.course == .stunt)
        let bitmap = try hdrBitmap(hdrScreen(race.model, width: 390, height: 844, mode: mode) { EmptyView() }, "stunt")
        hdrSave(bitmap, "stunt-race-\(mode.rawValue)")
        if let dir = ProcessInfo.processInfo.environment["CHECK_HILL_STUNT_RENDER_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("iphone-\(mode.rawValue)-duel-race.png"))
        }
    }

    @Test("달리는 중 유령: 유령 자리 · 따뜻한 색 · 끊기면 흐리게 + '연결 확인 중'(기준선: 유령 뺀 같은 장)", arguments: HDRScheme.allCases)
    func runningWithGhost(mode: HDRScheme) throws {
        let crash = try #require(hdrFirstCrashSeconds(), "같은 씨앗 · 가속만으로 3분 안에 안 넘어진다")
        let at = min(12, crash - 1.5)
        var chosen: HDRRace?
        for delay in [0.6, 0.45, 0.3, 0.0] {
            let race = try HDRRace("running-\(mode.rawValue)-\(Int(delay * 100))", myGasAfter: delay, opponentGasAfter: 0)
            race.run(to: at)
            guard let game = race.store.game, let pose = race.store.ghost.pose() else { race.finish(); continue }
            let frame = GamesHillFrame(game: game)
            let sx = frame.sx(CGFloat(pose.x)), carX = frame.sx(frame.cx)
            if sx > 40, sx < GamesHillDrawing.logicalWidth - 40, abs(sx - carX) > 30 { chosen = race; break }
            race.finish()
        }
        let race = try #require(chosen, "유령이 화면 안 · 내 차와 떨어진 자리에 서는 출발 차이를 못 찾았다")
        defer { race.finish() }
        let model = race.model
        #expect(model.shot.screen == .playing && model.shot.hasGhost && !model.shot.ghostStale && model.overlay == .none)
        #expect(model.shot.opponentDistance > 0 && model.shot.myDistance > 0)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "running"), "04-running-ghost-\(mode.rawValue)")

        let withGhost = try hdrStage(model)
        var bare = model
        bare.ghost = nil
        let noGhost = try hdrStage(bare)
        let diff = hdrDiff(withGhost, noGhost)
        #expect(diff.count > 400, "유령이 안 그려졌다(갈린 픽셀 \(diff.count))")
        let warm = diff.filter { ($0.a.r - $0.b.r) > ($0.a.b - $0.b.b) }
        #expect(Double(warm.count) >= Double(diff.count) * 0.6, "갈린 픽셀이 유령 색이 아니다(\(warm.count)/\(diff.count))")
        let pose = try #require(model.ghost)
        let t = MiniGameProjection(container: hdrStageSize, logicalSize: MiniGameCanvas.logicalSize)
        let expectedX = Double(t.origin.x + GamesHillFrame(game: model.game).sx(CGFloat(pose.x)) * t.scale)
        let meanX = diff.map(\.x).reduce(0, +) / Double(max(diff.count, 1))
        #expect(abs(meanX - expectedX) < 45, "유령이 엉뚱한 자리에 그려졌다(가운데 \(meanX) · 기대 \(expectedX))")

        // 끊김: 1.1초 프레임이 없다 → 같은 자리 유령이 흐려지고(0.2) 아래에 '연결 확인 중'(빨강 글자).
        race.clock.advance(1.1)
        let staleModel = race.model
        #expect(staleModel.shot.ghostStale)
        hdrSave(try hdrBitmap(hdrPanel(staleModel, mode), "stale"), "08-ghost-stale-\(mode.rawValue)")
        let staleStage = try hdrStage(staleModel, overlay: GamesHillDuelOverlay.none)
        func strength(_ d: [HDRDiffPixel]) -> Int {
            d.reduce(0) { $0 + abs($1.a.r - $1.b.r) + abs($1.a.g - $1.b.g) + abs($1.a.b - $1.b.b) }
        }
        // 진하기는 **같은 장 · 같은 자리**(유령이 화면 안에 온전히 선 달리는 장)에서 끊김 깃발만 켜고 끈다 — 끊긴 장은 내 차가
        // 1.1초 더 가서 유령이 화면 밖으로 밀려날 수 있어 자리 탓과 흐림 탓이 섞인다. ★ 기준선: 깃발을 끈 그림(0.38).
        let dimmed = try hdrStage(model, overlay: GamesHillDuelOverlay.none) { $0.ghostStale = true }
        let lit = try hdrStage(model, overlay: GamesHillDuelOverlay.none)
        let fresh = strength(hdrDiff(lit, noGhost)), faded = strength(hdrDiff(dimmed, noGhost))
        #expect(faded > 0 && Double(fresh) > Double(faded) * 1.4, "끊긴 유령이 흐려지지 않았다(진하기 \(fresh) → \(faded))")
        let pill = hdrDiff(try hdrStage(staleModel), staleStage)
        #expect(pill.count > 200 && pill.allSatisfy { $0.y > hdrStageSize.height / 2 }, "'연결 확인 중' 알약이 아래에 없다")
        #expect(pill.filter { hdrNear($0.a, 0xFF7375, tolerance: 40) }.count > 30, "'연결 확인 중' 글자가 경고 색이 아니다")
    }

    /// 넘어짐: 스토어가 3초 멈춤을 고르고, 판 그림 아래에 '3초 뒤 다시 출발' 알약이 #FFC978 글자로 선다.
    @Test("넘어짐: 3초 멈춤 알약이 아래에 유령 색으로(기준선: 멈춤 값만 뺀 같은 장)", arguments: HDRScheme.allCases)
    func crashPause(mode: HDRScheme) throws {
        let crash = try #require(hdrFirstCrashSeconds())
        let race = try HDRRace("crash-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.3)
        defer { race.finish() }
        race.run(to: crash + 0.5)
        let model = race.model
        #expect(model.shot.myStatus == .respawning && model.shot.respawnSeconds == 3 && model.shot.myCrashes == 1)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "crash"), "05-crash-\(mode.rawValue)")
        let diff = hdrDiff(try hdrStage(model), try hdrStage(model) { $0.respawnSeconds = nil })
        #expect(diff.count > 300 && diff.filter { $0.y > hdrStageSize.height / 2 }.count >= diff.count * 95 / 100, "멈춤 알약이 아래에 없다")
        #expect(diff.filter { hdrNear($0.a, 0xFFC978, tolerance: 40) }.count > 40, "'다시 출발' 글자가 유령 색이 아니다")
    }

    /// 결승: 1,000 m 에 닿으면 엔진이 멈추고 '판정 중' 알약 · 결승 깃발. 이어서 서버 결과(이김 · +5) → 결과 카드.
    @Test("결승 → 결과: 판정 알약 · 결승 깃발 · 결과 카드(이김 금색 제목 · +5 초록 — 기준선: 진 카드)", arguments: HDRScheme.allCases)
    func goalThenResult(mode: HDRScheme) throws {
        let race = try HDRRace("goal-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.4)
        defer { race.finish() }
        race.run(to: 85.6)
        // 앱에서는 엔진이 끝난 걸음에 판 루프(`tick`)가 페달을 놓는다(endedUptime → releasePedals) — 판 루프를 안 도는 이 시험도 같게 놓는다.
        race.store.releasePedals()
        let model = race.model
        #expect(model.shot.waitingForResult && model.shot.myStatus == .finished && model.shot.myDistance == 1_000)
        #expect(model.shot.opponentDistance < 1_000)
        let goalPanel = try hdrBitmap(hdrPanel(model, mode), "goal")
        hdrSave(goalPanel, "06-goal-\(mode.rawValue)")
        // 판정 기다림의 페달은 흐리다(안 듣는다 — 안드로이드 `enabled = acceptsPedals && !waitingForResult` 와 같은 뜻 · 12-07 검토).
        // ★ 기준선: 같은 장에서 판정 기다림만 끈 장(달리는 중) — 페달 줄이 밝다. 스토어는 이때도 누름을 '받는다'(엔진이 버릴 뿐).
        #expect(model.acceptsPedals && !model.pedalsLive, "판정 기다림인데 페달이 듣는 것으로 그려진다")
        var running = model
        running.shot.waitingForResult = false
        #expect(running.pedalsLive)
        let dimGoal = try HDRImage(goalPanel), litRunning = try HDRImage(try hdrBitmap(hdrPanel(running, mode), "goal-running"))
        #expect(dimGoal.height == litRunning.height)
        let pedalBand = CGRect(x: 0, y: CGFloat(dimGoal.height) / 2 - 12 - GamesHillPedalRow.height, width: hdrPhoneWidth,
                               height: GamesHillPedalRow.height)
        let pedalChanged = hdrDiff(dimGoal, litRunning).filter { pedalBand.contains(CGPoint(x: $0.x, y: $0.y)) }
        #expect(pedalChanged.count > 2_000, "판정 기다림 페달이 달리는 중 페달과 같다 — 흐려지지 않았다(갈린 픽셀 \(pedalChanged.count))")
        let stage = try hdrStage(model)
        let diff = hdrDiff(stage, try hdrStage(model) { $0.waitingForResult = false })
        #expect(diff.count > 300 && diff.allSatisfy { $0.y > hdrStageSize.height / 2 }, "결승 알약이 판 그림 아래에 없다(\(diff.count))")
        #expect(diff.filter { $0.a.r > 225 && $0.a.g > 225 && $0.a.b > 225 }.count > 40, "결승 글자가 흰색이 아니다")
        // 결승 깃발: 체크 무늬(흰 · #212430 칸)가 판 그림에 선다. ★ 기준선: 출발 직후 장(결승 900 m 앞)엔 없다.
        let early = try HDRRace("goal-early-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.4)
        defer { early.finish() }
        early.run(to: 2)
        let dark = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0x212430, tolerance: 6) }
        let flagNow = stage.count(dark), flagEarly = try hdrStage(early.model).count(dark)
        #expect(flagNow > flagEarly + 60, "결승 깃발이 안 보인다(결승 \(flagNow) · 출발 \(flagEarly))")

        let nowMs = race.clock.wallMs
        race.store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 85_600, stake: 5, meSeq: 99, meDist: 1_000,
            opDist: model.shot.opponentDistance, meGoalMs: nowMs - 240, result: "challenger_win", winner: hdpMe, reason: "goal",
            finalMe: 1_000, finalOp: model.shot.opponentDistance, frames: false)))
        let won = race.model
        #expect(race.store.match?.outcome == .win && won.rubyDelta == 5 && won.shot.screen == .finished)
        let wonPanel = try hdrBitmap(hdrPanel(won, mode), "result")
        hdrSave(wonPanel, "07-result-\(mode.rawValue)")

        let loser = try HDRRace("result-loss-\(mode.rawValue)", myGasAfter: nil, opponentGasAfter: 0)
        defer { loser.finish() }
        loser.store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 85_600, stake: 5, meSeq: 99, meDist: model.shot.opponentDistance,
            opDist: 1_000, result: "opponent_win", winner: hdpPeer, reason: "goal", finalMe: model.shot.opponentDistance,
            finalOp: 1_000, frames: false)))
        let lost = loser.model
        #expect(loser.store.match?.outcome == .loss && lost.rubyDelta == -5)
        let a = try HDRImage(wonPanel), b = try HDRImage(try hdrBitmap(hdrPanel(lost, mode), "lost"))
        let gold = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFFC978, tolerance: 36) }
        let green = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0x5EE0A0, tolerance: 36) }
        let red = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFF7375, tolerance: 36) }
        // 결과 카드 자리(판 그림 칸)만 센다 — 위 진행 카드의 유령 색 막대는 두 그림에 다 있다.
        let card = CGRect(x: 16, y: 110, width: hdrBodyWidth, height: hdrStageSize.height)
        let wonGold = a.count(in: card, gold), lostGold = b.count(in: card, gold)
        #expect(wonGold > lostGold + 150, "이김 제목이 유령 색이 아니다(이김 \(wonGold) · 짐 \(lostGold))")
        #expect(a.count(in: card, green) > 20 && b.count(in: card, green) < 5, "+5루비가 초록으로 안 섰다")
        #expect(b.count(in: card, red) > 20 && a.count(in: card, red) < 5, "-5루비가 빨강으로 안 섰다")
        // 결과에선 페달 줄이 없다(판이 끝났다) — 같은 판 결승 장보다 그림이 짧다.
        #expect(wonPanel.pixelsHigh < (try hdrBitmap(hdrPanel(model, mode), "goal-again")).pixelsHigh, "결과 화면에 페달 줄이 남았다")
    }

    /// 게임 탭 반 폭 타일 이름: 한 줄에 들어가면 긴 이름, 안 들어가면 짧은 이름 '언덕 드라이브'(두 줄로 꺾이지 않는다).
    @Test("타일 이름: 좁으면 짧은 이름 그림과 같고 넓으면 긴 이름 그림과 같다(기준선: 서로 반대와는 다르다)")
    func tileTitleFallsBackToShortTitle() throws {
        #expect(MiniGameKind.hill.shortTitle == "언덕 드라이브" && MiniGameKind.hill.title != MiniGameKind.hill.shortTitle)
        let font = Font.system(size: 16, weight: .semibold)   // iOS `.callout` 기본 크기(MobileTheme.rowTitle)
        func image(_ view: some View, width: CGFloat) throws -> CGImage {
            let renderer = ImageRenderer(content: view.frame(width: width, alignment: .leading).background(Color.white)
                .environment(\.colorScheme, .light))
            renderer.scale = 2
            _ = renderer.cgImage
            _ = renderer.cgImage
            return try #require(renderer.cgImage)
        }
        func tile(_ width: CGFloat) throws -> CGImage {
            try image(GamesMiniGameTileTitle(kind: .hill, font: font, color: .black), width: width)
        }
        func long(_ width: CGFloat) throws -> CGImage {
            try image(Text(MiniGameKind.hill.title).lineLimit(1).font(font).foregroundStyle(.black), width: width)
        }
        func short(_ width: CGFloat) throws -> CGImage {
            try image(Text(MiniGameKind.hill.shortTitle).font(font).foregroundStyle(.black), width: width)
        }
        let narrow: CGFloat = 110, wide: CGFloat = 220
        let narrowVsShort = try #require(CheckRenderDiff(try tile(narrow), try short(narrow)))
        let narrowVsLong = try #require(CheckRenderDiff(try tile(narrow), try long(narrow)))
        let wideVsLong = try #require(CheckRenderDiff(try tile(wide), try long(wide)))
        let wideVsShort = try #require(CheckRenderDiff(try tile(wide), try short(wide)))
        #expect(narrowVsShort.looksSame, "좁은 타일이 짧은 이름이 아니다: \(narrowVsShort)")
        #expect(narrowVsLong.looksDifferent, "좁은 타일이 긴 이름(잘림)이다: \(narrowVsLong)")
        #expect(wideVsLong.looksSame, "넓은 타일이 긴 이름이 아니다: \(wideVsLong)")
        #expect(wideVsShort.looksDifferent, "넓은 타일도 짧은 이름이다: \(wideVsShort)")
    }

    // MARK: - 검토 고침(12-07)

    /// 상대 상태 칩: 상대가 넘어지면 넘어진 횟수 줄 오른쪽에 '상대 넘어짐 · 쉬는 중'(유령 색 글자) — 맥은 상대 카드 상태 줄이 말한다.
    @Test("상대 넘어짐 칩: 넘어진 횟수 줄 오른쪽에 유령 색 글자(기준선: 상대가 달리는 중이면 그 자리가 비었다)", arguments: HDRScheme.allCases)
    func opponentStatusChip(mode: HDRScheme) throws {
        let crash = try #require(hdrFirstCrashSeconds())
        let race = try HDRRace("chip-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.3)
        defer { race.finish() }
        race.run(to: min(6, crash - 1.5))
        let running = race.model
        #expect(running.shot.screen == .playing && running.shot.opponentStatus == .running && running.opponentStatusLine == nil)
        var crashed = running
        crashed.shot.opponentStatus = .respawning
        let shown = try hdrBitmap(hdrPanel(crashed, mode), "chip")
        hdrSave(shown, "09-opponent-crashed-\(mode.rawValue)")
        let a = try HDRImage(shown), b = try HDRImage(try hdrBitmap(hdrPanel(running, mode), "chip-base"))
        #expect(a.height == b.height, "칩이 줄 높이를 바꿨다")
        let diff = hdrDiff(a, b)
        let pedalTop = Double(a.height) / 2 - 12 - Double(GamesHillPedalRow.height)
        let row = diff.filter { $0.y < pedalTop && $0.y > pedalTop - 50 && $0.x > Double(hdrPhoneWidth) / 2 }
        #expect(diff.count > 150 && row.count >= diff.count * 95 / 100, "칩이 넘어진 횟수 줄 오른쪽에 없다(\(row.count)/\(diff.count))")
        #expect(diff.filter { hdrNear($0.a, 0xFFC978, tolerance: 40) }.count > 30, "칩 글자가 유령 색이 아니다")
    }

    /// 상대 결승 뒤(12-07 검토 F1 · 맥 08 과 같은 장면): 상대 앱은 끝난 뒤 1초만 방송하고 멎는다 — 아직 달리는 내 판에 '연결 확인 중'이
    /// 뜨면 안 된다. 유령은 결승선에 흐리지 않고 서고, 이름표 옆 '결승' 칩 · 판 아래 '상대 결승' 칩.
    /// ★ 기준선 둘: (가) 같은 장을 옛 규칙(흐림 · 상대 달림)으로 그리면 아래에 빨간 '연결 확인 중' 알약. (나) 상대 상태만 '달림'이면 칩 없음.
    @Test("상대 결승 뒤 방송 멎음: '연결 확인 중' 없음 · 유령 결승선 · '결승' 칩(기준선: 옛 규칙 알약 · 달림이면 칩 없음)",
          arguments: HDRScheme.allCases)
    func opponentGoalIsNotStale(mode: HDRScheme) throws {
        // 둘 다 출발부터 밟다가 나만 결승 조금 전에 브레이크 — 상대는 85.36초에 결승하고 나는 결승 몇 m 앞에 선다.
        var chosen: HDRRace?
        for brakeAt in [83.5, 83.6, 83.4, 83.3, 83.7] {
            let race = try HDRRace("opgoal-\(mode.rawValue)-\(Int(brakeAt * 10))", myGasAfter: 0, opponentGasAfter: 0)
            race.run(to: brakeAt)
            race.store.pedal(gas: true, down: false)
            race.store.pedal(gas: false, down: true)
            race.run(to: 85.36 + 1.0)                  // 상대: 결승 + 1초 방송
            race.feedsFrames = false
            race.run(to: 85.36 + 2.6)                  // 그 뒤 1.6초 멎음
            let model = race.model
            guard let pose = model.ghost, model.shot.myStatus != .finished, !model.shot.waitingForResult else { race.finish(); continue }
            let sx = GamesHillFrame(game: model.game).sx(CGFloat(pose.x))
            if sx > 40, sx < GamesHillDrawing.logicalWidth - 40 { chosen = race; break }
            race.finish()
        }
        let race = try #require(chosen, "상대 결승 뒤 내 차가 아직 달리고 유령이 화면 안에 서는 브레이크 시각을 못 찾았다")
        defer { race.finish() }
        let model = race.model
        #expect(model.shot.screen == .playing && race.store.ghost.isStale(at: race.clock.up))
        #expect(model.shot.opponentStatus == .finished && !model.shot.ghostStale && model.overlay == .none, "상대 결승인데 끊김으로 그린다")
        #expect(model.opponentStatusLine == "상대 결승" && model.shot.opponentDistance == 1_000)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "opgoal"), "13-opponent-goal-chip-\(mode.rawValue)")

        let fixed = try hdrStage(model)
        let old = try hdrStage(model) { $0.ghostStale = true; $0.opponentStatus = .running }     // ★ (가)
        let plain = try hdrStage(model) { $0.opponentStatus = .running }                         // ★ (나)
        let size = hdrStageSize
        // (가): 옛 규칙의 빨간 '연결 확인 중'(판 그림 아래 1/4)이 고친 그림엔 없다 — 해질녘 하늘도 붉어 갈린 픽셀만 센다.
        let pill = hdrDiff(old, fixed).filter { $0.y > size.height * 0.75 && hdrNear($0.a, 0xFF7375, tolerance: 36) }
        #expect(pill.count > 40, "옛 규칙의 '연결 확인 중' 알약이 고친 그림에도 있다 · 또는 ★ 기준선이 안 섰다(\(pill.count))")
        let diff = hdrDiff(fixed, plain)
        #expect(diff.allSatisfy { $0.y < size.height / 2 }, "고친 그림 아래쪽에 겹이 있다(알약 · 흐림) — 칩만 달라야 한다")
        // (나): 칩 — 유령 색 바탕(꽉 찬 캡슐)만큼 유령 색 픽셀이 늘고, 갈린 픽셀은 유령 자리 위(이름표 높이)에 있다.
        let gold = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFFC978, tolerance: 40) }
        let goldGain = fixed.count(gold) - plain.count(gold)
        #expect(diff.count > 150 && goldGain > 600, "'결승' 칩(유령 색 바탕)이 안 그려졌다(갈린 \(diff.count) · 유령 색 +\(goldGain))")
        let pose = try #require(model.ghost)
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        let ghostY = Double(t.origin.y + GamesHillFrame(game: model.game).sy(CGFloat(pose.y)) * t.scale)
        #expect(diff.allSatisfy { $0.y < ghostY }, "칩이 유령보다 아래에 그려졌다(유령 y \(ghostY))")

        // 경계(12-07 검토 F1): 상대 결승 뒤 **내가 결승** — 브레이크를 풀고 밟아 마저 간다(판은 아직 안 닫힘 · 방송은 계속 멎음).
        // 겹은 판정 기다림 하나뿐('연결 확인 중' 없음) · 유령은 흐리지 않는다.
        race.store.pedal(gas: false, down: false)
        race.store.pedal(gas: true, down: true)
        var waited = 85.36 + 2.6
        while race.store.game?.endReason == nil, waited < 85.36 + 12 {
            waited += 0.4
            race.run(to: waited)
        }
        let mine = race.model
        #expect(mine.shot.myStatus == .finished && mine.shot.waitingForResult, "상대 결승 뒤 내가 결승하지 못했다")
        #expect(mine.shot.opponentStatus == .finished && !mine.shot.ghostStale, "상대 결승 뒤 내 결승: 판정을 기다리는데 유령을 흐린다")
        #expect(mine.overlay == .pills([.init(title: HillDuelNoticeText.finishedLine, subtitle: HillDuelNoticeText.judging, tone: .plain)]),
                "상대 결승 뒤 내 결승: 겹이 판정 기다림 하나가 아니다 — \(mine.overlay)")
    }

    /// 판 중 머리(진행 카드 윗줄)의 판돈 칩(12-07 검토 F3) — 맥 판 머리 칩과 같은 말 '판돈 5 · 이기면 +5'. 판돈 0 이면 칩이 없다.
    /// ★ 기준선: 판돈만 0 으로 바꾼 같은 장(보라 글자 0 · 갈린 자리는 윗줄뿐). SE 폭(343) · 판돈 10 · '999 m 뒤'(가장 긴 줄)에서도
    /// 차이 칩은 안 잘린다 — 윗줄의 유령 색 픽셀이 판돈 없는 장과 같다.
    @Test("판 중 머리: 판돈 칩이 진행 카드 윗줄에 보라 글자로 선다(기준선: 판돈 0 이면 없다 · 카드 키 같음 · SE 가장 긴 줄도 차이 칩 안 잘림)",
          arguments: HDRScheme.allCases)
    func stakeChipInHeader(mode: HDRScheme) throws {
        let race = try HDRRace("stake-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.3)
        defer { race.finish() }
        race.run(to: 4)
        let staked = race.model
        #expect(staked.stake == 5 && staked.shot.screen == .playing)
        var free = staked
        free.stake = 0
        func card(_ model: GamesHillDuelMatchModel, width: CGFloat = hdrBodyWidth, save: String? = nil) throws -> HDRImage {
            let view = GamesHillDuelProgressCard(shot: model.shot, opponentName: model.opponentName, myCharacter: model.myCharacter,
                                                 opponentCharacter: model.opponentCharacter, stake: model.stake)
                .frame(width: width)
                .padding(12)
                .background(mode.background)
                .environment(\.colorScheme, mode.scheme)
            let bitmap = try hdrBitmap(view, "stake-chip")
            if let save { hdrSave(bitmap, save) }
            return try HDRImage(bitmap)
        }
        let a = try card(staked, save: "12-stake-chip-\(mode.rawValue)"), b = try card(free)
        #expect(a.width == b.width && a.height == b.height, "칩이 진행 카드 키를 바꿨다")
        // 윗줄 = 바깥 여백 12 + 카드 여백 10 + 줄(시계 · 칩) — 막대 줄(얼굴 점 — 아잉이 보라가 섞인다)은 55pt 아래에서 시작한다.
        let rowBottom: CGFloat = 50
        let top = CGRect(x: 0, y: 0, width: CGFloat(a.width) / 2, height: rowBottom)
        let purple = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xDB78FF, tolerance: 40) }
        #expect(a.count(in: top, purple) > 60, "판돈 칩 글자가 보라가 아니다 — \(a.count(in: top, purple))")
        #expect(b.count(in: top, purple) == 0, "★ 기준선: 판돈 0 이면 칩이 없다")
        let diff = hdrDiff(a, b)
        #expect(diff.count > 150 && diff.allSatisfy { $0.y < Double(rowBottom) },
                "칩이 진행 카드 윗줄 밖에 그려졌다(\(diff.count) · 가장 아래 \(diff.map(\.y).max() ?? -1))")

        // SE 폭 · 판돈 10 · 가장 긴 차이 글자('999 m 뒤') · 3:00 — 차이 칩(유령 색)이 판돈 없는 장과 같다(안 잘림 · 안 줄어듦).
        var longest = staked
        longest.stake = 10
        longest.shot.myDistance = 0
        longest.shot.opponentDistance = 999
        longest.shot.remainingSeconds = 180
        var longestFree = longest
        longestFree.stake = 0
        let se = try card(longest, width: 343, save: "12-stake-chip-se-\(mode.rawValue)"), seFree = try card(longestFree, width: 343)
        let seTop = CGRect(x: 0, y: 0, width: 343 + 24, height: rowBottom)
        let gold = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFFC978, tolerance: 40) }
        let goldStaked = se.count(in: seTop, gold), goldFree = seFree.count(in: seTop, gold)
        #expect(goldFree > 100 && abs(goldStaked - goldFree) <= goldFree / 50,
                "SE 가장 긴 줄: 판돈 칩이 차이 칩을 잘랐다(유령 색 \(goldStaked) / 기준선 \(goldFree))")
        #expect(se.count(in: seTop, purple) > 60, "SE 가장 긴 줄: 판돈 칩이 사라졌다")
    }

    /// 작은 폰: 판 그림만 줄고(비율 그대로) 진행 카드 · 페달 줄 · 경고는 제 키로 화면 안에 선다.
    /// SE(375×667 — 상태 막대 20 · 내비 44 → 603pt)와, iOS 글자가 이 맥 렌더보다 커서 실제로는 더 빠듯한 자리(520pt)를 함께 잰다.
    /// ★ 기준선: 같은 폭 · 넉넉한 높이(900pt)에 그린 같은 장 — 페달 밝힘 픽셀 수 · 경고 글자가 같아야 한다(잘리면 줄어든다).
    @Test("작은 폰: 페달 줄 · 경고가 다 서고 판 그림만 준다(기준선: 넉넉한 높이의 같은 장)", arguments: HDRScheme.allCases)
    func smallPhoneFits(mode: HDRScheme) throws {
        let race = try HDRRace("se-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.3)
        defer { race.finish() }
        race.run(to: 4)
        var lit = race.model
        #expect(lit.shot.screen == .playing && lit.acceptsPedals)
        lit.gasHeld = true
        var idle = lit
        idle.gasHeld = false
        let width: CGFloat = 375
        func column(_ model: GamesHillDuelMatchModel, height: CGFloat) -> some View {
            hdrScreen(model, width: width, height: height, mode: mode) { EmptyView() }
        }
        struct Measure { let pedal: Int; let pedalBottom: Double; let warning: Int }
        func measure(height: CGFloat, save: String? = nil) throws -> Measure {
            let on = try hdrBitmap(column(lit, height: height), "se-on")
            if let save { hdrSave(on, save) }
            let a = try HDRImage(on), b = try HDRImage(try hdrBitmap(column(idle, height: height), "se-off"))
            let pedal = hdrDiff(a, b)
            let bottom = pedal.map(\.y).max() ?? 0
            // 페달 줄 아래 = 경고 한 줄 + 빈 바탕뿐 — 바탕색이 아닌 픽셀(경고 글자)을 센다(글자색은 반투명 label2 라 바탕과 섞인다).
            let bg = hdrHex(MobileThemePalette.background, mode)
            let below = CGRect(x: 0, y: bottom + 2, width: width, height: max(0, CGFloat(a.height) / 2 - bottom - 2))
            let warning = a.count(in: below) { !hdrNear($0, bg, tolerance: 30) }
            return Measure(pedal: pedal.count, pedalBottom: bottom, warning: warning)
        }
        let roomy = try measure(height: 900)
        #expect(roomy.pedal > 2_000 && roomy.warning > 60, "★ 기준선이 서지 않았다: 페달 \(roomy.pedal) · 경고 \(roomy.warning)")
        for (height, name) in [(CGFloat(603), "10-small-phone-se"), (CGFloat(520), "10-small-phone-tight")] {
            let small = try measure(height: height, save: "\(name)-\(mode.rawValue)")
            #expect(Double(small.pedal) >= Double(roomy.pedal) * 0.97, "\(Int(height))pt: 페달 줄이 잘렸다(\(small.pedal) / \(roomy.pedal))")
            #expect(Double(small.warning) >= Double(roomy.warning) * 0.9, "\(Int(height))pt: 경고 글자가 잘렸다(\(small.warning) / \(roomy.warning))")
            #expect(small.pedalBottom < Double(height) - 20, "\(Int(height))pt: 페달 줄이 화면 아래 끝에 붙었다(\(small.pedalBottom))")
        }
    }

    /// 끝난 판 + 결과를 보는 동안 온 받은 신청(다시 하기): 작은 폰(SE 603pt)에서도 결과 카드 · 신청 카드의 [수락]이 다 보인다.
    @Test("결과 + 받은 신청(SE): 수락 단추가 화면 안 · 결과 카드 제목이 판 그림 안(기준선: 신청 없는 같은 결과)", arguments: HDRScheme.allCases)
    func resultWithRematchInviteFitsSmallPhone(mode: HDRScheme) throws {
        let race = try HDRRace("rematch-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.4)
        defer { race.finish() }
        race.run(to: 10)
        let nowMs = race.clock.wallMs
        race.store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 180_000, stake: 5, meSeq: 99, meDist: 812, opDist: 640,
            result: "challenger_win", winner: hdpMe, reason: "time", finalMe: 812, finalOp: 640, frames: false)))
        let won = race.model
        #expect(won.shot.screen == .finished && won.outcome == .win)
        let lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
            nowMs: nowMs, incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdpPeer, name: "구름빵", expires: nowMs + 55_000)]))
        let row = try #require(lobby.me?.incoming?.first)
        let width: CGFloat = 375
        // SE(603pt)와, iOS 글자가 이 맥 렌더보다 커서 실제로는 더 빠듯한 자리(520pt — 작은 폰 시험과 같은 대리 높이).
        // 520pt 에선 판 그림이 결과 카드보다 낮아져 카드가 줄인 꼴(까닭 작게)로 선다 — 판 그림 밖으로 넘치지 않는 것은 아래 판 그림 시험이 잰다.
        for (height, name) in [(CGFloat(603), "11-result-rematch-se"), (CGFloat(520), "11-result-rematch-tight")] {
            let withInvite = try hdrBitmap(hdrScreen(won, width: width, height: height, mode: mode) {
                VStack(alignment: .leading, spacing: 8) {
                    GamesHillDuelInviteCard(row: row, serverNowMs: nowMs, canAccept: true, isWorking: false, avatar: HDRAvatar(letter: "구"),
                                            onAccept: {}, onDecline: {})
                }
            }, "rematch")
            hdrSave(withInvite, "\(name)-\(mode.rawValue)")
            let plain = try hdrBitmap(hdrScreen(won, width: width, height: height, mode: mode) { EmptyView() }, "rematch-base")
            let a = try HDRImage(withInvite), b = try HDRImage(plain)
            let accent = hdrHex(MobileThemePalette.accentFill, mode)
            // 새 디자인(12-08): 결과 화면 자체에도 강조 칠 자리가 조금 있다(라벤더 `accent` = `accentFill`) — 신청 카드가 **더한** 칠로 잰다.
            let blue = a.count { hdrNear($0, accent, tolerance: 10) }, plainBlue = b.count { hdrNear($0, accent, tolerance: 10) }
            #expect(blue - plainBlue > 2_000, "\(Int(height))pt: 수락 단추가 화면 안에 없다(\(blue) − 신청 없는 장 \(plainBlue))")
            // 결과 카드 이김 제목(유령 색 금빛)은 두 장 다 판 그림 칸 안에 있다 — 신청이 판 그림을 줄여도 결과 카드가 밀려나지 않는다.
            let gold = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFFC978, tolerance: 36) }
            let goldWith = a.count(gold), goldPlain = b.count(gold)
            #expect(goldWith > 150 && Double(goldWith) >= Double(goldPlain) * 0.6, "결과 카드 제목이 줄었다(\(goldWith) / \(goldPlain))")
            // 신청 카드 아래 빈 자리(12-07 검토 F2): 판 그림이 남는 키를 다 받는다 — 카드 아래 바탕만 남은 띠가 12pt 를 넘지 않는다(열 사이 10pt).
            // 고치기 전 SE 에서 63pt 비었다 — 결과 카드가 판 그림의 ZStack 형제라 열이 판 그림을 '줄지 않는 칸'으로 재어 제 몫만 주었고,
            // 판 그림은 결과 카드 키(257pt)까지 줄었다. 결과 카드를 겹(overlay)으로 옮겨 판 그림은 캔버스 혼자 크기를 정한다.
            let bg = hdrHex(MobileThemePalette.background, mode)
            var lastInkRow = 0
            for y in stride(from: a.height - 1, through: 0, by: -1) {
                // 허용 4(새 디자인 12-08): 밝은 판 카드 면(#F8F6FC)이 바탕(#EEEAF7)과 채널 12 안이라 12 로는 카드 아래쪽이 바탕으로 읽혔다.
                if (0..<a.width).contains(where: { !hdrNear(a.rgb($0, y), bg, tolerance: 4) }) { lastInkRow = y; break }
            }
            let blank = Double(height) - Double(lastInkRow + 1) / 2
            #expect(blank <= 12, "\(Int(height))pt: 신청 카드 아래가 \(blank)pt 비었다 — 판 그림이 그 키를 받아야 한다")
        }
    }

    /// 결과 겹(12-07 검토 — F2 겹 옮김의 뒷면): 판 그림이 결과 카드보다 낮아지면(작은 폰 · iOS 큰 글자 · 끝난 판 밑 받은 신청) 카드가
    /// 판 그림 위아래로 넘쳐 진행 카드 · 넘어진 횟수 줄을 덮었다(맥 렌더 520pt 에서 약 10pt · 480pt 에서 약 35pt). 겹은 판 그림 안에 맞는
    /// 카드를 고른다 — 넉넉하면 다(까닭 줄 그대로), 낮으면 까닭 작게 · 까닭 없이. 어느 높이에서도 [로비로] 단추가 판 그림 안에 다 선다.
    /// ★ 기준선: 같은 낮은 판 그림에 다 쓴 카드를 그대로 두면 판 그림 밖에 칠해진 픽셀이 생긴다(넘침을 재는 자가 살아 있다).
    @Test("결과 겹: 판 그림이 낮아지면 맞는 카드를 고른다 — 판 그림 밖으로 안 넘침 · [로비로] 늘 다 섬(기준선: 다 쓴 카드는 200pt 판 그림 밖으로 넘친다)",
          arguments: HDRScheme.allCases)
    func resultCardFitsTheBoard(mode: HDRScheme) throws {
        let race = try HDRRace("fit-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.4)
        defer { race.finish() }
        race.run(to: 10)
        let nowMs = race.clock.wallMs
        race.store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 180_000, stake: 5, meSeq: 99, meDist: 812, opDist: 640,
            result: "challenger_win", winner: hdpMe, reason: "time", finalMe: 812, finalOp: 640, frames: false)))
        let won = race.model
        #expect(won.shot.screen == .finished && won.outcome == .win && won.rubyDelta == 5)
        let pad: CGFloat = 40, boxWidth: CGFloat = 343
        let aspect = MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight
        let layer = GamesHillDuelResultLayer(model: won, onBack: {})
        /// 판 그림(+ 겹) 하나를 `boxWidth × height` 칸에 비율 맞춰 세우고 둘레 40pt 바탕을 둔다 — 넘친 것은 둘레에 칠해진다.
        func board(_ height: CGFloat, _ overlay: some View) throws -> HDRImage {
            let view = GamesHillDuelStage(game: won.game, shot: won.shot, ghost: won.ghost, opponentName: won.opponentName, overlay: won.overlay)
                .overlay { overlay }
                .aspectRatio(aspect, contentMode: .fit)
                .frame(width: boxWidth, height: height)
                .padding(pad)
                .background(mode.background)
                .environment(\.colorScheme, mode.scheme)
            return try HDRImage(try hdrBitmap(view, "fit-\(Int(height))"))
        }
        /// 한 가지 꼴로 굳힌 겹(제품 겹과 같은 어둡게 덮기 · 여백).
        func fixed(_ density: GamesHillDuelResultCard.Density) -> some View {
            ZStack {
                Color.black.opacity(0.38).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                layer.card(density).padding(.horizontal, 12)
            }
        }
        let bg = hdrHex(MobileThemePalette.background, mode)
        let lobbyBlue = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0x54ABFF, tolerance: 16) }   // [로비로] 채움(내 막대 색)
        /// 판 그림 칸 밖(둘레)에 칠해진 픽셀 수(바탕색이 아닌 것 — 1pt 여유).
        func spill(_ img: HDRImage, height: CGFloat) -> Int {
            let w = min(boxWidth, height * aspect)
            let inside = CGRect(x: pad + (boxWidth - w) / 2 - 1, y: pad - 1, width: w + 2, height: height + 2)
            var n = 0
            for y in 0..<img.height {
                for x in 0..<img.width where !inside.contains(CGPoint(x: Double(x) / 2, y: Double(y) / 2)) {
                    if !hdrNear(img.rgb(x, y), bg, tolerance: 12) { n += 1 }
                }
            }
            return n
        }
        let roomy = try board(311, layer)
        let fullBlue = try board(311, fixed(.full)).count(lobbyBlue)
        #expect(hdrDiff(roomy, try board(311, fixed(.full))).isEmpty, "SE 판 그림(311pt)에선 다 쓴 카드(까닭 줄 그대로)가 서야 한다")
        #expect(fullBlue > 1_500, "[로비로] 단추가 안 보인다(\(fullBlue))")
        // ★ 기준선: 다 쓴 카드를 200pt 판 그림에 그대로 두면 둘레로 넘친다.
        let overflow = spill(try board(200, fixed(.full)), height: 200)
        #expect(overflow > 400, "★ 기준선이 안 섰다 — 다 쓴 카드가 200pt 에도 들어간다 · 넘침을 못 잰다(\(overflow))")
        for height in [CGFloat(311), 257, 228, 200, 188] {
            let img = try board(height, layer)
            #expect(spill(img, height: height) == 0, "\(Int(height))pt 판 그림 밖으로 결과 카드가 넘쳤다(\(spill(img, height: height)))")
            #expect(Double(img.count(lobbyBlue)) >= Double(fullBlue) * 0.9, "\(Int(height))pt: [로비로] 단추가 잘렸다(\(img.count(lobbyBlue)) / \(fullBlue))")
        }
        // 가장 낮은 판 그림은 까닭 없는 꼴 — 같은 높이의 '까닭 없이' 꼴과 같은 그림.
        #expect(hdrDiff(try board(188, layer), try board(188, fixed(.tight))).isEmpty, "188pt 판 그림에서 까닭 없는 꼴을 고르지 않았다")
        hdrSave(try hdrBitmap(GamesHillDuelStage(game: won.game, shot: won.shot, ghost: won.ghost, opponentName: won.opponentName,
                                                 overlay: won.overlay)
                .overlay { layer }
                .aspectRatio(aspect, contentMode: .fit)
                .frame(width: boxWidth, height: 200)
                .padding(16)
                .background(mode.background)
                .environment(\.colorScheme, mode.scheme), "fit-save"), "14-result-fit-200-\(mode.rawValue)")
    }

    /// 큰 거리 숫자(12-07 결정 · 맥 4392df11 · 안드로이드 ece57fd4 와 같은 뜻): 판 중 앱을 다시 켜면 새 엔진은 출발선부터라 판 그림의
    /// 큰 숫자가 엔진 거리(16 m), 진행 카드 · 결과 카드는 서버 거리(38 m)였다. 큰 숫자도 '내 거리'(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종).
    /// ★ 기준선: 같은 판 · 같은 엔진 · 같은 시각에 **서버 거리만 다른** 두 판 — 큰 숫자 자리(오른쪽 위)만 달라야 한다(엔진 거리를 그리면
    /// 두 그림이 똑같다). 결과도 같다 — 엔진 없는 끝난 판(다시 켠 앱이 받은 끝난 판)의 큰 숫자 = 결과 카드의 서버 최종.
    @Test("큰 거리 숫자 = 서버 거리: 다시 켠 판 · 결과(기준선: 서버 거리만 다른 두 판 — 큰 숫자 자리만 갈린다)", arguments: HDRScheme.allCases)
    func bigDistanceIsTheServerDistance(mode: HDRScheme) throws {
        var hosts: [String] = []
        var stores: [HillDuelStore] = []
        defer {
            for store in stores { store.reset() }
            for host in hosts { MobileStubURLProtocol.unregister(host: host) }
        }
        func make(_ label: String, advance: Double, _ state: (Double) -> String) throws -> (store: HillDuelStore, clock: HDPClock) {
            let clock = HDPClock()
            let (store, server, _) = hdpMake("render-\(label)-\(mode.rawValue)", clock: clock)
            hosts.append(server.host)
            stores.append(store)
            store.applyState(try hdpDecode(HillDuelStatePayload.self, state(clock.wallMs)))
            clock.advance(advance)
            for _ in 0..<4 { store.catchUpEngine(at: clock.up) }
            return (store, clock)
        }
        /// 출발 2초 뒤에 다시 켠 앱(새 스토어 · 새 엔진) — 서버에는 `meDist` m 가 적혀 있다. 0.5초 더 흘려 엔진을 따라잡힌다.
        func resumed(_ label: String, meDist: Int) throws -> (store: HillDuelStore, clock: HDPClock) {
            try make(label, advance: 0.5) { now in
                hdpStateJSON(nowMs: now, startMs: now - 2_000, stake: 5, meSeq: meDist > 0 ? 9 : 1, meDist: meDist, frames: false)
            }
        }
        func finished(_ label: String, finalMe: Int) throws -> (store: HillDuelStore, clock: HDPClock) {
            try make(label, advance: 0) { now in
                hdpStateJSON(status: "finished", nowMs: now, startMs: now - 90_000, stake: 5, meSeq: 30, meDist: finalMe, opDist: 1_000,
                             opGoalMs: now - 4_000, result: "opponent_win", winner: hdpPeer, reason: "goal", finalMe: finalMe,
                             finalOp: 1_000, frames: false)
            }
        }
        func model(_ s: (store: HillDuelStore, clock: HDPClock)) -> GamesHillDuelMatchModel {
            GamesHillDuelMatchModel.make(s.store, now: s.clock.up, myCharacter: "aing")
        }
        // 큰 숫자 자리: 논리 좌표 오른쪽 위(글자 끝 x 282 · 가운데 y 25 — 숫자 25pt · 그림자 한 겹) → 판 그림 칸 좌표.
        let t = MiniGameProjection(container: hdrStageSize, logicalSize: MiniGameCanvas.logicalSize)
        let hud = CGRect(x: t.origin.x + 160 * t.scale, y: t.origin.y, width: 132 * t.scale, height: 42 * t.scale)
        func onlyNumber(_ a: HDRImage, _ b: HDRImage, _ what: String) {
            let diff = hdrDiff(a, b)
            #expect(diff.count > 80, "\(what): 서버 거리만 다른 두 판의 큰 숫자가 같다 — 엔진 거리를 그린다(갈린 \(diff.count))")
            let outside = diff.filter { !hud.contains(CGPoint(x: $0.x, y: $0.y)) }
            #expect(outside.isEmpty, "\(what): 큰 숫자 자리 밖이 달라졌다(\(outside.count)) — 이 비교가 숫자만 재지 않는다")
        }

        let fresh = try resumed("bignum-fresh", meDist: 0)
        let revived = try resumed("bignum-revived", meDist: 38)
        let engine = try #require(revived.store.game).score
        #expect(engine < 38, "★ 기준선: 다시 켠 엔진(\(engine) m)이 서버 거리(38 m)보다 짧지 않다 — 이 장면이 결함을 재지 못한다")
        #expect(try #require(fresh.store.game).score == engine, "두 판의 엔진이 같은 자리가 아니다")
        let shown = model(revived)
        #expect(shown.shot.screen == .playing && shown.shot.myDistance == 38, "진행 카드 값이 서버 거리가 아니다(\(shown.shot.myDistance))")
        #expect(model(fresh).shot.myDistance == engine)
        onlyNumber(try hdrStage(shown), try hdrStage(model(fresh)), "다시 켠 판")
        hdrSave(try hdrBitmap(hdrPanel(shown, mode), "resumed"), "15-resumed-server-distance-\(mode.rawValue)")

        // 결과(서버 최종): 엔진 없는 끝난 판 — 결과 카드의 712 m 가 판 그림 큰 숫자에도 선다(★ 기준선 = 서버 최종 0 m 판).
        let won = try finished("bignum-final", finalMe: 712)
        let zero = try finished("bignum-zero", finalMe: 0)
        #expect(won.store.game == nil, "끝난 판을 받은 다시 켠 앱에 엔진이 섰다 — 결과 장면이 엔진 없는 판을 재지 못한다")
        let final = model(won)
        #expect(final.shot.screen == .finished && final.shot.myDistance == 712)
        onlyNumber(try hdrStage(final), try hdrStage(model(zero)), "결과")
        hdrSave(try hdrBitmap(hdrPanel(final, mode), "result"), "16-result-server-final-\(mode.rawValue)")
    }

    /// 판 끝(12-07 결정 G1 · 맥 9c0a5c82 와 같은 코어): 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다 — 끝난 뒤 3초를 흘려도(폰 판
    /// 화면이 매 장 엔진 · 유령을 미는 길 그대로 · 상대 방송도 계속 와도) 판 몸통 그림이 한 픽셀도 안 바뀐다.
    /// ★ 기준선: 끝나기 전 같은 3초는 그림이 바뀐다(차 · 땅 · 시계 · 유령).
    @Test("판 끝: 결과 카드 뒤 판 그림 · 남은 시간이 멈춘다(기준선: 끝나기 전 같은 3초는 그림이 바뀐다)", arguments: HDRScheme.allCases)
    func finishedBoardStandsStill(mode: HDRScheme) throws {
        let race = try HDRRace("freeze-\(mode.rawValue)", myGasAfter: 0, opponentGasAfter: 0.4)
        defer { race.finish() }
        race.run(to: 17)
        let before = try HDRImage(try hdrBitmap(hdrPanel(race.model, mode), "freeze-17"))
        race.run(to: 20)
        let live = race.model
        let moving = hdrDiff(before, try HDRImage(try hdrBitmap(hdrPanel(live, mode), "freeze-20"))).count
        #expect(moving > 2_000, "★ 기준선: 끝나기 전 3초인데 그림이 거의 안 바뀌었다(갈린 \(moving))")
        #expect(live.shot.screen == .playing && !live.shot.waitingForResult)
        let nowMs = race.clock.wallMs
        race.store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 20_000, stake: 5, meSeq: 99, meDist: live.shot.myDistance,
            opDist: live.shot.opponentDistance, result: "challenger_win", winner: hdpMe, reason: "resign",
            finalMe: live.shot.myDistance, finalOp: live.shot.opponentDistance, frames: false)))
        let done = race.model
        #expect(done.shot.screen == .finished)
        let atEnd = try hdrBitmap(hdrPanel(done, mode), "freeze-end")
        hdrSave(atEnd, "17-finished-board-stands-still-\(mode.rawValue)")
        race.run(to: 23)
        let later = race.model
        #expect(later.shot == done.shot && later.ghost == done.ghost && later.game.tick == done.game.tick, "끝난 뒤 3초에 한 장이 바뀌었다")
        let drift = hdrDiff(try HDRImage(atEnd), try HDRImage(try hdrBitmap(hdrPanel(later, mode), "freeze-23"))).count
        #expect(drift == 0, "끝난 뒤 3초에 결과 카드 뒤 판 그림 · 시계가 움직였다(갈린 \(drift))")
    }

    /// 다시 켠 판(12-07 결정 G2): 출발 30초가 지나 다시 켠 앱은 다시 켠 자리(서버 거리)에서 멈춘다 — 판정 알약 · 결과 까닭이 '커피가
    /// 떨어졌어요' 대신 '앱을 다시 켜서 이 판은 여기서 멈췄어요'. ★ 기준선: 같은 장에서 '다시 켜서 멈춤'만 끈 그림(커피 글) — 알약은
    /// 판 그림 아래만 갈린다 · 결과 겹은 까닭 줄이 갈린다(겹이 한 장의 값을 카드로 넘긴다).
    @Test("다시 켠 판: 판정 알약 · 결과 까닭이 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(기준선: 같은 장의 커피 글)", arguments: HDRScheme.allCases)
    func relaunchStoppedLine(mode: HDRScheme) throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("render-relaunch-\(mode.rawValue)", clock: clock)
        defer { store.reset(); MobileStubURLProtocol.unregister(host: server.host) }
        let nowMs = clock.wallMs
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: nowMs, startMs: nowMs - 40_000, stake: 5, meSeq: 9, meDist: 120, opDist: 260, frames: false)))
        var model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing")
        for _ in 0..<30 { model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing") }
        #expect(model.shot.stoppedByRelaunch && model.shot.waitingForResult && model.shot.myStatus == .outOfCoffee && model.shot.myDistance == 120)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "relaunch"), "18-relaunch-stopped-\(mode.rawValue)")
        let pill = hdrDiff(try hdrStage(model), try hdrStage(model) { $0.stoppedByRelaunch = false })
        #expect(pill.count > 200 && pill.allSatisfy { $0.y > hdrStageSize.height / 2 }, "알약 글이 판 그림 아래에서만 바뀌어야 한다(\(pill.count))")

        // 결과(둘 다 커피 끝 — fuel): 까닭 줄이 같은 글.
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 40_000, stake: 5, meSeq: 10, meDist: 120, opDist: 260,
            meOutMs: nowMs - 500, opOutMs: nowMs - 200, result: "opponent_win", winner: hdpPeer, reason: "fuel",
            finalMe: 120, finalOp: 260, frames: false)))
        let done = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing")
        #expect(done.shot.screen == .finished && done.shot.stoppedByRelaunch && done.shot.myDistance == 120 && done.endReason == .fuel)
        hdrSave(try hdrBitmap(hdrPanel(done, mode), "relaunch-result"), "19-relaunch-stopped-result-\(mode.rawValue)")
        func layer(_ m: GamesHillDuelMatchModel) throws -> HDRImage {
            try HDRImage(try hdrBitmap(GamesHillDuelResultLayer(model: m, onBack: {})
                .frame(width: hdrStageSize.width, height: hdrStageSize.height)
                .background(mode.background)
                .environment(\.colorScheme, mode.scheme), "relaunch-layer"))
        }
        var coffee = done
        coffee.shot.stoppedByRelaunch = false
        // (카드 폭은 까닭 줄 길이를 따라 바뀐다 — 갈린 자리는 재지 않고 수만 잰다. 글은 19번 그림으로 직접 본다.)
        let reason = hdrDiff(try layer(done), try layer(coffee))
        #expect(reason.count > 100, "결과 까닭 줄이 다시 켬 글로 안 바뀌었다(\(reason.count))")
    }

    /// 없으면(12-07 안드로이드 검토 999383cb — 폰 시험이 이 자리를 안 쟀다): 유령이 판 오른쪽 끝에 걸려 있으면 이름표만 판 안에 가두고
    /// 칩을 그 오른쪽에 붙이면 칩이 판 밖으로 잘린다. 이름표 + 칩 **묶음**을 가둬야 칩이 온전히 선다(`drawGhost` 의 group). 긴 이름으로
    /// 판 가운데와 오른쪽 끝에서 칩이 더한 유령 색(칩 바탕) 픽셀을 견준다 — 끝에서도 가운데만큼 서고, 유령 색은 판 안에서 끝난다.
    /// ★ 기준선: 오른쪽 끝 자리는 정말 판 끝이다 — 가운데에서 잰 묶음 폭의 절반을 유령 자리에 더하면 판 폭을 넘는다.
    @Test("유령 이름표 + 칩: 판 오른쪽 끝에서도 판 안에 온전히(기준선: 묶음 반폭을 더하면 판 밖인 자리)", arguments: HDRScheme.allCases)
    func ghostNameTagAndChipStayWholeAtTheRightEdge(mode: HDRScheme) throws {
        var game = HillGame(seed: hdrSeed, mode: .duelStandard)
        game.action()
        for _ in 0..<240 { game.step() }
        let frame = GamesHillFrame(game: game)
        let size = hdrStageSize
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        func pose(_ sx: CGFloat) -> HillDuelGhost.Pose {
            HillDuelGhost.Pose(x: Double(frame.camX + (sx - CGFloat(HillGame.screenAnchorX)) / frame.ppm), y: Double(frame.cy),
                               angle: 0, status: .running, distance: 300)
        }
        let gold = { (c: (r: Int, g: Int, b: Int)) in hdrNear(c, 0xFFC978, tolerance: 40) }
        func boardBitmap(_ sx: CGFloat, _ status: HillGame.DuelStatus?) throws -> NSBitmapImageRep {
            let view = Canvas(rendersAsynchronously: false) { context, size in
                GamesHillDuelDrawing.draw(&context, size: size, game: game, goal: 1_000, ghost: pose(sx), ghostName: "아주긴이름을가진상대",
                                          ghostStale: false, ghostStatus: status, mascot: nil, shownDistance: 0)
            }
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, mode.scheme)
            return try hdrBitmap(view, "ghost-edge")
        }
        func board(_ sx: CGFloat, _ status: HillGame.DuelStatus?) throws -> HDRImage { try HDRImage(try boardBitmap(sx, status)) }
        // 이름표 줄(유령 위 1.85 m · 높이 16 논리 px)의 띠 — 판의 다른 금빛(해질녘 · 컵)을 섞지 않는다.
        let tagY = t.origin.y + (frame.sy(frame.cy) - 1.85 * frame.ppm) * t.scale
        let tagBand = CGRect(x: 0, y: tagY - 11 * t.scale, width: size.width, height: 22 * t.scale)
        func goldX(_ img: HDRImage) -> (min: Double, max: Double) {
            var lo = Double.infinity, hi = -Double.infinity
            let y0 = max(0, Int(tagBand.minY * 2)), y1 = min(img.height, Int(tagBand.maxY * 2))
            for y in y0..<y1 {
                for x in 0..<img.width where gold(img.rgb(x, y)) {
                    lo = min(lo, Double(x) / 2)
                    hi = max(hi, Double(x) / 2)
                }
            }
            return (lo, hi)
        }
        let middle: CGFloat = 170
        let edge = GamesHillDrawing.logicalWidth - 8
        let plainMiddle = try board(middle, nil), plainEdge = try board(edge, nil)
        for status in [HillGame.DuelStatus.finished, .outOfCoffee] {
            let chipMiddle = try board(middle, status), chipEdge = try board(edge, status)
            let gainMiddle = chipMiddle.count(gold) - plainMiddle.count(gold)
            let gainEdge = chipEdge.count(gold) - plainEdge.count(gold)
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
            if status == .outOfCoffee { hdrSave(try boardBitmap(edge, status), "20-ghost-chip-right-edge-\(mode.rawValue)") }
        }
    }

    // MARK: 12-07 결정 H1 · H4

    /// H5: 판돈 없는 받은 신청의 둘째 줄은 다른 대결 게임과 같게 '판돈 없이 · 42초 남음'(앞 물결 H1 의 '42초 남음'만을 바꿈). 판돈 5 카드와
    /// 견주면 둘째 줄 한 줄에서만 갈리고, 그 줄의 글자 잉크는 판돈 카드 줄의 절반 남짓이다(남은 초만이면 40% 아래 — 이 단언이 빨갛다).
    /// ★ 기준선: 판돈 5 카드는 같은 자리에 '판돈 5루비 · 이기면 +5 · 42초 남음'(더 긴 줄 — 같은 잉크면 이 단언이 빨갛다).
    @Test("H5 판돈 없는 받은 신청: 둘째 줄 '판돈 없이 · 42초 남음' — 같은 카드 키 · 둘째 줄만 갈린다(기준선: 판돈 5 카드의 긴 줄)", arguments: HDRScheme.allCases)
    func incomingFreeCard(mode: HDRScheme) throws {
        let now = 1_800_000_000_000.0
        func card(stake: Int) throws -> NSBitmapImageRep {
            let lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
                nowMs: now, incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdpPeer, name: "구름빵", expires: now + 42_000)],
                incomingStake: stake))
            let row = try #require(lobby.me?.incoming?.first)
            return try hdrBitmap(GamesHillDuelInviteCard(row: row, serverNowMs: now, canAccept: true, isWorking: false,
                                                         avatar: HDRAvatar(letter: "구"), onAccept: {}, onDecline: {})
                .padding(16)
                .frame(width: hdrPhoneWidth)
                .background(mode.background)
                .environment(\.colorScheme, mode.scheme), "invite-\(stake)")
        }
        let freeRep = try card(stake: 0)
        hdrSave(freeRep, "21-invite-free-\(mode.rawValue)")
        let free = try HDRImage(freeRep), paid = try HDRImage(try card(stake: 5))
        #expect(free.width == paid.width && free.height == paid.height, "판돈 없는 카드의 키가 다르다(둘째 줄이 빠졌거나 늘었다)")
        let diff = hdrDiff(free, paid)
        let top = diff.map(\.y).min() ?? 0, bottom = diff.map(\.y).max() ?? 0
        #expect(diff.count > 100 && bottom - top < 18, "둘째 줄 한 줄에서만 갈려야 한다(\(diff.count) · y \(top)~\(bottom))")
        // 그 줄의 글자 잉크(카드 바탕에서 먼 픽셀 · 사진 자리 32~76pt 오른쪽 글 칸만) — '판돈 없이 · 42초 남음'은 판돈 카드 줄의 40~85%
        // (남은 초만이면 40% 아래 · 판돈 카드와 같은 줄이면 85% 위).
        let surface = hdrHex(MobileThemePalette.surface, mode)
        let band = CGRect(x: 84, y: top - 2, width: hdrPhoneWidth - 84 - 32, height: bottom - top + 4)
        let inkFree = free.count(in: band) { !hdrNear($0, surface, tolerance: 40) }
        let inkPaid = paid.count(in: band) { !hdrNear($0, surface, tolerance: 40) }
        #expect(inkFree > 50, "판돈 없는 카드에 둘째 줄이 없다(\(inkFree))")
        #expect(Double(inkFree) > Double(inkPaid) * 0.4 && Double(inkFree) < Double(inkPaid) * 0.85,
                "판돈 없는 카드의 둘째 줄이 '판돈 없이 · 42초 남음' 길이가 아니다 — 잉크 \(inkFree) / 판돈 카드 \(inkPaid)")
    }

    /// H4: 3분이 지나 판정을 기다리는 사이 다시 켠 앱 — 판정 알약은 3분 끝 글(다시 켬 글 아님) · 시계 0:00. 판 그림은 '3분 끝'(엔진이 아직
    /// 달리는 중인 3분 끝 장)과 한 픽셀도 안 갈린다. ★ 기준선: 같은 장의 '다시 켜서 멈춤' 알약은 판 그림 아래에서 갈린다.
    @Test("H4 3분 뒤 다시 켠 판: 판정 알약이 3분 끝 글(기준선: 같은 장의 '앱을 다시 켜서…' 알약)", arguments: HDRScheme.allCases)
    func relaunchAfterTimeUpPill(mode: HDRScheme) throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("render-h4-\(mode.rawValue)", clock: clock)
        defer { store.reset(); MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 181_000, stake: 5, meSeq: 60, meDist: 640, opDist: 700, frames: false)))
        var model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing")
        for _ in 0..<30 { model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: "aing") }
        #expect(model.shot.relaunchedAfterTimeUp && model.shot.waitingForResult && model.shot.remainingSeconds == 0 && model.shot.myDistance == 640)
        hdrSave(try hdrBitmap(hdrPanel(model, mode), "relaunch-after-time-up"), "22-relaunch-after-time-up-\(mode.rawValue)")
        let stage = try hdrStage(model)
        let timeUp = try hdrStage(model) { $0.relaunchedAfterTimeUp = false; $0.myStatus = .running }
        #expect(hdrDiff(stage, timeUp).isEmpty, "알약이 3분 끝 장과 다르다")
        let relaunch = hdrDiff(stage, try hdrStage(model) { $0.relaunchedAfterTimeUp = false; $0.stoppedByRelaunch = true })
        #expect(relaunch.count > 200 && relaunch.allSatisfy { $0.y > hdrStageSize.height / 2 },
                "★ 기준선: 다시 켬 알약은 판 그림 아래에서 갈린다(\(relaunch.count))")
    }
}

/// 폰 판 화면 한 장(판 화면과 같은 열 · 같은 여백 — 위 4 · 옆 16, 위에서부터 놓인다). 높이는 내비 막대 아래 쓸 수 있는 자리.
@MainActor
private func hdrScreen<Extra: View>(_ model: GamesHillDuelMatchModel, width: CGFloat, height: CGFloat, mode: HDRScheme,
                                    @ViewBuilder extra: () -> Extra) -> some View {
    GamesHillDuelMatchColumn(model: model, width: width - 32, onPedal: { _, _ in }, onRelease: {}, onBack: {}, extra: extra)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .frame(width: width, height: height, alignment: .top)
        .background(mode.background)
        .environment(\.colorScheme, mode.scheme)
}
