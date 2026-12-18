import SwiftUI

// 언덕 묘기 코스(12-18) 그림 — 맥 `HillDrawing` · 아이폰 `GamesHillDrawing` 이 같이 쓴다(안드로이드 `HillStuntPainter.kt` 와 같은 모양).
// 시험판 `.claude/games-fb-1212/hill/rider-draw-1218.js` 의 drawGround(끊김 · 어둠) · drawPieces(물 · 가속 판 · 다리 · 고리) 를 옮겼다.

/// 그릴 색(판의 팔레트에서 넘긴다).
package struct HillStuntInk {
    package var dirt: Color
    package var dirtLit: Color
    package var grass: Color
    package var grassLight: Color
    package var glow: Color

    package init(dirt: Color, dirtLit: Color, grass: Color, grassLight: Color, glow: Color) {
        self.dirt = dirt
        self.dirtLit = dirtLit
        self.grass = grass
        self.grassLight = grassLight
        self.glow = glow
    }
}

/// 세계(m) → 논리 화면(px).
package struct HillStuntProjection {
    package var ppm: CGFloat
    package var height: CGFloat
    package var sx: (CGFloat) -> CGFloat
    package var sy: (CGFloat) -> CGFloat

    package init(ppm: CGFloat, height: CGFloat, sx: @escaping (CGFloat) -> CGFloat, sy: @escaping (CGFloat) -> CGFloat) {
        self.ppm = ppm
        self.height = height
        self.sx = sx
        self.sy = sy
    }
}

