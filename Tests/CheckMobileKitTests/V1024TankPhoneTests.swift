import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 아잉 탱크 — 아이폰 혼자 판(폰 1.0.24). 판(구동기 · 시작 카드 · 이어하기) · 조작 띠(이동 막대 · 겨눔 막대 · 지뢰 단추) · 결과(그만두기 확정) ·
// 노출(폰 목록 · 딥링크 · 상금 줄 숨김) · 그림 주입 있음/없음 · 두 모드 렌더(구성 같음).
// PNG 는 `CHECK_TANK_RENDER_DIR`(없으면 임시 폴더)에 남긴다. 그림은 `CHECK_TANK_ART_DIR`(없으면 그림 있음 렌더는 건너뛴다).

private struct TPError: Error { let what: String }

@MainActor
private func tankController(checkpoint: Int = 1, best: Int = 0) -> GamesPlayController {
    let c = GamesPlayController(kind: .tank, seed: 42)
    c.tankStart = { GamesTankStart(checkpoint: checkpoint, best: best) }
    return c
}

/// 프레임을 n 번(60Hz).
@MainActor
private func run(_ c: GamesPlayController, frames: Int, from start: Date = Date(timeIntervalSince1970: 1_000_000)) -> Date {
    var t = start
    for _ in 0...frames {
        c.tick(at: t)
        t = t.addingTimeInterval(1.0 / 60)
    }
    return t
}

@Suite("아잉 탱크 폰 — 판 · 조작 · 결과")
@MainActor
struct V1024TankPhoneTests {
    @Test("폰 목록 · 딥링크 · 정지 표 · 상금 줄 — 탱크가 폰에 열렸다")
    func exposure() {
        #expect(MiniGameKind.phoneCases.contains(.tank))
        #expect(AingRoute.MiniGame(rawValue: "tank") == .tank)
        #expect(GamesMiniGamePausePolicy.quittingKeepsTheScore(.tank))
        #expect(GamesMiniGamePausePolicy.capApplies(.tank))
        #expect(!GamesMiniGameText.showsPrize(.tank))
        #expect(GamesMiniGameText.showsPrize(.tetris))
        #expect(GamesMiniGameText.howToPlay(.tank).contains(GamesTankText.controlHint))
        #expect(MeText.phonePlayableMacFirstGames.contains("tank"))
        #expect(GamesMiniGameHub.tankCheckpointKey(userID: "AbC-1") == "aing.minigame.tank.checkpoint.abc-1")
    }

    @Test("판 위 톡 = 시작(단추 밖 = 이어하기 · [처음부터] · 막히면 안 켬) · 놀이 중 톡은 아무것도 안 함")
    func tapStarts() {
        let c = tankController(checkpoint: 6)
        var started = 0
        c.onStarted = { started += 1 }
        #expect(!c.isPlaying)
        c.tap()
        #expect(c.isPlaying && c.tank.engine.stage == 6 && started == 1)
        let before = c.tank
        c.tap()
        #expect(c.tank == before && started == 1)

        let d = tankController(checkpoint: 11)
        d.tap(tankHit: .fromStart)
        #expect(d.isPlaying && d.tank.engine.stage == 1)
    }

    @Test("카드 단추 표 — 열린 자리가 있으면 둘(왼 처음부터 · 오른 N번째 판부터), 없으면 한 칸 · 화면 점 → 논리 점")
    func cardLayout() {
        let two = GamesTankCardLayout.buttonRects(checkpoint: 6)
        #expect(two.count == 2 && two[0].button == .fromStart && two[1].button == .fromCheckpoint)
        #expect(GamesTankCardLayout.hit(CGPoint(x: two[1].rect.midX, y: two[1].rect.midY), checkpoint: 6) == .fromCheckpoint)
        #expect(GamesTankCardLayout.hit(CGPoint(x: two[0].rect.midX, y: two[0].rect.midY), checkpoint: 6) == .fromStart)
        #expect(GamesTankCardLayout.hit(CGPoint(x: 2, y: 2), checkpoint: 6) == nil)
        #expect(GamesTankCardLayout.buttonRects(checkpoint: 1).count == 1)
        let card = CGRect(origin: GamesTankCardLayout.origin, size: GamesTankCardLayout.size)
        let board = CGRect(origin: GamesTankGeometry.boardOrigin, size: GamesTankGeometry.boardSize)
        #expect(board.contains(card))
        let p = GamesTankCardLayout.logical(CGPoint(x: 179, y: 100), canvasWidth: 358)
        #expect(abs(p.x - 146) < 0.01 && abs(p.y - 100 * 292 / 358) < 0.01)
    }

