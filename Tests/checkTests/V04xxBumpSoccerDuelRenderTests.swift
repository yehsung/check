import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 박치기 축구 1:1 렌더(맥 판 창 888×470 @2x · 대기창은 0.4.7 공용 틀 820×600) — 신청 · 대기방 · 준비 · 느린 연결 · 판 해질녘 · 판 밤 ·
// 골! · 가림막 · 결과(정산 · 무효).
// 장면은 진짜 스토어 둘 + 가짜 서버 + 메모리 채널로 세운다(왕복 시험과 같은 받침). 단언은 **값 하나만 다른 장면**과 맞댄다.
// PNG 는 `CHECK_BUMP_SOCCER_DUEL_RENDER_DIR`, 그림(시안 sprites)은 `CHECK_BUMP_SOCCER_ART_DIR` 에서 주입(없으면 벡터).

private struct BSVError: Error { let what: String }

private func bsvArt() -> BumpSoccerArt {
    if let dir = ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_ART_DIR"] {
        return BumpSoccerArt(cacheDirectory: URL(fileURLWithPath: dir, isDirectory: true), readsCache: true, usesNetwork: false)
    }
    return BumpSoccerArt(cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("bsv-no-art-\(UUID().uuidString)"),
                         readsCache: false, usesNetwork: false)
}

private func bsvSave(_ rep: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_BUMP_SOCCER_DUEL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("bump-soccer-mac-duel")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// sRGB 8비트 픽셀(좌표 pt · 위 → 아래).
private struct BSVPixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ rep: NSBitmapImageRep) throws {
        guard let cg = rep.cgImage else { throw BSVError(what: "cgImage") }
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
        guard ok else { throw BSVError(what: "context") }
        bytes = buffer
    }

    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    private func range(_ rect: CGRect) -> (Int, Int, Int, Int) {
        (max(0, Int(rect.minX * 2)), min(width, Int(rect.maxX * 2)), max(0, Int(rect.minY * 2)), min(height, Int(rect.maxY * 2)))
    }

    func count(in rect: CGRect, _ match: ((Int, Int, Int)) -> Bool) -> Int {
        let (x0, x1, y0, y1) = range(rect)
        var n = 0
        for y in y0..<max(y0, y1) { for x in x0..<max(x0, x1) where match(rgb(x, y)) { n += 1 } }
        return n
    }

    func luma(in rect: CGRect) -> Double {
        let (x0, x1, y0, y1) = range(rect)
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

    /// 두 그림에서 갈린 픽셀 수(채널 합 차 > 24).
    func diff(_ other: BSVPixels, in rect: CGRect) -> Int {
        guard width == other.width, height == other.height else { return -1 }
        let (x0, x1, y0, y1) = range(rect)
        var n = 0
        for y in y0..<max(y0, y1) {
            for x in x0..<max(x0, x1) {
                let a = rgb(x, y), b = other.rgb(x, y)
                if abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2) > 24 { n += 1 }
            }
        }
        return n
    }

    var all: CGRect { CGRect(x: 0, y: 0, width: CGFloat(width) / 2, height: CGFloat(height) / 2) }
}

/// 판 한 판(가짜 서버 · 진짜 스토어 둘 · 메모리 채널). A = 이 창 주인(신청자).
@MainActor
private final class BSVRace {
    let clock = BSDClock()
    let server: BSDServer
    let hub = MemoryLockstepHub()
    let net: BSDDelivery
    let a: BumpSoccerDuelStore
    let b: BumpSoccerDuelStore
    /// B 의 가짜 서버 이름(시험이 B 의 요청만 갈라 막을 때).
    let hostB: String
    private var step = 0

