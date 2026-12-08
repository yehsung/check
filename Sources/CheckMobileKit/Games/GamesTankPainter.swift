import CheckCore
import CoreGraphics
import SwiftUI

// MARK: - 아잉 탱크 — 폰 판 그리기(맥 `Sources/check/MiniGameTank.swift` 의 `TankBoardPainter` · 색 표를 옮긴 것)
//
// 플랫폼 없음(UIKit · AppKit 없음 — CGImage 그림 + SwiftUI Canvas) — macOS `swift test` 가 폰 판을 그대로 굽는다.
// 좌표는 **미니게임 공용 논리 판 292×302**(코어 `TankBoardGeometry` — 판 원점 (3, 30) · 1칸 = 22 논리pt · 판 286×242).
// 위 띠(0~30)와 아래 띠(272~302)는 `GamesTankStage` 가 그린다(설계서 §6 놀이 중 위 · 아래 띠). 화면 크기 배율은 Canvas 가 건다.
// 두 모드는 색 · 질감만 다르고 구성은 같다(대표 상시 규칙 — 밝은 바닥 #ECE8F6 · 어두운 바닥 #262B38).

/// 폰 판 자리(논리 292×302 안 — 코어 `TankBoardGeometry` 그대로).
enum GamesTankGeometry {
    static let cell = CGFloat(TankBoardGeometry.cellPoints)
    static let boardOrigin = CGPoint(x: TankBoardGeometry.originX, y: TankBoardGeometry.originY)
    static let boardSize = CGSize(width: TankBoardGeometry.boardWidth, height: TankBoardGeometry.boardHeight)
    /// 1u 의 논리pt.
    static var pointsPerUnit: CGFloat { cell / CGFloat(TankConst.cell) }
    /// 판 u → 논리 점.
    static func point(x: Double, y: Double) -> CGPoint {
        CGPoint(x: boardOrigin.x + CGFloat(x) * pointsPerUnit, y: boardOrigin.y + CGFloat(y) * pointsPerUnit)
    }
}

/// 받은 그림을 칸에 놓는 자리(12-07 검토). 그림 받기 검사는 비율을 넉넉히 받는다(0.4~2.5 — 그림 갈래가 아직 자르지 않아 정확한
/// 비를 모른다). 그 그림을 정사각 칸에 그대로 늘려 그리면 찌그러진다 — 그래서 **비율 그대로 칸 안에**(가운데) 놓는다.
/// 바닥 한 장만 판을 **빈틈없이 덮는다**(넘치는 쪽은 판 모양으로 잘린다 — 바닥에 틈이 보이면 안 된다).
enum GamesTankSpriteFit {
    static func fit(_ image: CGSize, in rect: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, rect.width > 0, rect.height > 0 else { return rect }
        let k = min(rect.width / image.width, rect.height / image.height)
        return centered(CGSize(width: image.width * k, height: image.height * k), in: rect)
    }

    static func fill(_ image: CGSize, in rect: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, rect.width > 0, rect.height > 0 else { return rect }
        let k = max(rect.width / image.width, rect.height / image.height)
        return centered(CGSize(width: image.width * k, height: image.height * k), in: rect)
    }

    private static func centered(_ size: CGSize, in rect: CGRect) -> CGRect {
        CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
    }
}


// MARK: - 색(두 모드 — 구성은 한 벌)

func gamesTankHex(_ v: UInt32, _ alpha: Double = 1) -> Color {
    Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: alpha)
}

/// 탱크 · 포탄 · 지뢰 · 블록의 색(설계서 v0.2 §1 · §2 값 그대로 — 두 모드 같다. 그림 자체의 색이다).
enum GamesTankColors {
    static let meHull = gamesTankHex(0x8A72E6)
    static let meTrack = gamesTankHex(0x463494)
    static let meTread = gamesTankHex(0x6E5AD0)
    static let meTurret = gamesTankHex(0x9C88EE)
    static let meBarrel = gamesTankHex(0x6E5AD0)
    static let meRider = gamesTankHex(0xBAA3FF)
    static let enHull = gamesTankHex(0x2E9A80)
    static let enTrack = gamesTankHex(0xF3E4CC)
    static let enTread = gamesTankHex(0xC9B79A)
    static let enOutline = gamesTankHex(0x13493C)
    static let enTurret = gamesTankHex(0x38AE92)
    static let enBarrel = gamesTankHex(0x237D68)
    static let enRider = gamesTankHex(0xFFC978)
    static let shellMe = gamesTankHex(0xDCD0FF)
    static let shellEn = gamesTankHex(0xFF8A2B)
    static let shellEnEdge = gamesTankHex(0x8A3D0B)
    static let mine = gamesTankHex(0xD8394A)
    static let cream = gamesTankHex(0xF3E4CC)
    static let shield = gamesTankHex(0xEADFC8)
    static let shieldEdge = gamesTankHex(0xA89878)
    static let sand = gamesTankHex(0xE8CFA0)
    static let sandSide = gamesTankHex(0xC9A672)
    static let crack = gamesTankHex(0xA98552)
    static let caramel = gamesTankHex(0xB9853F)
    static let alert = gamesTankHex(0xFFD24A)
    static let stamp = gamesTankHex(0xE0475A)
}