    @Test("이동 막대 — 30% 안은 멈춤 · 8방향 비트 · 떼면 멈춤 · 얼면 입력이 판에 안 닿음")
    func moveStick() {
        let r = GamesTankControlLayout.stickRadius
        #expect(GamesTankControlLayout.moveBits(CGSize(width: r * 0.2, height: 0)) == 0)
        #expect(GamesTankControlLayout.moveBits(CGSize(width: r, height: 0)) == 8)
        #expect(GamesTankControlLayout.moveBits(CGSize(width: 0, height: -r)) == 1)
        #expect(GamesTankControlLayout.moveBits(CGSize(width: -r, height: r)) == 2 | 4)
        let c = tankController()
        c.tap()
        _ = run(c, frames: 100)
        #expect(c.tank.phase == .playing)
        let x0 = c.tank.engine.tanks[0].x
        c.tankMove(bits: 8)
        #expect(c.tank.game.moveBits == 8)
        _ = run(c, frames: 30, from: Date(timeIntervalSince1970: 2_000_000))
        #expect(c.tank.engine.tanks[0].x > x0)
        c.tankMove(bits: 0)
        #expect(c.tank.game.moveBits == 0)
        let k = GamesTankControlLayout.knob(CGSize(width: 500, height: 0))
        #expect(k.width <= r && k.height == 0)
    }

    @Test("겨눔 막대 — 톡 = 발사 · 끌어 떼면 발사 · 밖으로 끌었다 가운데로 와 떼면 취소 · 지뢰 단추는 판을 안 켬")
    func aimStick() {
        let r = GamesTankControlLayout.stickRadius
        var tap = GamesTankAimGesture()
        _ = tap.drag(CGSize(width: 2, height: 1))
        #expect(tap.releaseFires(CGSize(width: 2, height: 1)))
        var drag = GamesTankAimGesture()
        #expect(drag.drag(CGSize(width: r, height: 0)) == 0)
        #expect(drag.releaseFires(CGSize(width: r, height: 0)))
        var cancel = GamesTankAimGesture()
        _ = cancel.drag(CGSize(width: 0, height: r))
        _ = cancel.drag(CGSize(width: 1, height: 1))
        #expect(!cancel.releaseFires(CGSize(width: 1, height: 1)))

        let c = tankController()
        c.tankMine()
        c.tankFire()
        #expect(!c.isPlaying && c.tapSerial == 0)
        c.tap()
        _ = run(c, frames: 100)
        c.tankAim(64)
        #expect(c.tank.game.aim == 64)
        let serial = c.tapSerial
        c.tankFire()
        #expect(c.tapSerial == serial + 1)
        _ = run(c, frames: 6, from: Date(timeIntervalSince1970: 3_000_000))
        #expect(c.tank.engine.shells.contains { !$0.dead && $0.owner == 0 })
    }

    @Test("결과 — [그만두기] · 뒤로 = 그때까지 깬 판으로 확정(한 번만 알림) · 버리기는 새 시작 카드")
    func endRoundConfirms() {
        let c = tankController(checkpoint: 6)
        var finished: [Int] = []
        c.onFinished = { finished.append($0) }
        c.tap()
        _ = run(c, frames: 30)
        let out = c.endRound()
        #expect(out == .confirmed(c.tank.engine.score))
        #expect(c.tank.phase == .result && !c.isPlaying)
        #expect(finished == [c.tank.engine.score])
        _ = run(c, frames: 10)
        #expect(finished.count == 1)

        let d = tankController(checkpoint: 11)
        d.tap()
        #expect(d.abandon())
        #expect(d.tank.phase == .ready && d.tank.engine.startStage == 11)
    }
}

// MARK: - 그림 · 렌더

@MainActor
private func tpBitmap(_ view: some View, _ what: String) throws -> NSBitmapImageRep {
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
    guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { throw TPError(what: what) }
    return rep
}

private var tpOutputDir: URL {
    let base = ProcessInfo.processInfo.environment["CHECK_TANK_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots/tank-render-ios", isDirectory: true)
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base
}

private func tpSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: tpOutputDir.appendingPathComponent("\(name).png"))
}

/// '구성' 자리 — 8px 칸마다 밝기 폭(최대 − 최소)이 큰 칸(가장자리 · 글자 · 그림이 있는 칸). 색이 아니라 **모양이 있는 자리**라
/// 두 모드(색 · 질감만 다름)에서 같고, 구성이 다른 두 장(시작 카드 · 놀이)에서는 갈린다.
private func tpInk(_ rep: NSBitmapImageRep, floor _: (Int, Int, Int)) -> Set<Int> {
    var ink: Set<Int> = []
    let block = 8
    for by in stride(from: 0, to: rep.pixelsHigh - block, by: block) {
        for bx in stride(from: 0, to: rep.pixelsWide - block, by: block) {
            var lo = 1.0, hi = 0.0
            for y in stride(from: by, to: by + block, by: 2) {
                for x in stride(from: bx, to: bx + block, by: 2) {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let l = 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
                    lo = min(lo, l)
                    hi = max(hi, l)
                }
            }
            if hi - lo > 0.12 { ink.insert(by * 10_000 + bx) }
        }
    }
    return ink
}

private func tpOverlap(_ a: Set<Int>, _ b: Set<Int>) -> Double {
    let u = a.union(b).count
    return u == 0 ? 1 : Double(a.intersection(b).count) / Double(u)
}

