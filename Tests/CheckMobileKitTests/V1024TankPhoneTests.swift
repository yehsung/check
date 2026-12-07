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
private func tankController(checkpoint: Int = 1, best: Int = 0, blocked: Bool = false) -> GamesPlayController {
    let c = GamesPlayController(kind: .tank, seed: 42)
    c.tankStart = { GamesTankStart(checkpoint: checkpoint, best: best, blocked: blocked) }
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

        let blocked = tankController(checkpoint: 6, blocked: true)
        blocked.tap()
        #expect(!blocked.isPlaying)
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

    @Test("그룹이 막은 시작 카드 — 까닭 한 줄 · '지금은 할 수 없어요' 한 칸")
    func blockedCard() throws {
        let reason = "그룹장이 막아 둔 게임이에요"
        let rep = try tpBitmap(GamesTankCanvas(screen: TankScreen(readyAt: 6), checkpoint: 6, blockReason: reason, sprites: .vector)
            .frame(width: 358, height: 370).environment(\.colorScheme, .dark), "blocked")
        tpSave(rep, "tank-ios-blocked-dark")
        #expect(rep.pixelsWide == 716)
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