package enum HillStuntDrawing {
    static let q = Double(HillFixed.one)
    static let wood = Color(.sRGB, red: 0.62, green: 0.42, blue: 0.25, opacity: 1)
    static let woodLit = Color(.sRGB, red: 0.80, green: 0.60, blue: 0.38, opacity: 1)
    static let deepDark = Color(.sRGB, red: 3 / 255, green: 4 / 255, blue: 10 / 255, opacity: 1)

    /// 골짜기 · 다리 칸(땅을 끊고 그 칸은 어둠 · 다리 널로 그린다).
    package static func isVoid(_ course: HillStuntCourse, node i: Int64) -> Bool {
        guard let z = course.zone(atNode: i) else { return false }
        switch z.piece {
        case .kicker: return i > Int64(z.lipN) && i < Int64(z.landN)
        case .bridge: return i > Int64(z.anchorN) && i <= Int64(z.anchorN + z.spanN)
        default: return false
        }
    }

    /// 땅 점들을 끊긴 데 없는 줄들로 나눈다(고전 코스면 통째 한 줄).
    package static func runs(firstNode: Int64, points: [CGPoint], course: HillStuntCourse?) -> [(firstNode: Int64, points: [CGPoint])] {
        guard let course else { return [(firstNode, points)] }
        var out: [(firstNode: Int64, points: [CGPoint])] = []
        var start: Int64 = 0
        var run: [CGPoint] = []
        for (k, p) in points.enumerated() {
            let i = firstNode + Int64(k)
            if isVoid(course, node: i) {
                if !run.isEmpty { out.append((start, run)) }
                run = []
                continue
            }
            if run.isEmpty { start = i }
            run.append(p)
        }
        if !run.isEmpty { out.append((start, run)) }
        return out
    }

    static func meters(_ raw: Int64) -> CGFloat { CGFloat(Double(raw) / q) }
    static func nodeY(_ game: HillGame, _ i: Int64) -> CGFloat { meters(game.terrain.nodeHeight(i)) }

    /// 골짜기 · 다리 밑: 아래로 어두워지는 어둠(땅보다 먼저).
    package static func drawVoids(_ c: inout GraphicsContext, game: HillGame, firstNode: Int64, count: Int, view: HillStuntProjection, ink: HillStuntInk) {
        guard let course = game.terrain.stunt, count > 0 else { return }
        var i = firstNode
        let last = firstNode + Int64(count) - 1
        while i <= last {
            guard isVoid(course, node: i) else {
                i += 1
                continue
            }
            let i0 = i
            while i + 1 <= last && isVoid(course, node: i + 1) { i += 1 }
            let i1 = i
            let xa = view.sx(CGFloat(i0 - 1) * 0.5)
            let xb = view.sx(CGFloat(i1 + 1) * 0.5)
            // 점프대 골은 땅 높이(밑 선)부터 어둡다 — 두 점프대 사이 위쪽은 하늘이 보인다. 다리 밑은 널 높이부터.
            var top = min(view.sy(nodeY(game, i0 - 1)), view.sy(nodeY(game, i1 + 1)))
            if let z = course.zone(atNode: i0), z.piece == .kicker {
                top = min(view.sy(meters(course.lineAt(z, node: i0 - 1))), view.sy(meters(course.lineAt(z, node: i1 + 1))))
            }
            c.fill(Path(CGRect(x: xa, y: top, width: xb - xa, height: view.height + 40 - top)), with: .linearGradient(
                Gradient(colors: [ink.dirt, deepDark]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + 120)))
            i += 1
        }
    }

    /// 땅 뒤: 고리(받침 · 둥근 길).
    package static func drawBack(_ c: inout GraphicsContext, game: HillGame, view: HillStuntProjection, width: CGFloat, ink: HillStuntInk) {
        guard let course = game.terrain.stunt else { return }
        for z in course.zones where z.piece == .loop {
            let xa = view.sx(CGFloat(z.startN) * 0.5)
            let xb = view.sx(CGFloat(z.endN) * 0.5)
            guard xb > -80, xa < width + 80 else { continue }
            let ex = CGFloat(z.entryN) * 0.5
            let base = meters(game.terrain.ground(at: Int64(z.entryN) * HillTerrain.node))
            let radiusM = meters(HillStunt.loopR)
            let cx = view.sx(ex)
            let cy = view.sy(base + radiusM)
            let r = radiusM * view.ppm
            let t = 0.55 * view.ppm
            let foot = view.sy(base) + 1
            for s in [CGFloat(-1), 1] {
                var leg = Path()
                leg.move(to: CGPoint(x: cx + s * (r + t * 0.2), y: cy))
                leg.addLine(to: CGPoint(x: cx + s * (r + t * 1.4), y: foot))
                leg.addLine(to: CGPoint(x: cx + s * (r - t * 0.6), y: foot))
                leg.closeSubpath()
                c.fill(leg, with: .color(ink.dirt))
            }
            func ring(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)) }
            c.stroke(ring(r + t / 2), with: .color(ink.dirt), lineWidth: t)
            c.stroke(ring(r + t * 0.62), with: .color(ink.dirtLit.opacity(0.6)), lineWidth: 1.2)
            c.stroke(ring(r + 1), with: .color(ink.grass), lineWidth: 4)
            c.stroke(ring(r - 1.2), with: .color(ink.grassLight.opacity(0.45)), lineWidth: 1.2)
        }
    }

    /// 땅 앞: 웅덩이 물 · 가속 판 · 다리(널 · 기둥 · 밧줄).
    package static func drawFront(_ c: inout GraphicsContext, game: HillGame, view: HillStuntProjection, width: CGFloat, ink: HillStuntInk) {
        guard let course = game.terrain.stunt else { return }
        let now = CGFloat(game.tick)
        for z in course.zones {
            let xa = view.sx(CGFloat(z.startN) * 0.5)
            let xb = view.sx(CGFloat(z.endN) * 0.5)
            guard xb > -80, xa < width + 80 else { continue }
            if z.piece == .pit {
                let line = meters(course.lineAt(z, node: Int64(z.lipN)))
                let top = view.sy(line - 1.15)
                let bottom = view.sy(line - 4)
                let x0 = view.sx(CGFloat(z.lipN) * 0.5)
                let x1 = view.sx(CGFloat(z.lipN + z.widthN) * 0.5)
                c.fill(Path(CGRect(x: x0, y: top, width: x1 - x0, height: bottom - top)), with: .linearGradient(
                    Gradient(colors: [Color(.sRGB, red: 110 / 255, green: 190 / 255, blue: 1, opacity: 0.62),
                                      Color(.sRGB, red: 40 / 255, green: 90 / 255, blue: 200 / 255, opacity: 0.75)]),
                    startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
                var wave = Path()
                var x = x0
                wave.move(to: CGPoint(x: x, y: top))
                while x <= x1 {
                    wave.addLine(to: CGPoint(x: x, y: top + sin((x + now * 0.6) * 0.35) * 0.8))
                    x += 2
                }
                c.stroke(wave, with: .color(Color(.sRGB, red: 220 / 255, green: 240 / 255, blue: 1, opacity: 0.85)), lineWidth: 1.2)
            }
            if z.hasBoost { drawBoost(&c, game: game, from: z.boostFrom, to: z.boostTo, view: view, ink: ink, now: now) }
            if z.piece == .kicker { drawKicker(&c, game: game, course: course, zone: z, view: view, ink: ink, now: now) }
            if z.piece == .bridge { drawBridge(&c, game: game, zone: z, view: view, now: now) }
        }
    }

    private static func drawBoost(_ c: inout GraphicsContext, game: HillGame, from: Int, to: Int, view: HillStuntProjection, ink: HillStuntInk,
                                  now: CGFloat) {
        let pts = (from...to).map { CGPoint(x: view.sx(CGFloat($0) * 0.5), y: view.sy(nodeY(game, Int64($0)))) }
        guard pts.count >= 2 else { return }
        var path = Path()
        path.addLines(pts)
        c.stroke(path, with: .color(ink.glow.opacity(0.95)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
        c.stroke(path, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        // 흐르는 화살 셋(>)
        let n = CGFloat(pts.count - 1)
        let phase = CGFloat(Int(now) % 40) / 40
        for k in 0..<3 {
            let t = ((CGFloat(k) / 3 + phase).truncatingRemainder(dividingBy: 1)) * n
            let j = min(pts.count - 2, Int(t))
            let f = t - CGFloat(j)
            let x = pts[j].x + (pts[j + 1].x - pts[j].x) * f
            let y = pts[j].y + (pts[j + 1].y - pts[j].y) * f - 7
            var chevron = Path()
            chevron.move(to: CGPoint(x: x - 3, y: y - 3.5))
            chevron.addLine(to: CGPoint(x: x + 1, y: y))
            chevron.addLine(to: CGPoint(x: x - 3, y: y + 3.5))
            c.stroke(chevron, with: .color(ink.glow.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    private static func drawBridge(_ c: inout GraphicsContext, game: HillGame, zone z: HillStuntZone, view: HillStuntProjection, now: CGFloat) {
        let ppm = view.ppm
        let deckY = nodeY(game, Int64(z.anchorN))
        let deckY2 = nodeY(game, Int64(z.anchorN + z.spanN + 1))
        // 기둥 · 밧줄
        let posts = [(CGFloat(z.anchorN) * 0.5 - 0.1, deckY), (CGFloat(z.anchorN + z.spanN + 1) * 0.5 + 0.1, deckY2)]
        for (x, y) in posts {
            var post = Path()
            post.move(to: CGPoint(x: view.sx(x), y: view.sy(y)))
            post.addLine(to: CGPoint(x: view.sx(x), y: view.sy(y + 1.1)))
            c.stroke(post, with: .color(wood), style: StrokeStyle(lineWidth: max(1.5, 0.14 * ppm), lineCap: .round))
        }
        var rope = Path()
        rope.move(to: CGPoint(x: view.sx(posts[0].0), y: view.sy(posts[0].1 + 1.0)))
        rope.addQuadCurve(to: CGPoint(x: view.sx(posts[1].0), y: view.sy(posts[1].1 + 1.0)),
                          control: CGPoint(x: view.sx((posts[0].0 + posts[1].0) / 2), y: view.sy((posts[0].1 + posts[1].1) / 2 + 0.35)))
        c.stroke(rope, with: .color(woodLit.opacity(0.9)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        // 널(밟으면 흔들리고 0.35초 뒤 떨어진다)
        let touched = game.stunt?.touched ?? []
        for p in 0..<z.planks {
            let key = z.index * 1_000 + p
            let touchTick = touched.first { $0.key == key }?.tick
            let fallen = game.terrain.fallenPlanks.contains(key)
            let x0 = CGFloat(z.anchorN + 1 + 2 * p) * 0.5 - 0.25 + 0.04
            let w: CGFloat = 1 - 0.08
            var drop: CGFloat = 0
            var rot: CGFloat = 0
            if fallen, let touchTick {
                let t = (now - CGFloat(touchTick + HillStunt.plankDelay)) / 120
                if t > 2 { continue }
                drop = 4.9 * t * t
                rot = t * (p % 2 == 1 ? 1.2 : -1.0)
            }
            let shake: CGFloat = touchTick != nil && !fallen ? sin(now * 1.7 + CGFloat(p)) * 0.03 : 0
            let y = deckY + (deckY2 - deckY) * (CGFloat(p) + 0.5) / CGFloat(z.planks) - drop + shake
            var plank = c
            plank.translateBy(x: view.sx(x0 + w / 2), y: view.sy(y))
            plank.rotate(by: .radians(Double(rot)))
            let rect = Path(roundedRect: CGRect(x: -w / 2 * ppm, y: -0.02 * ppm, width: w * ppm, height: 0.2 * ppm), cornerRadius: 1.5)
            plank.fill(rect, with: .color(touchTick != nil ? woodLit : wood))
            plank.stroke(rect, with: .color(Color(.sRGB, red: 40 / 255, green: 24 / 255, blue: 12 / 255, opacity: 0.65)), lineWidth: 0.8)
        }
    }
}