/// 모드마다 갈리는 색 · 질감(바닥 · 안 깨지는 블록 · 상자 · 글자). 어두운 바탕은 남색 그대로(#262B38), 밝은 바탕은 라벤더 안개.
struct GamesTankPalette {
    let isDark: Bool

    init(_ scheme: ColorScheme) { isDark = scheme == .dark }

    var floor: Color { isDark ? gamesTankHex(0x262B38) : gamesTankHex(0xECE8F6) }
    /// 바닥 질감(위가 살짝 밝고 아래가 살짝 어둡다 — 점토 판의 빛).
    var floorTop: Color { isDark ? Color.white.opacity(0.045) : Color.white.opacity(0.55) }
    var floorBottom: Color { isDark ? Color.black.opacity(0.18) : gamesTankHex(0x8E84B8, 0.12) }
    /// 판 상자 = 바닥 한 판(시안 그대로 — 둘레 여백도 같은 바닥이다). 포탄이 튕기는 판 끝은 아주 옅은 선 하나로만 보인다.
    var boardBox: Color { floor }
    var boardBoxStroke: Color { isDark ? Color.white.opacity(0.10) : gamesTankHex(0x9C93C2, 0.45) }
    var playEdge: Color { isDark ? Color.white.opacity(0.06) : gamesTankHex(0x8E84B8, 0.22) }
    var solidTop: Color { isDark ? gamesTankHex(0x68739A) : gamesTankHex(0x9AA3C6) }
    var solidSide: Color { isDark ? gamesTankHex(0x56607E) : gamesTankHex(0x7C86AA) }
    var solidShine: Color { isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.45) }
    var blockShadow: Color { isDark ? Color.black.opacity(0.32) : gamesTankHex(0x5B5389, 0.18) }
    var sticky: Color { isDark ? GamesTankColors.caramel.opacity(0.55) : GamesTankColors.caramel.opacity(0.45) }
    var panel: Color { isDark ? gamesTankHex(0x1E222D) : gamesTankHex(0xF7F5FC) }
    var panelStroke: Color { isDark ? Color.white.opacity(0.10) : gamesTankHex(0x9C93C2, 0.40) }
    var chip: Color { isDark ? Color.white.opacity(0.06) : gamesTankHex(0x8A72E6, 0.08) }
    var chipStroke: Color { isDark ? Color.white.opacity(0.14) : gamesTankHex(0x8A72E6, 0.28) }
    var text: Color { isDark ? Color.white.opacity(0.94) : gamesTankHex(0x272238) }
    var subtext: Color { isDark ? Color.white.opacity(0.62) : gamesTankHex(0x655E80) }
    var faint: Color { isDark ? Color.white.opacity(0.22) : gamesTankHex(0x655E80, 0.30) }
    var accent: Color { isDark ? CheckTheme.accent : gamesTankHex(0x2F6FD6) }
    var warn: Color { isDark ? CheckTheme.danger : gamesTankHex(0xD23A4A) }
    var good: Color { isDark ? CheckTheme.working : gamesTankHex(0x1F9A63) }
    var card: Color { isDark ? gamesTankHex(0x2B2F3E, 0.97) : gamesTankHex(0xFFFFFF, 0.97) }
    var cardStroke: Color { isDark ? Color.white.opacity(0.16) : gamesTankHex(0x9C93C2, 0.5) }
    var dim: Color { isDark ? Color.black.opacity(0.30) : gamesTankHex(0x3B3360, 0.18) }
    var keycap: Color { isDark ? gamesTankHex(0xE9E4FA) : gamesTankHex(0xFFFFFF) }
    var keycapText: Color { gamesTankHex(0x2A2540) }
}


// MARK: - 판 그리기

/// 판 한 장(Canvas). 판 상자 좌표에서 그린다(판 왼쪽 위 = `GamesTankGeometry.boardOrigin`).
struct GamesTankPainter {
    let screen: TankScreen
    let palette: GamesTankPalette
    let sprites: GamesTankSprites
    let meRider: Image?
    let enemyRider: Image?
    let reduceMotion: Bool

    private var cell: CGFloat { GamesTankGeometry.cell }
    /// 그리는 엔진. 시작 카드(아직 판을 안 깔았다)에서는 고른 시작 판을 **깔아 본 모습**을 카드 뒤에 보여 준다.
    private let engine: TankEngine
    /// 시작 카드의 미리 보기인가(그때는 보간할 앞 틱이 없다 — 엔진 자리 그대로 그린다).
    private let isPreview: Bool