private enum TPMode: String, CaseIterable {
    case dark, light
    var scheme: ColorScheme { self == .dark ? .dark : .light }
    var floor: (Int, Int, Int) { self == .dark ? (0x26, 0x2B, 0x38) : (0xEC, 0xE8, 0xF6) }
}

@MainActor
private func tpScreens() -> [(name: String, screen: TankScreen)] {
    var playing = TankEngine(seed: 7, startStage: 3)
    playing.start()
    for i in 0..<150 { playing.tick(i % 40 < 20 ? TankInput.make(move: 8) : 0) }
    var result = TankEngine(seed: 7, startStage: 6)
    result.start()
    for _ in 0..<120 { result.tick(0) }
    result.interrupt()
    return [("ready", TankScreen(readyAt: 6)), ("playing", TankScreen(engine: playing)), ("result", TankScreen(engine: result, bestAtStart: 0))]
}

@Suite("아잉 탱크 폰 — 그림 주입 · 두 모드 렌더", .serialized)
@MainActor
struct V1024TankRenderTests {
    @Test("그림 주입 없음 = 벡터(0장) · 주입 폴더 = 26장 읽음 · 비율 검사")
    func artInjection() throws {
        let none = GamesTankArt(injectedDirectory: nil, readsCache: false, usesNetwork: false)
        #expect(none.sprites().loadedCount == 0)
        #expect(GamesTankArt.isAcceptable(pixelWidth: 64, pixelHeight: 64, kind: .shellMe))
        #expect(!GamesTankArt.isAcceptable(pixelWidth: 64, pixelHeight: 200, kind: .shellMe))
        #expect(!GamesTankArt.isAcceptable(pixelWidth: 8, pixelHeight: 8, kind: .hullMe))
        #expect(GamesTankArt.Kind.hullMe.remotePath == "tank/hull_me@3x.png")
        guard let dir = GamesTankArt.injectedDirectoryFromEnvironment() else { return }
        let art = GamesTankArt(injectedDirectory: dir, readsCache: false, usesNetwork: false)
        #expect(art.sprites().loadedCount >= 26)
    }

    @Test("판 · 카드 · 조작 띠 — 시작/놀이/결과 × 어두운/밝은 × 그림 있음/없음 · 두 모드 구성 같음")
    func renders() throws {
        let injected = GamesTankArt.injectedDirectoryFromEnvironment()
            .map { GamesTankArt(injectedDirectory: $0, readsCache: false, usesNetwork: false).sprites() }
        var variants: [(String, GamesTankSprites)] = [("vector", .vector)]
        if let injected { variants.append(("art", injected)) }
        let controls = tankController()
        for (artName, sprites) in variants {
            var inks: [String: Set<Int>] = [:]
            for (name, screen) in tpScreens() {
                for mode in TPMode.allCases {
                    let view = VStack(spacing: 8) {
                        GamesTankCanvas(screen: screen, checkpoint: 6, blockReason: nil, sprites: sprites)
                            .frame(width: 358, height: 370)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        GamesTankControls(controller: controls).frame(width: 358)
                    }
                    .padding(16)
                    .background(mode == .dark ? Color(red: 0.07, green: 0.08, blue: 0.11) : Color(red: 0.96, green: 0.96, blue: 0.98))
                    .environment(\.colorScheme, mode.scheme)
                    let rep = try tpBitmap(view, "\(artName)-\(name)-\(mode)")
                    #expect(rep.pixelsWide == 780)
                    tpSave(rep, "tank-ios-\(artName)-\(name)-\(mode.rawValue)")
                    let canvasOnly = try tpBitmap(GamesTankCanvas(screen: screen, checkpoint: 6, blockReason: nil, sprites: sprites)
                        .frame(width: 358, height: 370).environment(\.colorScheme, mode.scheme), "canvas-\(name)-\(mode)")
                    inks["\(name)-\(mode.rawValue)"] = tpInk(canvasOnly, floor: mode.floor)
                }
            }
            // 대표 상시 규칙 — 두 모드는 구성이 같다: 같은 장면의 두 모드 겹침이 구성이 다른 두 장(시작 카드 · 놀이)의 겹침보다 크다.
            let baseline = tpOverlap(inks["ready-dark"] ?? [], inks["playing-dark"] ?? [])
            for name in ["ready", "playing", "result"] {
                let same = tpOverlap(inks["\(name)-dark"] ?? [], inks["\(name)-light"] ?? [])
                #expect(same > baseline + 0.1, "\(artName) \(name): 두 모드 겹침 \(same) · 기준선 \(baseline)")
            }
        }
    }