    init(_ label: String, seed: Int64 = 20_261_207, lag: Int = 1, liveTicks: Int = 7_200) async throws {
        server = BSDServer(clock: clock, seed: seed, liveTicks: liveTicks)
        net = BSDDelivery(hub: hub, lag: lag)
        (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(label)a")
        (b, _, hostB) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(label)b")
        try await bsdAcceptedPair(server, a: a, b: b)
    }

    /// `until` 이 참이 될 때까지(또는 `steps` 걸음) 1/30초씩. `bActive` 거짓이면 B 앱이 멈춘다.
    @discardableResult
    func run(steps: Int, kicks: [Bool] = [true, true], bots: Bool = true, bActive: Bool = true,
             until: (() -> Bool)? = nil) async -> Bool {
        for _ in 0..<steps {
            for (i, store) in [a, b].enumerated() where i == 0 || bActive {
                if bots { bsdBot(store, step: step, kicks: kicks[i]) }
                store.tick()
            }
            net.step()
            await bsdSettle(server, [a, b])
            step += 1
            if let until, until() { return true }
            clock.advance(1.0 / 30)
        }
        return until?() ?? false
    }

    func finish() {
        a.reset()
        b.reset()
    }
}

/// 같은 홀짝(A 가 오른쪽 자리)에서 해질녘 · 밤이 되는 씨앗.
private func bsvSeed(_ backdrop: BumpSoccerBackdrop) -> Int64 {
    var seed: Int64 = 20_261_207
    while BumpSoccerBackdrop.duel(seed: seed) != backdrop { seed += 2 }
    return seed
}

@MainActor
private func bsvPanel(_ store: BumpSoccerDuelStore?, model: BumpSoccerPracticeModel? = nil, art: BumpSoccerArt,
                      players: BumpSoccerPlayers, _ name: String?) throws -> BSVPixels {
    let me = ChessPlayerFace(name: "도전자", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
    let practice = model ?? BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bsv-panel"))
    let view = BumpSoccerPanel(model: practice, me: { me }, art: art, players: players, duel: store)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
    guard let rep = CheckRenderSettle.bitmap(view, scale: 2) else { throw BSVError(what: "panel \(name ?? "-")") }
    if let name { bsvSave(rep, name) }
    return try BSVPixels(rep)
}

@MainActor
@Suite("박치기 축구 1:1 렌더 — 신청 · 대기방 · 준비 · 느린 연결 · 해질녘 · 밤 · 골! · 가림막 · 결과", .serialized)
struct V04xxBumpSoccerDuelRenderTests {
    private var canvas: CGRect { BumpSoccerWindowLayout.canvasRect }
    /// 대기창(0.4.7 · 820×600) 왼쪽 칸(나) — 그림 띠 아래(받은 · 보낸 신청 · 연습).
    private var lobbyMineBelowBand: CGRect { CGRect(x: 18, y: 52 + 4 + 132, width: 383, height: 600 - 188) }
    /// 대기창 왼쪽 칸 그림 띠.
    private var lobbyBand: CGRect { CGRect(x: 18, y: 56, width: 383, height: 132) }
    /// 대기창 오른쪽 칸(상대 — 기다리는 방 · 상대 고르기).
    private var lobbyOthers: CGRect { CGRect(x: 419, y: 52, width: 383, height: 548) }

    /// 신청: 팝오버 배너(높이 예산 92pt 안) · 대기창 받은 신청 줄. 기준선 = 같은 로비에서 받은 신청만 뺀 그림.
    @Test("신청 — 팝오버 배너 · 대기창 받은 신청 줄(기준선: 신청 없음)", .gomokuDefaultsCleanup)
    func invite() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let saved = (DuelRoomsHub.store, BumpSoccerDuelSlot.isOpen)
        defer { DuelRoomsHub.store = saved.0; BumpSoccerDuelSlot.isOpen = saved.1 }
        DuelRoomsHub.store = nil
        BumpSoccerDuelSlot.isOpen = { true }
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserA, label: "rv-inv-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserB, label: "rv-inv-b")
        await a.refreshDoor(force: true)
        await b.refreshDoor(force: true)
        await b.loadLobby(users: true)
        let without = try bsvPanel(b, art: art, players: players, nil)
        await a.challenge(userID: bsdUserB)
        await b.loadLobby(users: true)
        let row = try #require(b.visibleInvites.first)
        guard let banner = CheckRenderSettle.bitmap(
            BumpSoccerInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {})
                .frame(width: CheckMenuView.contentColumnWidth)
                .padding(8)
                .background(Color(red: 0.11, green: 0.12, blue: 0.15))
                .environment(\.colorScheme, .dark), scale: 2) else { throw BSVError(what: "banner") }
        bsvSave(banner, "01-invite-banner")
        let bannerHeight = Double(banner.pixelsHigh) / 2 - 16
        #expect(bannerHeight <= Double(CheckMenuView.bumpSoccerInviteBannerHeight) + 1,
                "배너가 \(bannerHeight)pt — 팝오버 높이 예산(\(CheckMenuView.bumpSoccerInviteBannerHeight)pt)을 넘는다")
        let with = try bsvPanel(b, art: art, players: players, "02-invite-lobby")
        #expect(with.width == 1_640 && with.height == 1_200, "대기창이 820×600 @2x 가 아니다(\(with.width)×\(with.height))")
        let d = with.diff(without, in: lobbyMineBelowBand)
        print("[박치기 1:1 렌더] 받은 신청 줄 갈린 픽셀 \(d)")
        #expect(d > 1_500, "받은 신청 줄이 대기창 왼쪽 칸에 안 그려졌다(갈린 픽셀 \(d))")
        // 그림 띠(전적 · 루비)와 오른쪽 칸(상대)은 그대로 — 받은 신청은 왼쪽 칸 띠 아래에만 선다(연습 카드는 그 아래로 내려간다 — §3 칸 차례).
        #expect(with.diff(without, in: lobbyBand) < 200, "받은 신청이 그림 띠를 건드렸다")
        #expect(with.diff(without, in: lobbyOthers) < 200, "받은 신청이 상대 칸을 건드렸다")
        a.reset()
        b.reset()
    }

    /// 대기방: 문이 열린 방 스토어면 대기창 오른쪽 칸 맨 위에 '기다리는 방' 칸 · 방 줄(사진) — 탭 없이 상대 고르기 위에.
    /// 기준선 = 방 스토어 문 닫힘(상대 고르기만).
    @Test("대기방 — 대기창 오른쪽 칸 맨 위 '기다리는 방'(방 셋) · 기준선: 방 문 닫힘", .gomokuDefaultsCleanup)
    func rooms() async throws {
        let saved = (DuelRoomsHub.store, BumpSoccerDuelSlot.isOpen)
        defer { DuelRoomsHub.store = saved.0; BumpSoccerDuelSlot.isOpen = saved.1 }
        BumpSoccerDuelSlot.isOpen = { true }
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserB, label: "rv-rooms")
        await b.refreshDoor(force: true)
        await b.loadLobby(users: true)
        func roomStore(door: Bool) -> DuelRoomStore {
            let store = DuelRoomStore(clock: { Date(timeIntervalSince1970: clock.wall) })
            store.doorOpen = door
            let now = clock.wall * 1_000
            store.rooms[.bumpSoccer] = [
                DuelRoom(id: "00000000-0000-4000-8000-000000000b11", game: .bumpSoccer, stake: 0, createdMs: now - 120_000,
                         host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000111", displayName: "민수", character: "fox")),
                DuelRoom(id: "00000000-0000-4000-8000-000000000b12", game: .bumpSoccer, stake: 0, createdMs: now - 12_000,
                         host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000112", displayName: "서연", character: "ghost")),
                DuelRoom(id: "00000000-0000-4000-8000-000000000b13", game: .bumpSoccer, stake: 0, createdMs: now - 420_000,
                         host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000113", displayName: "준호", character: "squirrel")),
            ]
            store.loadedGames.insert(.bumpSoccer)
            store.rubyBalanceSource = { 42 }
            return store
        }
        let art = bsvArt(), players = BumpSoccerFaces.players()
        DuelRoomsHub.store = roomStore(door: false)
        let closed = try bsvPanel(b, art: art, players: players, nil)
        DuelRoomsHub.store = roomStore(door: true)
        // 창 전체(대기창 — 왼쪽 나 · 오른쪽 기다리는 방 + 상대 고르기).
        let open = try bsvPanel(b, art: art, players: players, "03-rooms-window")
        let d = open.diff(closed, in: lobbyOthers)
        print("[박치기 1:1 렌더] 기다리는 방 칸 갈린 픽셀 \(d)")
        #expect(d > 3_000, "방 문을 열어도 오른쪽 칸이 그대로다('기다리는 방' 칸이 안 섰다 · \(d))")
        #expect(open.diff(closed, in: lobbyBand) < 200, "방 칸이 왼쪽 칸(나)을 건드렸다")
        b.reset()
    }

    /// 준비(핑 · 상대 준비) → 느린 연결 카드. 기준선 = 같은 판의 준비 화면(카드 없음).
    @Test("준비 화면 · 느린 연결 경고 카드(왕복 > 300ms) — 기준선: 준비 화면", .gomokuDefaultsCleanup)
    func waitingAndSlowLink() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-slow", lag: 7)
        #expect(race.a.screen == .waiting)
        let waiting = try bsvPanel(race.a, art: art, players: players, "04-waiting")
        let slow = await race.run(steps: 30 * 6, bots: false, until: { race.a.screen == .slowLink && race.b.screen == .slowLink })
        #expect(slow, "느린 연결 카드가 안 섰다")
        race.b.answerSlowLink(continuePlay: true)
        await race.run(steps: 20, bots: false, until: { race.a.match?.slowLink?.opponent == "ok" })
        let card = try bsvPanel(race.a, art: art, players: players, "05-slow-link")
        let d = card.diff(waiting, in: canvas)
        print("[박치기 1:1 렌더] 느린 연결 카드 갈린 픽셀 \(d)")
        #expect(d > 8_000, "느린 연결 카드가 판 위에 안 섰다(\(d))")
        // 카드의 [계속] 단추(연보라 #BAA3FF 언저리)가 캔버스 아래쪽 절반에 있다.
        let lilac = { (c: (Int, Int, Int)) in abs(c.0 - 0xBA) < 40 && abs(c.1 - 0xA3) < 40 && c.2 > 200 && c.2 - c.1 > 50 }
        let lower = CGRect(x: canvas.minX, y: canvas.midY, width: canvas.width, height: canvas.height / 2)
        #expect(card.count(in: lower, lilac) > waiting.count(in: lower, lilac) + 300, "[계속] 단추가 안 보인다")
        race.finish()
    }

    /// 판 해질녘 · 밤: 같은 홀짝(A 오른쪽 자리) · 판 씨앗만 다르다 → 하늘만 갈린다(밤이 더 어둡다). 나는 늘 화면 왼쪽.
    @Test("판 — 해질녘 · 밤(판 씨앗) · 나는 늘 왼쪽(자리 R 이어도)", .gomokuDefaultsCleanup)
    func playingDuskAndNight() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        var sky: [BumpSoccerBackdrop: Double] = [:]
        for (backdrop, name) in [(BumpSoccerBackdrop.dusk, "06-playing-dusk"), (.night, "07-playing-night")] {
            let seed = bsvSeed(backdrop)
            let race = try await BSVRace("rv-\(backdrop.rawValue)", seed: seed)
            #expect(race.a.match?.backdrop == backdrop && race.a.match?.seat == .right)
            await race.run(steps: 30 * 7, until: { (race.a.matchSeconds(at: race.clock.up) ?? -9) > 3 })
            #expect(race.a.screen == .playing)
            let px = try bsvPanel(race.a, art: art, players: players, name)
            sky[backdrop] = px.luma(in: CGRect(x: canvas.minX + 10, y: canvas.minY + 10, width: canvas.width - 20, height: 90))
            // 나(엔진 R 몸)는 화면 왼쪽 자리로 뒤집혀 그려진다(x → 292 − x).
            let picture = try #require(race.a.picture(at: race.clock.up))
            let engine = try #require(race.a.session?.engine)
            let u = Double(BumpSoccerConst.unit)
            #expect(abs(picture.pose.leftX - (292 - Double(engine.bodyR.x) / u)) < 0.001, "내 몸이 화면 왼쪽 자리로 안 뒤집혔다")
            race.finish()
        }
        let dusk = try #require(sky[.dusk]), night = try #require(sky[.night])
        print("[박치기 1:1 렌더] 하늘 밝기 해질녘 \(dusk) · 밤 \(night)")
        #expect(dusk > night + 0.03, "해질녘 · 밤이 갈리지 않는다(\(dusk) · \(night))")
    }

    /// 판 중 아래 두 칸(12-07 K5): 판 아래 줄은 비고(조작 안내는 오른쪽 아래 칸 하나 — 같은 글 두 번 금지) · 오른쪽 아래 칸은
    /// '1:1 · 판돈 없이'(머리 칩과 같은 글)가 아니라 연습과 같은 키 모양 조작 안내 · 상대 카드 작은 글자는 상대 기기.
    /// 기준선 = 같은 창의 연습 판(판 아래 줄에 키 모양 안내가 있다).
    @Test("판 중 조작 안내는 오른쪽 아래 칸 하나(키 모양) · 판 아래 줄 비움 · 상대 카드 = 상대 기기 — 기준선: 연습 판", .gomokuDefaultsCleanup)
    func playingControlGuideOnce() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-guide", seed: bsvSeed(.dusk))
        await race.run(steps: 30 * 7, until: { (race.a.matchSeconds(at: race.clock.up) ?? -9) > 3 })
        #expect(race.a.screen == .playing)
        #expect(race.a.match?.opponentPlatform == "mac", "상대 기기를 state 에서 못 읽었다")
        let duel = try bsvPanel(race.a, art: art, players: players, nil)
        let practice = BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bsv-guide"))
        practice.makeSeed = { 7 }
        practice.start(.normal)
        for _ in 0..<60 { practice.advance(nanoseconds: 25_000_000) }
        let prac = try bsvPanel(nil, model: practice, art: art, players: players, nil)
        let L = BumpSoccerWindowLayout.self
        let below = CGRect(x: canvas.minX, y: canvas.maxY + 2, width: canvas.width, height: L.controlRowHeight - 2)
        let ink = { (c: (Int, Int, Int)) in c.0 + c.1 + c.2 > 3 * 120 }
        let duelBelow = duel.count(in: below, ink), pracBelow = prac.count(in: below, ink)
        // 오른쪽 아래 칸 — 연습은 세기 안내 글, 1:1 은 키 모양(키 바탕 · 테가 글자보다 넓게 밝다).
        let box = CGRect(x: canvas.maxX + L.columnSpacing, y: canvas.minY + L.sideCardHeight + L.sideSpacing,
                         width: L.sideColumnWidth, height: L.actionRowHeight)
        // 키 바탕(흰 10% — 평균 밝기 ~68)은 칸 바탕(~48)보다 밝고 글자(~185)보다 어둡다.
        let keyFill = { (c: (Int, Int, Int)) in (c.0 + c.1 + c.2) / 3 > 58 && (c.0 + c.1 + c.2) / 3 < 82 }
        let duelKeys = duel.count(in: box.insetBy(dx: 6, dy: 6), keyFill), pracKeys = prac.count(in: box.insetBy(dx: 6, dy: 6), keyFill)
        print("[박치기 1:1 렌더] 판 아래 줄 글자 1:1 \(duelBelow) · 연습 \(pracBelow) · 오른쪽 아래 칸 키 바탕 1:1 \(duelKeys) · 연습 \(pracKeys)")
        #expect(pracBelow > 300, "기준선: 연습 판 아래 줄에 조작 안내가 없다(\(pracBelow))")
        #expect(duelBelow < 20, "1:1 판 아래 줄에 글이 남았다 — 조작 안내가 두 번(\(duelBelow))")
        #expect(duelKeys > pracKeys + 300, "오른쪽 아래 칸에 키 모양 조작 안내가 없다(\(duelKeys) vs \(pracKeys))")
        race.finish()
    }

    /// '골!' · 가림막 · 결과: 한 판에서. '골!' 기준선 = 같은 장에서 확정 골 표시만 뺀 그림.
    @Test("골!(확정 뒤) · 결과(정산) — 기준선: 같은 장에서 골 표시만 뺌", .gomokuDefaultsCleanup)
    func goalAndResult() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-goal", liveTicks: 1_800)
        let scored = await race.run(steps: 30 * 40, kicks: [false, true], until: {
            // 대표 장면은 보통 골('골!') — 자책골('자책골!')은 넘기고 다음 골을 기다린다.
            guard let p = race.a.picture(at: race.clock.up), let g = p.goal, race.a.goalFlash?.own == false else { return false }
            return g.since >= 24
        })
        #expect(scored, "골 장면을 못 잡았다")
        let goal = try bsvPanel(race.a, art: art, players: players, "08-goal")
        let flash = race.a.goalFlash
        race.a.goalFlash = nil
        let plain = try bsvPanel(race.a, art: art, players: players, nil)
        race.a.goalFlash = flash
        // '골!' 글자 · 별 고리는 캔버스 가운데(위 점수판 아래 ~ 잔디 위). 골문 불빛은 골문 쪽이라 이 상자 밖이다(전체의 ~40%).
        let center = CGRect(x: canvas.minX + 40, y: canvas.minY + 70, width: canvas.width - 80, height: 180)
        let d = goal.diff(plain, in: center)
        let all = goal.diff(plain, in: goal.all)
        let outside = goal.diff(plain, in: CGRect(x: 0, y: 0, width: canvas.minX - 4, height: goal.all.height))
            + goal.diff(plain, in: CGRect(x: canvas.maxX + 4, y: 0, width: goal.all.width - canvas.maxX - 4, height: goal.all.height))
        // '골!' 글자 칸(논리 146, 146 둘레 ±34 × ±20 — 판 그림을 캔버스에 맞춰 늘린 자리). 두 길 다 글자는 같은 벡터 글자다.
        let logical = BumpSoccerPainter.logicalSize
        let k = min(canvas.width / logical.width, canvas.height / logical.height)
        let ox = canvas.minX + (canvas.width - logical.width * k) / 2, oy = canvas.minY + (canvas.height - logical.height * k) / 2
        let word = CGRect(x: ox + 112 * k, y: oy + 126 * k, width: 68 * k, height: 40 * k)
        let dWord = goal.diff(plain, in: word)
        // 가운데 몫 기준은 길마다 다르다. 그림 폭죽(fx_goal2)은 큰 그림이라 가운데 몫이 ~62% 지만, 벡터 길(그림 없음)의 폭죽은 점 16개뿐이라
        // ~31% 다 — 골문 번쩍 · '뽀잉!' · 별 셋(가운데 상자 밖)은 두 길에서 같은 크기라 몫만 준다. 12-08 벡터 렌더 08-goal 을 직접 봤다:
        // '골!' 은 가운데에 또렷하다(크림 채움 · 연보라 테 30pt — 그림 길과 같은 글자). 그래서 벡터 '골!' 을 키우지 않고 벡터 길 기준을
        // 따로 둔다(0.25). 글자 자체는 두 길 모두 글자 칸 갈림으로 따로 잰다.
        let burstArt = art.sprites(for: race.a.match?.backdrop ?? .dusk).goalBurst != nil
        let share = burstArt ? 0.5 : 0.25
        print("[박치기 1:1 렌더] 골! 갈린 픽셀 가운데 \(d) · 전체 \(all) · 글자 칸 \(dWord) · 캔버스 밖 \(outside) · 폭죽 \(burstArt ? "그림" : "벡터")")
        #expect(d > 1_500, "'골!' 이 안 섰다(\(d))")
        #expect(dWord > 1_000, "'골!' 글자가 가운데 글자 칸에 안 섰다(\(dWord))")
        #expect(Double(d) >= Double(all) * share, "'골!' 이 가운데가 아닌 곳에 그려졌다(\(d)/\(all) · 기준 \(share))")
        #expect(outside == 0, "골 표시가 캔버스 밖(옆 카드 · 머리글)을 바꿨다(\(outside)) — 골 숫자는 확정 값이라 그대로여야 한다")

        await race.run(steps: 30 * 60, kicks: [false, true], until: { race.a.match?.isFinished == true && race.b.match?.isFinished == true })
        #expect(race.a.match?.isFinished == true)
        race.a.resultUnlocked = false
        let locked = try bsvPanel(race.a, art: art, players: players, nil)
        race.clock.advance(1.05)
        race.a.resultUnlocked = true
        let result = try bsvPanel(race.a, art: art, players: players, "09-result")
        let m = try #require(race.a.match)
        #expect(!m.isVoid && m.outcome != nil)
        // 결과 카드는 판을 덮는다(가운데 큰 글) · 단추가 살아나면 옆 열이 바뀐다.
        let side = CGRect(x: BumpSoccerWindowLayout.contentPadding, y: canvas.maxY - 40, width: canvas.minX - 30, height: 70)
        #expect(result.diff(locked, in: side) > 100, "결과 단추가 1초 뒤에도 살아나지 않았다")
        #expect(result.diff(plain, in: center) > 3_000, "결과 카드가 판 위에 안 섰다")
        race.finish()
    }

    /// 가림막: B 앱이 사라지면 두 화면 같이 멈춤 · N초. 기준선 = 같은 판 B 가 사라지기 직전.
    @Test("가림막 — 상대가 사라지면 판을 덮고 N초 · 기준선: 사라지기 직전", .gomokuDefaultsCleanup)
    func curtain() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-curtain", seed: bsvSeed(.dusk))
        await race.run(steps: 30 * 8, until: { (race.a.matchSeconds(at: race.clock.up) ?? -9) > 4 })
        let before = try bsvPanel(race.a, art: art, players: players, nil)
        let covered = await race.run(steps: 30 * 8, bActive: false, until: {
            race.a.waitLevel == .curtain && race.a.curtainSeconds(at: race.clock.up) <= 12
        })
        #expect(covered, "가림막이 안 섰다")
        let n = race.a.curtainSeconds(at: race.clock.up)
        let px = try bsvPanel(race.a, art: art, players: players, "10-curtain")
        let inner = canvas.insetBy(dx: 20, dy: 20)
        print("[박치기 1:1 렌더] 가림막 N \(n) · 밝기 \(before.luma(in: inner)) → \(px.luma(in: inner))")
        #expect(px.luma(in: inner) < before.luma(in: inner) - 0.08, "가림막이 판을 덮지 않는다")
        #expect((1...12).contains(n))
        race.finish()
    }

    /// 무효 결과: 머리 글 '무효' · 아래 줄 '무효 판은 전적에 남지 않아요'. 기준선 = 정산 결과와 머리 글 자리가 갈린다.
    @Test("결과 — 무효(두 보고 다름) 머리 글", .gomokuDefaultsCleanup)
    func voidResult() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-void", liveTicks: 240)
        race.server.tamperFinalOf = bsdUserB
        await race.run(steps: 30 * 30, until: { race.a.match?.isFinished == true && race.b.match?.isFinished == true })
        #expect(race.a.match?.isVoid == true)
        race.a.resultUnlocked = true
        let void = try bsvPanel(race.a, art: art, players: players, "11-result-void")
        let scene = BumpSoccerDuelStage.scene(store: race.a, now: race.clock.up)
        #expect(scene.result?.headline == "무효")
        // ★ 기준선: 같은 판을 무효가 아니게(머리 글만 바뀌게) 바꿔 그린다.
        var settled = try #require(race.a.match)
        settled.endReason = .golden
        race.a.match = settled
        let normal = try bsvPanel(race.a, art: art, players: players, nil)
        let d = void.diff(normal, in: canvas)
        print("[박치기 1:1 렌더] 무효 머리 글 갈린 픽셀 \(d)")
        #expect(d > 800, "무효 머리 글이 결과 카드에 안 섰다(\(d))")
        race.finish()
    }

    /// 내 최종 보고 뒤 다시 켠 앱(검토 12-07): 가운데 카드 '결과 확인 중…' · 기권 단추 꺼짐. 기준선 = 같은 스토어에서 최종 보고 깃발만 끈
    /// 그림('곧 시작해요' · 기권 켜짐). 이 앱은 세션이 없어 판 그림은 첫 장면이다.
    @Test("최종 보고 뒤 다시 켠 앱 — '결과 확인 중…' · 기권 꺼짐(기준선: 깃발만 끈 같은 판)", .gomokuDefaultsCleanup)
    func restartedAfterFinal() async throws {
        let art = bsvArt(), players = BumpSoccerFaces.players()
        let race = try await BSVRace("rv-fin", liveTicks: 240)
        let server = race.server
        GomokuStubProtocol.register(host: race.hostB) { [server] rpc, body, _ in
            let kind = ((try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any])?["p_kind"] as? String
            if rpc == "bump_soccer_report", kind == "final" { return GomokuStubProtocol.Reply(status: 503, body: "{}") }
            return server.handle(caller: bsdUserB, rpc: rpc, body: body)
        }
        let reported = await race.run(steps: 30 * 40, bots: false, until: {
            !server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "final").isEmpty
        })
        #expect(reported, "A 의 최종 보고가 안 나갔다")
        race.a.reset()
        race.clock.advance(6)
        let (revived, _, _) = bsdStore(server: server, clock: race.clock, hub: race.hub, userID: bsdUserA, label: "rv-fin-revived")
        revived.isWindowVisible = true
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await bsdSettle(server, [revived])
        #expect(revived.match?.meFinalSent == true && revived.session == nil && revived.screen == .waiting)
        #expect(revived.scoreUnknown)
        let unknownScene = BumpSoccerDuelStage.scene(store: revived, now: race.clock.up)
        #expect(unknownScene.scoreUnknown && unknownScene.clockText == "—", "점수판 · 시계가 '—' 가 아니다(\(unknownScene.clockText))")
        let checking = try bsvPanel(revived, art: art, players: players, "12-restart-result-checking")
        var plain = try #require(revived.match)
        plain.meFinalSent = false
        plain.startAtServerMs = nil
        revived.match = plain
        // ★ 기준선: 깃발을 끄고 시작 시각도 없는 같은 판(판이 서기 전) — '0:0' · 시계는 판 규칙의 판 시간(240걸음 = 0:02)이 맞다.
        //   시작한 판은 깃발과 상관없이 이 실행에 세션이 없으면 '—' 다(12-08 — lost_state 기권 답을 기다리는 앱도 '0:0 · 1:00' 이었다).
        #expect(!revived.scoreUnknown)
        let plainScene = BumpSoccerDuelStage.scene(store: revived, now: race.clock.up)
        #expect(!plainScene.scoreUnknown && plainScene.clockText == "0:02", "판이 서기 전 — \(plainScene.clockText)")
        let before = try bsvPanel(revived, art: art, players: players, nil)
        let L = BumpSoccerWindowLayout.self
        let card = CGRect(x: canvas.minX + 60, y: canvas.midY - 70, width: canvas.width - 120, height: 140)
        let resign = CGRect(x: L.contentPadding, y: canvas.minY + L.sideCardHeight + L.sideSpacing, width: L.sideColumnWidth,
                            height: L.actionRowHeight)
        let dCard = checking.diff(before, in: card), dResign = checking.diff(before, in: resign)
        print("[박치기 1:1 렌더] 결과 확인 중 — 카드 갈린 픽셀 \(dCard) · 기권 단추 \(dResign)")
        #expect(dCard > 1_000, "기다림 줄이 안 바뀌었다(\(dCard))")
        #expect(dResign > 300, "기권 단추가 안 꺼졌다(\(dResign))")
        // 점수판(캔버스 위 가운데) · 옆 카드 골 숫자는 '—' 로 바뀐다(12-07 K5) · 옆 카드 얼굴 · 이름은 그대로(렌더 흔들림 여유 200).
        let board = CGRect(x: canvas.midX - 40, y: canvas.minY + 6, width: 80, height: 30)
        let number = CGRect(x: L.contentPadding, y: canvas.minY + 196, width: L.sideColumnWidth, height: 80)
        let face = CGRect(x: L.contentPadding, y: canvas.minY, width: L.sideColumnWidth, height: 180)
        let dBoard = checking.diff(before, in: board), dNumber = checking.diff(before, in: number)
        print("[박치기 1:1 렌더] 모르는 점수 — 점수판 갈린 픽셀 \(dBoard) · 옆 카드 숫자 \(dNumber)")
        #expect(dBoard > 150, "점수판이 '—' 로 안 바뀌었다(\(dBoard))")
        #expect(dNumber > 300, "옆 카드 골 숫자가 '—' 로 안 바뀌었다(\(dNumber))")
        #expect(checking.diff(before, in: face) < 200)
        revived.reset()
        race.finish()
    }
}