    init(screen: TankScreen, palette: GamesTankPalette, sprites: GamesTankSprites, meRider: Image?, enemyRider: Image?, reduceMotion: Bool = false) {
        self.screen = screen
        self.palette = palette
        self.sprites = sprites
        self.meRider = meRider
        self.enemyRider = enemyRider
        self.reduceMotion = reduceMotion
        isPreview = screen.phase == .ready
        engine = Self.displayEngine(screen)
    }

    /// 시작 카드면 그 시작 판을 한 번 깔아 본 엔진, 아니면 화면의 엔진 그대로.
    static func displayEngine(_ screen: TankScreen) -> TankEngine {
        guard screen.phase == .ready else { return screen.engine }
        var preview = TankEngine(seed: 0, startStage: screen.engine.startStage)
        preview.start()
        return preview
    }

    private func drawPosition(slot: Int) -> (x: Double, y: Double) {
        guard !isPreview else { return (Double(engine.tanks[slot].x), Double(engine.tanks[slot].y)) }
        return screen.game.drawPosition(slot: slot)
    }

    func draw(_ ctx: inout GraphicsContext) {
        let o = GamesTankGeometry.boardOrigin
        let size = GamesTankGeometry.boardSize
        let boardRect = CGRect(origin: o, size: size)
        let boardShape = Path(roundedRect: boardRect, cornerRadius: 10, style: .continuous)
        // 바닥 — 무늬 없음(v0.2 §1). 질감은 위 · 아래 빛 하나. 받은 바닥 그림은 한 장(어두운 남색)이라 **어두운 모드에서만** 쓴다 —
        // 밝은 모드는 라벤더 안개 단색이다(두 모드는 색 · 질감만 다르다 — 바닥 그림 한 장이 두 모드를 같은 색으로 만들면 안 된다).
        if palette.isDark, let floor = sprites[.floor] {
            ctx.drawLayer { layer in
                layer.clip(to: boardShape)
                layer.draw(floor.image, in: GamesTankSpriteFit.fill(floor.size, in: boardRect))
            }
        } else {
            ctx.fill(boardShape, with: .color(palette.floor))
            ctx.fill(boardShape, with: .linearGradient(Gradient(colors: [palette.floorTop, .clear, palette.floorBottom]),
                                                       startPoint: CGPoint(x: o.x, y: o.y), endPoint: CGPoint(x: o.x, y: o.y + size.height)))
        }
        ctx.stroke(boardShape, with: .color(palette.playEdge), lineWidth: 1)
        drawSticky(&ctx)
        drawCells(&ctx)
        drawMines(&ctx)
        // 동료 먼저, 나는 맨 위.
        for slot in engine.tanks.indices.reversed() where slot != 0 && engine.tanks[slot].alive {
            drawTank(&ctx, slot: slot)
        }
        if let me = engine.tanks.first, me.alive || engine.phase == .hit { drawTank(&ctx, slot: 0) }
        drawShells(&ctx)
        drawEffects(&ctx)
    }