    /// 폰 화면 열(`GamesMiniGameScreen` 본문과 같은 셈): 좌우 16 여백 안 폭 · 캔버스 높이 = 폭 × 302/292 · 줄 간격 12 · 조작 띠는 캔버스 **밖 아래**.
    /// (화면 자체 · 정지 스크림 · 순위 줄은 iOS 전용이라 맥 스위트가 못 굽는다 — 그 셋은 시뮬레이터 캡처로 본다.)
    private func column(_ screen: TankScreen, status: String, sprites: GamesTankSprites, controls: GamesPlayController,
                        frozen: Bool, width: CGFloat, mode: TPMode) -> some View {
        let side: CGFloat = 16, gap: CGFloat = 12   // `MobileTheme.sideMargin` · `rowSpacing`(iOS 전용 토큰 — 값만 옮긴다)
        let cw = width - side * 2
        let ch = cw * MiniGameCanvas.logicalHeight / MiniGameCanvas.logicalWidth
        return VStack(spacing: gap) {
            Text(status).font(.subheadline).monospacedDigit()
                .foregroundStyle(mode == .dark ? Color.white.opacity(0.6) : Color.black.opacity(0.55))
                .frame(width: cw, height: 20)
            GamesTankCanvas(screen: screen, checkpoint: 6, blockReason: nil, sprites: sprites)
                .frame(width: cw, height: ch)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            GamesTankControls(controller: controls).frame(width: cw)
                .opacity(frozen ? 0.35 : 1)
        }
        .padding(.horizontal, side)
        .padding(.vertical, 4)
        .frame(width: width)
        .background(mode == .dark ? Color(red: 0.07, green: 0.08, blue: 0.11) : Color(red: 0.96, green: 0.96, blue: 0.98))
        .environment(\.colorScheme, mode.scheme)
    }

    /// 판 깸(1초) 장면 — 3번째 판에서 적을 모두 쓰러뜨린 다음 틱.
    private func clearedScreen() -> TankScreen {
        var e = TankEngine(seed: 7, startStage: 3)
        e.start()
        for _ in 0..<120 where e.phase != .playing { e.tick(0) }
        for i in e.tanks.indices.dropFirst() { e.tanks[i].alive = false }
        for _ in 0..<5 where e.phase != .cleared { e.tick(0) }
        return TankScreen(engine: e)
    }

    @Test("폰 열 — SE(375) · 큰 폰(430) × 시작 · 판(그림 · 벡터) · 판 깸 · 결과 · 얼린 조작 × 두 모드 — 구성 같음 · SE 에 순위 머리 자리")
    func phoneColumns() throws {
        let injected = GamesTankArt.injectedDirectoryFromEnvironment()
            .map { GamesTankArt(injectedDirectory: $0, readsCache: false, usesNetwork: false).sprites() }
        let base = tpScreens()
        let playing = try #require(base.first { $0.name == "playing" }?.screen)
        let cleared = clearedScreen()
        #expect(cleared.phase == .cleared, "전제: 판 깸 장면이다")
        let hud = playing.hud
        let playingLine = "\(TankScoreText.stageName(hud.stage)) · 목숨 \(hud.lives)"
        var scenes: [(name: String, screen: TankScreen, status: String, sprites: GamesTankSprites, frozen: Bool)] = [
            ("start", TankScreen(readyAt: 6), GamesMiniGameText.startAction, injected ?? .vector, false),
            ("playing-vector", playing, playingLine, .vector, false),
            ("cleared", cleared, "\(TankScoreText.stageName(cleared.hud.stage)) · 목숨 \(cleared.hud.lives)", injected ?? .vector, false),
            ("result", try #require(base.first { $0.name == "result" }?.screen),
             TankResultText.title(score: base.last?.screen.engine.score ?? 0), injected ?? .vector, false),
            ("frozen", playing, playingLine, injected ?? .vector, true),
        ]
        if let injected { scenes.insert(("playing-art", playing, playingLine, injected, false), at: 1) }
        let controls = tankController()
        for width in [CGFloat(375), 430] {
            var inks: [String: Set<Int>] = [:]
            for scene in scenes {
                for mode in TPMode.allCases {
                    let rep = try tpBitmap(column(scene.screen, status: scene.status, sprites: scene.sprites, controls: controls,
                                                  frozen: scene.frozen, width: width, mode: mode), "\(scene.name)-\(Int(width))-\(mode)")
                    #expect(rep.pixelsWide == Int(width) * 2)
                    tpSave(rep, "tank-ios-col-\(Int(width))-\(scene.name)-\(mode.rawValue)")
                    // 열 높이(pt) + 위 띠(상태 20 + 내비 44) — SE(667)에서 순위 머리(약 40)가 첫 화면에 보이는 자리가 남는다.
                    let columnHeight = CGFloat(rep.pixelsHigh) / 2
                    if width == 375 { #expect(columnHeight + 64 + 40 <= 667, "SE 에서 판 + 조작 띠가 순위 머리까지 밀어냈다: \(columnHeight)") }
                    // 구성 비교는 판만 잰다(조작 띠는 모든 장면이 같아서 기준선까지 끌어올린다).
                    let cw = width - 32
                    let canvasOnly = try tpBitmap(GamesTankCanvas(screen: scene.screen, checkpoint: 6, blockReason: nil, sprites: scene.sprites)
                        .frame(width: cw, height: cw * MiniGameCanvas.logicalHeight / MiniGameCanvas.logicalWidth)
                        .environment(\.colorScheme, mode.scheme), "canvas-\(scene.name)-\(Int(width))-\(mode)")
                    inks["\(scene.name)-\(mode.rawValue)"] = tpInk(canvasOnly, floor: mode.floor)
                }
            }
            // 대표 상시 규칙 — 같은 장면의 두 모드 겹침이 구성이 다른 두 장(시작 카드 · 놀이)의 겹침보다 크다.
            let baseline = tpOverlap(inks["start-dark"] ?? [], inks["playing-vector-dark"] ?? [])
            for scene in scenes {
                let same = tpOverlap(inks["\(scene.name)-dark"] ?? [], inks["\(scene.name)-light"] ?? [])
                #expect(same > baseline + 0.1, "\(Int(width)) \(scene.name): 두 모드 겹침 \(same) · 기준선(시작 vs 놀이) \(baseline)")
            }
        }
        // 손가락 자리: 이동 · 겨눔 막대 104pt · 지뢰 56pt(모두 44pt 이상) · 띠 높이 132.
        #expect(GamesTankControlLayout.stickDiameter >= 88 && GamesTankControlLayout.mineDiameter >= 44 && GamesTankControlLayout.height == 132)
    }

    // 〔GGL v2 · 12-11〕 앱은 탱크를 그룹으로 막지 않아 이 카드를 세우지 않는다(늘 `blockReason: nil`) — 캔버스 부품의 막힘 모양만 남겨 잰다(맥 `MiniGameTank` 과 같다).
    @Test("막힘 까닭이 있는 시작 카드(부품) — 까닭 한 줄 · '지금은 할 수 없어요' 한 칸")
    func blockedCard() throws {
        let reason = "그룹장이 막아 둔 게임이에요"
        let rep = try tpBitmap(GamesTankCanvas(screen: TankScreen(readyAt: 6), checkpoint: 6, blockReason: reason, sprites: .vector)
            .frame(width: 358, height: 370).environment(\.colorScheme, .dark), "blocked")
        tpSave(rep, "tank-ios-blocked-dark")
        #expect(rep.pixelsWide == 716)
    }
}

// MARK: - 한 화면 맞춤(SE · 큰 폰 나란히)

/// 폰 한 화면의 자리 — `GamesMiniGameScreen` 본문과 같은 셈이다(iOS 전용 토큰은 값만 옮긴다):
/// 위 안전 영역 + 내비 44 → 위 여백 4 → 머리 줄 20 → 12 → 캔버스(폭 − 32 × 302/292) → 12 → 조작 띠 132 → 12 → 순위(스크롤 · 아래 안전 영역 전까지).
/// 탭 막대는 숨는다(`hidesTabBar(for: .miniGamePlay)`).
private struct TPPhoneFit {
    let name: String
    let width: CGFloat
    let height: CGFloat
    let safeTop: CGFloat
    let safeBottom: CGFloat