    private func cellRect(_ c: Int) -> CGRect {
        let o = GamesTankGeometry.boardOrigin
        return CGRect(x: o.x + CGFloat(c % TankConst.cols) * cell, y: o.y + CGFloat(c / TankConst.cols) * cell, width: cell, height: cell)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint { GamesTankGeometry.point(x: x, y: y) }

    // MARK: 바닥 위

    private func drawSticky(_ ctx: inout GraphicsContext) {
        for f in engine.sticky {
            let r = cellRect(f.cell).insetBy(dx: 3, dy: 3)
            // 마지막 1초는 옅어진다.
            let fade = min(1, Double(f.left) / Double(TankConst.ticksPerSecond))
            if let img = sprites[.stickyFloor] {
                var layer = ctx
                layer.opacity = fade
                layer.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r))
                continue
            }
            let blob = Path(roundedRect: r, cornerRadius: 9, style: .continuous)
            ctx.fill(blob, with: .color(palette.sticky.opacity(fade)))
            let shine = Path(ellipseIn: CGRect(x: r.minX + r.width * 0.18, y: r.minY + r.height * 0.18, width: r.width * 0.32, height: r.height * 0.18))
            ctx.fill(shine, with: .color(Color.white.opacity(0.22 * fade)))
        }
    }

    private func drawCells(_ ctx: inout GraphicsContext) {
        let cells = engine.cells
        for c in cells.indices {
            switch cells[c] {
            case 1, 3: drawSolid(&ctx, c, bar: false)
            case 2: drawSolid(&ctx, c, bar: true)
            case 4: drawBreakable(&ctx, c, placing: false)
            case 5: drawBreakable(&ctx, c, placing: true)
            default: break
            }
        }
    }

    /// 안 깨지는 블록 — 남회색 옆면 + 밝은 윗면. 막대(K)는 이웃 K 쪽으로 이어 그린다(1~4칸 막대 하나).
    /// 그림이 있으면 막대 칸마다 끝 · 가운데 조각을 고르고 돌리거나 거울로 뒤집는다(TankBarRule — 세 기기 같은 규칙).
    private func drawSolid(_ ctx: inout GraphicsContext, _ c: Int, bar: Bool) {
        var r = cellRect(c).insetBy(dx: 2, dy: 2)
        if bar, let mid = sprites[.barSolidMid], let p = TankBarRule.piece(cells: engine.cells, at: c) {
            switch p.shape {
            case .single:
                if let img = sprites[.blockSolid] {
                    ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: cellRect(c)))
                    return
                }
            case .end:
                drawBarPiece(&ctx, (sprites[.barSolidEnd] ?? mid).image, p, in: cellRect(c))
                return
            case .mid:
                drawBarPiece(&ctx, mid.image, p, in: cellRect(c))
                return
            }
        }
        if bar {
            let x = c % TankConst.cols, y = c / TankConst.cols
            let cells = engine.cells
            func isBar(_ dx: Int, _ dy: Int) -> Bool {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, nx < TankConst.cols, ny >= 0, ny < TankConst.rows else { return false }
                return cells[ny * TankConst.cols + nx] == 2
            }
            if isBar(-1, 0) { r.origin.x -= 2; r.size.width += 2 }
            if isBar(1, 0) { r.size.width += 2 }
            if isBar(0, -1) { r.origin.y -= 2; r.size.height += 2 }
            if isBar(0, 1) { r.size.height += 2 }
        } else if let img = sprites[.blockSolid] {
            ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: cellRect(c)))
            return
        }
        ctx.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 2.5), cornerRadius: 7, style: .continuous), with: .color(palette.blockShadow))
        ctx.fill(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(palette.solidSide))
        let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4)
        ctx.fill(Path(roundedRect: top, cornerRadius: 6, style: .continuous), with: .color(palette.solidTop))
        let shine = Path(roundedRect: CGRect(x: top.minX + 4, y: top.minY + 3, width: max(0, top.width - 8), height: 3), cornerRadius: 1.5)
        ctx.fill(shine, with: .color(palette.solidShine))
    }

    /// 막대 조각 한 칸: 칸 가운데로 옮겨 (세로면 시계 방향 90° · 끝이면 거울) 그린다. 이어지는 쪽은 이음매가 안 보이게 조금 넓힌다.
    private func drawBarPiece(_ ctx: inout GraphicsContext, _ image: Image, _ p: TankBarPiece, in cell: CGRect) {
        var layer = ctx
        layer.translateBy(x: cell.midX, y: cell.midY)
        if p.vertical {
            if p.flip { layer.scaleBy(x: 1, y: -1) }
            layer.rotate(by: .degrees(90))
        } else if p.flip {
            layer.scaleBy(x: -1, y: 1)
        }
        let o = CGFloat(TankBarRule.seamOverlap)
        let l = -cell.width / 2 - (p.joinsImageLeft ? o : 0)
        let rr = cell.width / 2 + (p.joinsImageRight ? o : 0)
        layer.draw(image, in: CGRect(x: l, y: -cell.height / 2, width: rr - l, height: cell.height))
    }

    /// 깨지는 블록 — 모래색 · 금 하나. 놓는 중(5)은 옅게 + 점선 테.
    private func drawBreakable(_ ctx: inout GraphicsContext, _ c: Int, placing: Bool) {
        let r = cellRect(c).insetBy(dx: 2, dy: 2)
        var layer = ctx
        if placing { layer.opacity = 0.45 }
        if let img = sprites[.blockBreak] {
            layer.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: cellRect(c)))
        } else {
            layer.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 2.5), cornerRadius: 7, style: .continuous), with: .color(palette.blockShadow))
            layer.fill(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(GamesTankColors.sandSide))
            let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4)
            layer.fill(Path(roundedRect: top, cornerRadius: 6, style: .continuous), with: .color(GamesTankColors.sand))
            var crack = Path()
            crack.move(to: CGPoint(x: top.minX + top.width * 0.34, y: top.minY + top.height * 0.12))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.50, y: top.minY + top.height * 0.40))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.42, y: top.minY + top.height * 0.58))
            crack.addLine(to: CGPoint(x: top.minX + top.width * 0.56, y: top.minY + top.height * 0.80))
            layer.stroke(crack, with: .color(GamesTankColors.crack), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        if placing {
            ctx.stroke(Path(roundedRect: r, cornerRadius: 7, style: .continuous), with: .color(GamesTankColors.sandSide),
                       style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
        }
    }

    private func drawMines(_ ctx: inout GraphicsContext) {
        let tick = engine.tickNo
        for m in engine.mines where !m.dead {
            let p = point(Double(m.x), Double(m.y))
            let radius = CGFloat(TankConst.mineHalf) * GamesTankGeometry.pointsPerUnit
            // 불빛: 째깍(0.5초마다) · 마지막 1초 빨리(0.1초마다).
            let last = m.fuse <= TankConst.mineLastSecond
            let lightOn = reduceMotion ? true : (last ? (tick / 6) % 2 == 0 : (tick / 30) % 2 == 0)
            let kind: GamesTankArt.Kind = m.fuse > TankConst.mineFuse - 30 ? .mine0 : (last ? .mine2 : .mine1)
            let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            if let img = sprites[kind] {
                ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: disc.insetBy(dx: -2, dy: -2)))
                continue
            }
            ctx.fill(Path(ellipseIn: disc.offsetBy(dx: 0, dy: 2)), with: .color(palette.blockShadow))
            ctx.fill(Path(ellipseIn: disc), with: .color(GamesTankColors.mine))
            ctx.stroke(Path(ellipseIn: disc.insetBy(dx: 1.5, dy: 1.5)), with: .color(GamesTankColors.cream), lineWidth: 2)
            let core = disc.insetBy(dx: radius * 0.62, dy: radius * 0.62)
            ctx.fill(Path(ellipseIn: core), with: .color(lightOn ? GamesTankColors.cream : GamesTankColors.mine.opacity(0.6)))
            if lightOn && last {
                ctx.fill(Path(ellipseIn: core.insetBy(dx: -3, dy: -3)), with: .color(GamesTankColors.cream.opacity(0.35)))
            }
        }
    }

    // MARK: 탱크

    private func drawTank(_ ctx: inout GraphicsContext, slot: Int) {
        let t = engine.tanks[slot]
        let isMe = slot == 0
        let pos = drawPosition(slot: slot)
        let p = point(pos.x, pos.y)
        let scale: CGFloat = t.kind == .boss ? 1.33 : 1
        let s = cell * 0.94 * scale
        let hull = (isPreview ? nil : screen.hullAngles[slot]) ?? (isMe ? -Double.pi / 2 : TankScreen.axisAngle(ofAim: t.aim))
        let aim = TankScreen.angle(ofAim: t.aim)
        var layer = ctx
        // 큰 탱크 무적: 깜빡.
        if t.kind == .boss, t.invuln > 0, !reduceMotion, (engine.tickNo / 5) % 2 == 0 { layer.opacity = 0.5 }
        layer.translateBy(x: p.x, y: p.y)
        // 맞음(1.25초): 내 탱크가 납작해진다.
        if isMe, engine.phase == .hit { layer.scaleBy(x: 1.12, y: 0.72) }
        // 그림자.
        layer.fill(Path(ellipseIn: CGRect(x: -s * 0.48, y: -s * 0.40 + 3, width: s * 0.96, height: s * 0.86)),
                   with: .color(palette.blockShadow))
        // 차체(이동 방향).
        var hullLayer = layer
        hullLayer.rotate(by: .radians(hull + Double.pi / 2))
        drawHull(&hullLayer, s: s, isMe: isMe, kind: t.kind)
        // 방패(방패 방향 — 차체 · 포탑과 따로).
        if t.kind == .shield {
            var shieldLayer = layer
            shieldLayer.rotate(by: .radians(TankScreen.angle(ofAim: t.shieldDir) + Double.pi / 2))
            let r = CGRect(x: -s * 0.36, y: -s * 0.74, width: s * 0.72, height: s * 0.24)
            if let img = sprites[.shield] {
                // 그림은 정사각 칸(ART-UPLOAD 48×48 — 누운 원반 + 투명 여백)이다. 벡터의 납작한 칸(0.72 × 0.24)에 맞추면
                // 비율을 지키느라 1/3 크기로 줄거나(맞춤) 세로로 찌그러진다(늘림) — 같은 가운데의 정사각 칸에 놓는다.
                let box = CGRect(x: r.midX - r.width / 2, y: r.midY - r.width / 2, width: r.width, height: r.width)
                shieldLayer.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: box))
            } else {
                shieldLayer.fill(Path(ellipseIn: r), with: .color(GamesTankColors.shield))
                shieldLayer.stroke(Path(ellipseIn: r), with: .color(GamesTankColors.shieldEdge), lineWidth: 1.4)
                shieldLayer.stroke(Path(ellipseIn: r.insetBy(dx: s * 0.08, dy: s * 0.04)), with: .color(GamesTankColors.shieldEdge.opacity(0.5)),
                                   lineWidth: 0.8)
            }
        }
        // 포탑 + 포신(겨눔 방향).
        var turretLayer = layer
        turretLayer.rotate(by: .radians(aim + Double.pi / 2))
        drawTurret(&turretLayer, s: s, isMe: isMe, kind: t.kind)
        // 탄 아잉이(돌지 않음 — 늘 화면 쪽 얼굴).
        let riderSize = s * (t.kind == .boss ? 0.62 : 0.58)
        let riderRect = CGRect(x: -riderSize / 2, y: -riderSize * 0.56, width: riderSize, height: riderSize)
        let riderKind: GamesTankArt.Kind = isMe ? (engine.phase == .hit ? .riderMeHurt : .riderMe)
            : (t.kind == .boss ? .riderBoss : (t.kind == .stationary ? .riderEnemySleep : (t.kind == .rammer ? .riderEnemyAngry : .riderEnemy)))
        if let img = sprites[riderKind] ?? (isMe ? nil : sprites[.riderEnemy]) {
            layer.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: riderRect))
        } else if let face = isMe ? meRider : enemyRider {
            layer.draw(face, in: riderRect)
        } else {
            layer.fill(Path(ellipseIn: riderRect.insetBy(dx: riderSize * 0.08, dy: riderSize * 0.08)),
                       with: .color(isMe ? GamesTankColors.meRider : GamesTankColors.enRider))
        }
        // 호출 탱크: 머리 위 '!'(준비 · 모임 동안).
        if t.kind == .caller, t.callPrep > 0 || t.callLeft > 0 {
            let r = CGRect(x: -7, y: -s * 0.98, width: 14, height: 14)
            layer.fill(Path(ellipseIn: r), with: .color(GamesTankColors.alert))
            layer.stroke(Path(ellipseIn: r), with: .color(GamesTankColors.enOutline), lineWidth: 1)
            layer.draw(Text("!").font(.system(size: 10, weight: .black)).foregroundColor(GamesTankColors.enOutline),
                       at: CGPoint(x: r.midX, y: r.midY))
        }
        // 큰 탱크 체력(작은 칸).
        if t.kind == .boss {
            let n = max(0, t.hp)
            let pip: CGFloat = 7, gap: CGFloat = 2
            let total = CGFloat(n) * pip + CGFloat(max(0, n - 1)) * gap
            for i in 0..<n {
                let r = CGRect(x: -total / 2 + CGFloat(i) * (pip + gap), y: -s * 0.86, width: pip, height: 5)
                layer.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(GamesTankColors.stamp))
                layer.stroke(Path(roundedRect: r, cornerRadius: 2), with: .color(GamesTankColors.cream), lineWidth: 0.8)
            }
        }
    }

    /// 차체(앞이 위) — 네모 몸 + 양옆 바퀴띠 두 줄. 끈끈이 · 블록 탱크는 뒤에 작은 짐.
    private func drawHull(_ ctx: inout GraphicsContext, s: CGFloat, isMe: Bool, kind: TankKind) {
        let spriteKind: GamesTankArt.Kind = isMe ? .hullMe : (kind == .boss ? .hullBoss : .hullEnemy)
        if let img = sprites[spriteKind] {
            ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)))
        } else {
            let w = s * 0.90, h = s * 0.94
            let tw = w * 0.25
            let track = isMe ? GamesTankColors.meTrack : GamesTankColors.enTrack
            let tread = isMe ? GamesTankColors.meTread : GamesTankColors.enTread
            let body = isMe ? GamesTankColors.meHull : GamesTankColors.enHull
            let edge = isMe ? GamesTankColors.meTrack : GamesTankColors.enOutline
            for x in [-w / 2, w / 2 - tw] {
                let r = CGRect(x: x, y: -h / 2, width: tw, height: h)
                ctx.fill(Path(roundedRect: r, cornerRadius: tw * 0.45, style: .continuous), with: .color(track))
                ctx.stroke(Path(roundedRect: r, cornerRadius: tw * 0.45, style: .continuous), with: .color(edge), lineWidth: 1)
                var lines = Path()
                for i in 1..<6 {
                    let y = -h / 2 + h * CGFloat(i) / 6
                    lines.move(to: CGPoint(x: x + 1.5, y: y))
                    lines.addLine(to: CGPoint(x: x + tw - 1.5, y: y))
                }
                ctx.stroke(lines, with: .color(tread), lineWidth: 1.1)
            }
            let bodyRect = CGRect(x: -w / 2 + tw * 0.62, y: -h * 0.44, width: w - tw * 1.24, height: h * 0.88)
            ctx.fill(Path(roundedRect: bodyRect, cornerRadius: s * 0.14, style: .continuous), with: .color(body))
            ctx.stroke(Path(roundedRect: bodyRect, cornerRadius: s * 0.14, style: .continuous), with: .color(edge), lineWidth: 1.3)
            // 앞쪽 빛 한 줄(점토 윤기).
            ctx.fill(Path(roundedRect: CGRect(x: bodyRect.minX + 3, y: bodyRect.minY + 2.5, width: bodyRect.width - 6, height: 3), cornerRadius: 1.5),
                     with: .color(Color.white.opacity(0.22)))
        }
        // 짐(차체 뒤).
        switch kind {
        case .sticky:
            let r = CGRect(x: -s * 0.17, y: s * 0.40, width: s * 0.34, height: s * 0.26)
            if let img = sprites[.propSticky] { ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r)) } else {
                ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(GamesTankColors.caramel))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(GamesTankColors.enOutline), lineWidth: 1)
            }
        case .builder:
            let r = CGRect(x: -s * 0.16, y: s * 0.40, width: s * 0.32, height: s * 0.26)
            if let img = sprites[.propBlocks] { ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r)) } else {
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(GamesTankColors.sand))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(GamesTankColors.sandSide), lineWidth: 1)
            }
        default:
            break
        }
    }

    /// 포탑 + 포신(포신이 위) — 둥근 네모 포탑. 세 갈래는 포신 셋(±10 방향 번호), 돌진은 포탑이 없다(쏘지 않는다).
    private func drawTurret(_ ctx: inout GraphicsContext, s: CGFloat, isMe: Bool, kind: TankKind) {
        guard kind != .rammer else { return }
        let spriteKind: GamesTankArt.Kind = isMe ? .turretMe : (kind == .boss ? .turretBoss : (kind == .triple ? .turretTriple : .turretEnemy))
        if let img = sprites[spriteKind] {
            // 회전축 = 그림 한가운데(차체 그림과 같은 칸 · 같은 가운데 — ART-UPLOAD.md '도는 그림'). 포탑 가운데가 그림 가운데에 있고
            // 포신은 위로 나간다. 전에는 칸을 0.16 칸 위로 올려 그려, 가운데에 둔 포탑 그림이 겨눔에 따라 차체 둘레를 돌았다.
            ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)))
            return
        }
        let turret = isMe ? GamesTankColors.meTurret : GamesTankColors.enTurret
        let barrel = isMe ? GamesTankColors.meBarrel : GamesTankColors.enBarrel
        let edge = isMe ? GamesTankColors.meTrack : GamesTankColors.enOutline
        let bw = s * 0.17
        let spreads: [Double] = kind == .triple ? [-Double(TankConst.tripleSpread), 0, Double(TankConst.tripleSpread)] : [0]
        for k in spreads {
            var b = ctx
            b.rotate(by: .radians(k * Double.pi / 128))
            let r = CGRect(x: -bw / 2, y: -s * 0.66, width: bw, height: s * 0.52)
            b.fill(Path(roundedRect: r, cornerRadius: bw * 0.3), with: .color(barrel))
            b.stroke(Path(roundedRect: r, cornerRadius: bw * 0.3), with: .color(edge), lineWidth: 1)
            b.fill(Path(roundedRect: CGRect(x: -bw * 0.62, y: -s * 0.68, width: bw * 1.24, height: s * 0.09), cornerRadius: 1.5),
                   with: .color(edge))
        }
        let t = s * 0.52
        let r = CGRect(x: -t / 2, y: -t / 2 + s * 0.02, width: t, height: t)
        ctx.fill(Path(roundedRect: r, cornerRadius: t * 0.32, style: .continuous), with: .color(turret))
        ctx.stroke(Path(roundedRect: r, cornerRadius: t * 0.32, style: .continuous), with: .color(edge), lineWidth: 1.2)
    }

    // MARK: 포탄 · 효과

    private func drawShells(_ ctx: inout GraphicsContext) {
        let radius = CGFloat(TankConst.shellHalf) * GamesTankGeometry.pointsPerUnit
        for shell in engine.shells where !shell.dead {
            guard let pos = isPreview ? (Double(shell.x), Double(shell.y)) : screen.game.drawPosition(shellID: shell.id) else { continue }
            let p = point(pos.x, pos.y)
            let r = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
            let mine = shell.owner == 0
            if let img = sprites[mine ? .shellMe : .shellEnemy] {
                ctx.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r.insetBy(dx: -1.5, dy: -1.5)))
                continue
            }
            ctx.fill(Path(ellipseIn: r.offsetBy(dx: 0, dy: 1.5)), with: .color(palette.blockShadow))
            ctx.fill(Path(ellipseIn: r), with: .color(mine ? GamesTankColors.shellMe : GamesTankColors.shellEn))
            ctx.stroke(Path(ellipseIn: r), with: .color(mine ? GamesTankColors.meTrack : GamesTankColors.shellEnEdge), lineWidth: 1.2)
            ctx.fill(Path(ellipseIn: CGRect(x: r.minX + radius * 0.45, y: r.minY + radius * 0.35, width: radius * 0.6, height: radius * 0.45)),
                     with: .color(Color.white.opacity(0.6)))
        }
    }

    private func drawEffects(_ ctx: inout GraphicsContext) {
        for fx in screen.effects where !isPreview {
            let life = TankScreen.effectLife(fx.kind)
            let t = min(1, max(0, (screen.clock - fx.born) / life))
            let a = 1 - t
            let p = point(Double(fx.x), Double(fx.y))
            switch fx.kind {
            case .boom:
                // 지뢰 펑 — 터짐 범위(엔진 `mineReach`)까지 단번에 부푼다(범위가 곧 규칙이라 원 끝이 범위 끝이다).
                let reach = CGFloat(TankConst.mineReach) * GamesTankGeometry.pointsPerUnit
                let radius = reach * CGFloat(0.6 + 0.4 * min(1, t * 2))
                let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                if let img = sprites[.fxBoom] {
                    var l = ctx
                    l.opacity = a
                    l.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: disc))
                } else {
                    ctx.fill(Path(ellipseIn: disc), with: .color(GamesTankColors.shellEn.opacity(0.55 * a)))
                    let core = disc.insetBy(dx: radius * 0.38, dy: radius * 0.38)
                    ctx.fill(Path(ellipseIn: core), with: .color(GamesTankColors.alert.opacity(0.95 * a)))
                    ctx.fill(Path(ellipseIn: core.insetBy(dx: core.width * 0.28, dy: core.height * 0.28)), with: .color(GamesTankColors.cream.opacity(a)))
                    ctx.stroke(Path(ellipseIn: disc), with: .color(GamesTankColors.mine.opacity(0.9 * a)), lineWidth: 3)
                    shards(&ctx, at: p, count: 8, reach: radius * 1.12, alpha: a, color: GamesTankColors.sandSide)
                }
            case .blockBreak:
                shards(&ctx, at: p, count: 6, reach: cell * 0.8 * CGFloat(t), alpha: a, color: GamesTankColors.sandSide)
            case .enemyDown, .meHit:
                let radius = cell * CGFloat(0.3 + 0.5 * t)
                let disc = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                if let img = sprites[.fxHit] {
                    var l = ctx
                    l.opacity = a
                    l.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: disc))
                } else {
                    let color = fx.kind == .meHit ? GamesTankColors.meHull : Color.white
                    ctx.fill(Path(ellipseIn: disc), with: .color(color.opacity(0.28 * a)))
                    ctx.stroke(Path(ellipseIn: disc), with: .color(color.opacity(0.8 * a)), lineWidth: 2)
                    shards(&ctx, at: p, count: 5, reach: radius * 1.1, alpha: a, color: fx.kind == .meHit ? GamesTankColors.meTrack : GamesTankColors.enHull)
                }
            case .bossHit:
                let radius = cell * CGFloat(0.5 + 0.5 * t)
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(GamesTankColors.alert.opacity(a)), lineWidth: 3)
            case .reflect, .bounce:
                sparkle(&ctx, at: p, size: 7 * CGFloat(a) + 2, alpha: a)
            case .fizzle:
                let radius = 3 + 6 * CGFloat(t)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(palette.subtext.opacity(0.45 * a)))
            }
        }
    }

    /// 조각 몇 개가 가운데에서 바깥으로(정해진 각 — 같은 효과는 같은 그림).
    private func shards(_ ctx: inout GraphicsContext, at p: CGPoint, count: Int, reach: CGFloat, alpha: Double, color: Color) {
        for i in 0..<count {
            let ang = Double(i) / Double(count) * 2 * Double.pi + 0.3
            let q = CGPoint(x: p.x + CGFloat(cos(ang)) * reach, y: p.y + CGFloat(sin(ang)) * reach)
            let r = CGRect(x: q.x - 2.5, y: q.y - 2.5, width: 5, height: 5)
            if i % 2 == 0, let img = sprites[.shardA] { var l = ctx; l.opacity = alpha; l.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r.insetBy(dx: -2, dy: -2))); continue }
            if i % 2 == 1, let img = sprites[.shardB] { var l = ctx; l.opacity = alpha; l.draw(img.image, in: GamesTankSpriteFit.fit(img.size, in: r.insetBy(dx: -2, dy: -2))); continue }
            ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(color.opacity(alpha)))
        }
    }

    private func sparkle(_ ctx: inout GraphicsContext, at p: CGPoint, size: CGFloat, alpha: Double) {
        var star = Path()
        star.move(to: CGPoint(x: p.x, y: p.y - size))
        star.addLine(to: CGPoint(x: p.x + size * 0.25, y: p.y - size * 0.25))
        star.addLine(to: CGPoint(x: p.x + size, y: p.y))
        star.addLine(to: CGPoint(x: p.x + size * 0.25, y: p.y + size * 0.25))
        star.addLine(to: CGPoint(x: p.x, y: p.y + size))
        star.addLine(to: CGPoint(x: p.x - size * 0.25, y: p.y + size * 0.25))
        star.addLine(to: CGPoint(x: p.x - size, y: p.y))
        star.addLine(to: CGPoint(x: p.x - size * 0.25, y: p.y - size * 0.25))
        star.closeSubpath()
        ctx.fill(star, with: .color(Color.white.opacity(0.9 * alpha)))
    }
}