    static let side: CGFloat = 16, gap: CGFloat = 12, nav: CGFloat = 44, padTop: CGFloat = 4, headerLine: CGFloat = 20
    /// 아이폰 SE(375×667 · 위 20 · 아래 0) · 큰 폰(430×932 · 위 59 · 아래 34 — 15 Pro Max · 16 Plus).
    static let phones = [TPPhoneFit(name: "se", width: 375, height: 667, safeTop: 20, safeBottom: 0),
                         TPPhoneFit(name: "430", width: 430, height: 932, safeTop: 59, safeBottom: 34)]

    var columnWidth: CGFloat { width - Self.side * 2 }
    var canvas: CGRect {
        CGRect(x: Self.side, y: safeTop + Self.nav + Self.padTop + Self.headerLine + Self.gap, width: columnWidth,
               height: columnWidth * MiniGameCanvas.logicalHeight / MiniGameCanvas.logicalWidth)
    }
    var controls: CGRect { CGRect(x: Self.side, y: canvas.maxY + Self.gap, width: columnWidth, height: GamesTankControlLayout.height) }
    /// 첫 화면에 보이는 순위 칸 높이(스크롤 안 함).
    var rankHeight: CGFloat { height - safeBottom - controls.maxY - Self.gap }
    /// 막대 가운데(띠 안쪽 여백 6 · 막대는 띠 높이 가운데).
    var moveCenter: CGPoint { CGPoint(x: controls.minX + 6 + GamesTankControlLayout.stickRadius, y: controls.midY) }
    var aimCenter: CGPoint { CGPoint(x: controls.maxX - 6 - GamesTankControlLayout.stickRadius, y: controls.midY) }
    /// 막대와 지뢰 단추 사이(양쪽 같은 `Spacer`).
    var stickToMineGap: CGFloat {
        (columnWidth - 12 - GamesTankControlLayout.stickDiameter * 2 - GamesTankControlLayout.mineDiameter) / 2
    }
}

/// 폰 한 화면 판박이 — 판 · 조작 띠는 **진짜 뷰**, 내비 · 머리 줄 · 순위 줄은 iOS 크기(17 · 15 · 19 · 16pt)로 옮긴 자리 표시다.
@MainActor
private func tpPhoneScreen(_ fit: TPPhoneFit, screen: TankScreen, checkpoint: Int, sprites: GamesTankSprites, controls: GamesPlayController,
                           best: Int, showsPause: Bool, rows: [(name: String, score: Int)], mode: TPMode) -> some View {
    let label = mode == .dark ? Color.white : Color.black
    let cw = fit.columnWidth
    return VStack(spacing: 0) {
        Color.clear.frame(height: fit.safeTop)
        ZStack {
            Text(MiniGameKind.tank.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(label)
            HStack {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                Spacer()
                if showsPause { Image(systemName: "pause.fill").font(.system(size: 17, weight: .semibold)) }
            }
            .foregroundStyle(Color.blue)
            .padding(.horizontal, 16)
        }
        .frame(height: TPPhoneFit.nav)
        VStack(spacing: TPPhoneFit.gap) {
            HStack(spacing: 10) {
                Label {
                    Text(GamesMiniGameText.bestLine(best, kind: .tank)).monospacedDigit()
                } icon: {
                    Image(systemName: "trophy.fill").foregroundStyle(Color(red: 0.95, green: 0.75, blue: 0.2))
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(label)
                Spacer(minLength: 6)
                Text(GamesMiniGameText.rankLine(nil, knowsBoard: true) ?? "").font(.system(size: 15)).foregroundStyle(label.opacity(0.6))
            }
            .frame(width: cw, height: TPPhoneFit.headerLine)
            GamesTankCanvas(screen: screen, checkpoint: checkpoint, blockReason: nil, sprites: sprites)
                .frame(width: cw, height: fit.canvas.height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            GamesTankControls(controller: controls).frame(width: cw)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(MiniGameBoardScope.today.boardTitle).font(.system(size: 19, weight: .bold)).foregroundStyle(label)
                    Spacer()
                    Text(MiniGameBoardScope.today.label + "  " + MiniGameBoardScope.allTime.label)
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(label.opacity(0.6))
                }
                .frame(height: 40)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: 10) {
                        Text("\(index + 1)").font(.system(size: 15, weight: .bold)).frame(width: 28)
                        Circle().fill(label.opacity(0.18)).frame(width: 30, height: 30)
                        Text(row.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(MiniGameKind.tank.scoreText(row.score)).font(.system(size: 16, weight: .semibold)).monospacedDigit().fixedSize()
                    }
                    .foregroundStyle(label)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                }
            }
            .frame(width: cw, height: max(0, fit.rankHeight), alignment: .top)
            .clipped()
        }
        .padding(.top, TPPhoneFit.padTop)
        .frame(width: fit.width, height: fit.height - fit.safeTop - TPPhoneFit.nav - fit.safeBottom, alignment: .top)
        .clipped()
        ZStack {
            if fit.safeBottom > 0 { Capsule().fill(label.opacity(0.8)).frame(width: 134, height: 5) }
        }
        .frame(height: fit.safeBottom)
    }
    .frame(width: fit.width, height: fit.height)
    .background(mode == .dark ? Color(red: 0.07, green: 0.08, blue: 0.11) : Color(red: 0.96, green: 0.96, blue: 0.98))
    .environment(\.colorScheme, mode.scheme)
}

@Suite("아잉 탱크 폰 — 한 화면 맞춤(SE · 큰 폰)", .serialized)
@MainActor
struct V1024TankPhoneFitTests {
    @Test("SE(375×667) · 큰 폰(430×932) 나란히 — 조작 띠는 판 밖 아래 · 첫 화면 안 · 손가락 자리 · 두 모드 구성 같음")
    func phonesSideBySide() throws {
        let injected = GamesTankArt.injectedDirectoryFromEnvironment()
            .map { GamesTankArt(injectedDirectory: $0, readsCache: false, usesNetwork: false).sprites() }
        let sprites = injected ?? .vector
        let playing = try #require(tpScreens().first { $0.name == "playing" }?.screen)
        // 데모 고정 응답(`_games/rpc.minigame_board@tank.json`)과 같은 사람 · 점수.
        let rows: [(name: String, score: Int)] = [("초코칩", 997_476), ("새벽", 798_149), ("달토끼", 698_312),
                                                  ("호두과자", 597_897), ("구름빵", 498_810), ("솜사탕", 399_085)]
        let best = TankConst.score(clearedStage: 5, groupTicks: 623 * 6)
        let scenes: [(name: String, screen: TankScreen, checkpoint: Int, best: Int, pause: Bool)] = [
            ("start", TankScreen(readyAt: 1), 1, 0, false),
            ("playing", playing, 1, best, true),
        ]
        let controls = tankController()
        var inks: [String: Set<Int>] = [:]
        for scene in scenes {
            for mode in TPMode.allCases {
                let sheet = HStack(alignment: .top, spacing: 24) {
                    ForEach(TPPhoneFit.phones, id: \.name) { fit in
                        tpPhoneScreen(fit, screen: scene.screen, checkpoint: scene.checkpoint, sprites: sprites, controls: controls,
                                      best: scene.best, showsPause: scene.pause, rows: rows, mode: mode)
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                }
                .padding(20)
                .background(Color(white: 0.45))
                let rep = try tpBitmap(sheet, "fit-\(scene.name)-\(mode)")
                #expect(rep.pixelsWide == (375 + 430 + 24 + 40) * 2)
                tpSave(rep, "tank-ios-fit-\(scene.name)-\(mode.rawValue)")
                inks["\(scene.name)-\(mode.rawValue)"] = tpInk(rep, floor: mode.floor)
            }
        }
        // 대표 상시 규칙 — 같은 장면의 두 모드 겹침이 구성이 다른 두 장(시작 vs 놀이)의 겹침보다 크다.
        let baseline = tpOverlap(inks["start-dark"] ?? [], inks["playing-dark"] ?? [])
        for scene in scenes {
            let same = tpOverlap(inks["\(scene.name)-dark"] ?? [], inks["\(scene.name)-light"] ?? [])
            #expect(same > baseline + 0.1, "\(scene.name): 두 모드 겹침 \(same) · 기준선 \(baseline)")
        }
        // 자리 셈(두 폰 모두): 조작 띠는 판과 겹치지 않고(판 밖 아래 12) · 첫 화면 안(아래 안전 영역 위)이고 · 막대 두 개는 화면 아래 절반 ·
        // 막대와 지뢰 단추 사이가 8 이상 · 막대 가운데가 화면 옆 끝에서 엄지가 닿는 거리(74pt).
        for fit in TPPhoneFit.phones {
            #expect(!fit.canvas.intersects(fit.controls) && fit.controls.minY - fit.canvas.maxY == TPPhoneFit.gap, "\(fit.name): 띠가 판을 가린다")
            #expect(fit.controls.maxY <= fit.height - fit.safeBottom, "\(fit.name): 띠가 첫 화면 밖")
            #expect(fit.moveCenter.y > fit.height / 2 && fit.aimCenter.y > fit.height / 2, "\(fit.name): 막대가 화면 위 절반")
            #expect(fit.stickToMineGap >= 8, "\(fit.name): 막대와 지뢰 단추가 붙었다 \(fit.stickToMineGap)")
            #expect(fit.moveCenter.x == TPPhoneFit.side + 6 + GamesTankControlLayout.stickRadius && fit.width - fit.aimCenter.x == fit.moveCenter.x)
        }
        let se = TPPhoneFit.phones[0], big = TPPhoneFit.phones[1]
        // SE: 순위 머리(40)가 첫 화면에 남는다. 큰 폰: 순위 행이 둘 넘게 보인다(머리 40 + 48 × 2).
        #expect(se.rankHeight >= 40, "SE 순위 머리 자리 \(se.rankHeight)")
        #expect(big.rankHeight >= 40 + 48 * 2, "큰 폰 순위 자리 \(big.rankHeight)")
        // 손가락 자리 기록(판정 아님 — 보고용): 막대 가운데가 화면 아래 끝에서 얼마 위인가.
        print("TANK-FIT se stickFromBottom=\(se.height - se.moveCenter.y) rank=\(se.rankHeight) gap=\(se.stickToMineGap)"
              + " | 430 stickFromBottom=\(big.height - big.moveCenter.y) rank=\(big.rankHeight) gap=\(big.stickToMineGap)")
    }
}

// MARK: - 순위 탭 보이스오버(점수 글자)

@Suite("아잉 탱크 폰 — 순위 행 보이스오버 점수 글자")
struct V1024TankRankAccessibilityTests {
    @Test("순위 탭 행 보이스오버 — 탱크는 '13번째 판 · 1:23.4'(화면 글자와 같음) · 다른 게임은 'N점' 그대로")
    func rowAccessibilityUsesTheGamesScore() throws {
        let score = TankConst.score(clearedStage: 13, groupTicks: 834 * 6)
        let tank = MiniGameBoardEntry(userID: "u1", name: "초코칩", avatarURL: nil, bestScore: score, bestAt: nil, plays: 1)
        let line = RankingsText.miniGameRowAccessibility(rank: 1, entry: tank, isMe: false, kind: .tank, dayCaption: "9/13")
        #expect(line == "1위, 초코칩, 13번째 판 · 1:23.4, 9/13 기록", "\(line)")
        let tetris = MiniGameBoardEntry(userID: "u2", name: "새벽", avatarURL: nil, bestScore: 1985, bestAt: nil, plays: 1)
        #expect(RankingsText.miniGameRowAccessibility(rank: 2, entry: tetris, isMe: false, kind: .tetris) == "2위, 새벽, 1985점")
        #expect(RankingsText.miniGameRowAccessibility(rank: 2, entry: tetris, isMe: false) == "2위, 새벽, 1985점")
        // 화면 배선(iOS 전용 — 소스 계약): 순위 탭 행이 게임을 넘긴다.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let rankings = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift"), encoding: .utf8)
        #expect(rankings.contains("RankingsText.miniGameRowAccessibility(rank: rank, entry: entry, isMe: isMe, kind: kind, dayCaption: dateCaption)"))
    }
}

// MARK: - 폰 화면 배선(iOS 전용 화면은 맥 스위트가 못 굽는다 — 소스 계약 · 주석은 걷고 잰다)

@Suite("아잉 탱크 폰 — 화면 배선 소스 계약")
struct V1024TankScreenWiringTests {
    private func code(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let s = String(line)
            if s.trimmingCharacters(in: .whitespaces).hasPrefix("//") { return "" }
            if let r = s.range(of: " // ") { return String(s[..<r.lowerBound]) }
            return s
        }.joined(separator: "\n")
    }

    @Test("점수 글자 — 탱크는 '13번째 판 · 1:23.4'(머리 최고 · 순위 행 · 어제 1등 · 허브 줄 · 순위 탭) · 다른 게임은 'N점' 그대로")
    func scoreTextIsTheGames() throws {
        let score = TankConst.score(clearedStage: 13, groupTicks: 834 * 6)
        #expect(GamesMiniGameText.bestLine(score, kind: .tank) == "최고 13번째 판 · 1:23.4")
        #expect(GamesMiniGameText.score(score, kind: .tank) == "13번째 판 · 1:23.4")
        #expect(GamesMiniGameText.bestLine(0, kind: .tank) == "최고 깬 판 없음")
        #expect(GamesMiniGameText.bestLine(1985, kind: .tetris) == "최고 1985점" && GamesMiniGameText.score(64, kind: .crossy) == "64점")
        var board = GamesMiniGameBoard()
        board.loaded = true
        board.entries = [MiniGameBoardEntry(userID: "u1", name: "초코칩", avatarURL: nil, bestScore: score, bestAt: nil, plays: 1)]
        #expect(GamesText.todayLine(best: score, rank: 1, board: board, kind: .tank) == "오늘 최고 13번째 판 · 1:23.4 · 1위")
        #expect(GamesText.hubRankSubtitle(board: board, kind: .tank).contains("초코칩 13번째 판 · 1:23.4"))
        // 화면 배선(iOS 전용 — 소스 계약): 탱크 화면 · 순위 탭이 게임 것 글자를 부른다.
        let screen = try code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(screen.contains("GamesMiniGameText.bestLine(best, kind: kind)") && screen.contains("GamesMiniGameText.score(entry.bestScore, kind: kind)")
                && screen.contains("GamesMiniGameText.score(winner.score, kind: kind)"))
        // 〔새 디자인 1단계〕 허브 줄 → 게임 고르기 칸 딱지(GAMES-HUB §7-3): 탱크 칸 딱지도 게임 점수 글자를 쓴다('N점' 아님).
        let hubTile = PhoneHubTile(entry: GamesHubCatalog.entry("tank")!, destination: .miniGame(.tank), facts: GamesHubTileFacts(todayRank: 1, todayScore: score))
        #expect(hubTile.badgeShort == "1위 · 13번째 판 · 1:23.4")
        let hubTiles = try code("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        let hubViews = try code("Sources/CheckMobileKit/Games/GamesHubViews.swift")
        #expect(hubTiles.contains("let text = kind.scoreText(score)") && hubViews.contains("let text = tile.badgeShort"))
        let rankings = try code("Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift")
        // 〔1.0.25 출시 전 R04〕 순위 줄 값은 `RankScoreValue`(숫자 + 작은 단위)로 그린다 — 글자는 같은 `kind.scoreText`(탱크 글은 꼬리 단위 없이 통째).
        #expect(rankings.contains("RankScoreValue(kind.scoreText(entry.bestScore))") && rankings.contains("score: kind.scoreText(winner.score)")
                && rankings.components(separatedBy: "kind: store.miniGameKind").count == 4)
    }

    @Test("판 위 톡이 카드 단추 칸을 구동기에 건넨다 · 조작 띠는 캔버스 밖 아래 · 탱크 캔버스 · 그림 받기")
    func screenWiring() throws {
        let s = try code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(s.contains("GamesTankCardLayout.hit(GamesTankCardLayout.logical(value.startLocation, canvasWidth: width), checkpoint: hub.tankCheckpoint)"))
        #expect(s.contains("controller.tap(tankHit: tankHit)"))
        #expect(s.contains("GamesTankControls(controller: controller)"))
        #expect(s.contains("GamesTankCanvas(screen: controller.tank"))
        #expect(s.contains("GamesTankArt.shared.refreshIfNeeded("))
        #expect(s.contains("trigger: controller.enemyHitSerial"))
        let hub = try code("Sources/CheckMobileKit/Games/GamesMiniGameHub.swift")
        #expect(hub.contains("if kind == .tank { wireTank(controller) }"))
        #expect(hub.contains("clearTankCheckpoints()"))
        #expect(hub.contains("defaults.removeObject(forKey: tankCheckpointKey(userID: owner))"))
    }
}
