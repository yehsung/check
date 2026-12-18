import SwiftUI

// 언덕 묘기 코스 점프대 그림(12-18 · 대표 #d_xIpOdmqn7Ikb 메모 "점프대가 별론데 좀 더 잘 표현해봐").
// 땅이 솟은 모양만으로는 점프대로 안 읽혀서, 오르막(뜀판)과 건너편 내리막(받이판)을 지은 구조물로 그린다.
// 물리는 그대로(땅 높이 · 골 칸은 엔진이 정한다) — 그림만 덧입힌다. 골은 밑 선 높이부터 어둡고, 양쪽 벼랑에 바위 결.

/// 점프대 그림 갈래(방향 고르기 시안 — 대표가 하나를 고르면 그 하나만 남긴다).
package enum HillKickerStyle: String, CaseIterable, Sendable {
    case wood
    case steel
    case neon
}

extension HillStuntDrawing {
    /// 시안 고르기 동안만 바꾼다(렌더 시험). 기본은 나무.
    nonisolated(unsafe) package static var kickerStyle: HillKickerStyle = .wood

    /// 땅 줄 점에서 점프대 두 판(뜀판 · 받이판) 칸을 밑 선 높이로 내린다 — 풀 · 흙은 판 밑에 평평히 깔리고, 판은 그 위에 지은 것으로 보인다.
    package static func flattenRamps(firstNode: Int64, points: [CGPoint], game: HillGame, view: HillStuntProjection) -> [CGPoint] {
        guard let course = game.terrain.stunt else { return points }
        return points.enumerated().map { k, p in
            let i = firstNode + Int64(k)
            guard let z = course.zone(atNode: i), z.piece == .kicker,
                  (i >= Int64(z.rampN) && i <= Int64(z.lipN)) || (i >= Int64(z.landN) && i <= Int64(z.shapeEndN)) else { return p }
            return CGPoint(x: p.x, y: view.sy(meters(course.lineAt(z, node: i))))
        }
    }

    private struct Ramp {
        var deck: [CGPoint]
        var base: [CGPoint]
        var nodes: [Int]
        /// 뜀판이면 끝(오른쪽)이 입술, 받이판이면 처음(왼쪽)이 벼랑 끝.
        var takeoff: Bool

        /// 덮개 → 밑 선(거꾸로)을 한 고리로(`addLines` 는 새 부분 경로를 열어서 쓰지 않는다).
        var body: Path {
            var p = Path()
            guard let first = deck.first else { return p }
            p.move(to: first)
            for q in deck.dropFirst() { p.addLine(to: q) }
            for q in base.reversed() { p.addLine(to: q) }
            p.closeSubpath()
            return p
        }

        var deckPath: Path {
            var p = Path()
            p.addLines(deck)
            return p
        }
    }

    static func drawKicker(_ c: inout GraphicsContext, game: HillGame, course: HillStuntCourse, zone z: HillStuntZone,
                           view: HillStuntProjection, ink: HillStuntInk, now: CGFloat) {
        func deckPoint(_ i: Int) -> CGPoint { CGPoint(x: view.sx(CGFloat(i) * 0.5), y: view.sy(nodeY(game, Int64(i)))) }
        func basePoint(_ i: Int) -> CGPoint {
            CGPoint(x: view.sx(CGFloat(i) * 0.5), y: view.sy(meters(course.lineAt(z, node: Int64(i)))))
        }
        func ramp(_ nodes: [Int], takeoff: Bool) -> Ramp {
            Ramp(deck: nodes.map(deckPoint), base: nodes.map(basePoint), nodes: nodes, takeoff: takeoff)
        }
        let takeoff = ramp(Array(z.rampN...z.lipN), takeoff: true)
        let landing = ramp(Array(z.landN...z.shapeEndN), takeoff: false)
        drawCliffs(&c, lip: basePoint(z.lipN), land: basePoint(z.landN), view: view, ink: ink)
        for r in [takeoff, landing] {
            switch kickerStyle {
            case .wood: drawWoodRamp(&c, r, view: view)
            case .steel: drawSteelRamp(&c, r, view: view)
            case .neon: drawNeonRamp(&c, r, view: view, now: now)
            }
        }
    }

    /// 골 양쪽 벼랑: 밝은 바위 결이 아래로 옅어진다.
    private static func drawCliffs(_ c: inout GraphicsContext, lip: CGPoint, land: CGPoint, view: HillStuntProjection, ink: HillStuntInk) {
        let w = max(4, 0.32 * view.ppm)
        let depth = 3.2 * view.ppm
        for (top, inward) in [(lip, CGFloat(-1)), (land, CGFloat(1))] {
            let x0 = inward < 0 ? top.x - w : top.x
            c.fill(Path(CGRect(x: x0, y: top.y, width: w, height: depth)), with: .linearGradient(
                Gradient(colors: [ink.dirtLit.opacity(0.85), ink.dirtLit.opacity(0)]),
                startPoint: CGPoint(x: 0, y: top.y), endPoint: CGPoint(x: 0, y: top.y + depth)))
            // 층 결(짧은 가로 금 넷)
            for k in 0..<4 {
                let y = top.y + (CGFloat(k) + 0.6) * depth / 5
                var crack = Path()
                crack.move(to: CGPoint(x: top.x, y: y))
                crack.addLine(to: CGPoint(x: top.x + inward * w * (k % 2 == 0 ? 1.6 : 1.1), y: y + 2))
                c.stroke(crack, with: .color(ink.dirt.opacity(0.7 - Double(k) * 0.12)), lineWidth: 1.2)
            }
            var edge = Path()
            edge.move(to: top)
            edge.addLine(to: CGPoint(x: top.x, y: top.y + depth * 0.8))
            c.stroke(edge, with: .linearGradient(Gradient(colors: [ink.grassLight.opacity(0.55), ink.grassLight.opacity(0)]),
                                                 startPoint: top, endPoint: CGPoint(x: top.x, y: top.y + depth * 0.8)), lineWidth: 1.2)
        }
    }

    // MARK: 나무 점프대 — 판자 덮개 · 받침 기둥 · X 버팀 · 입술 빨강 · 하양 띠

    private static func drawWoodRamp(_ c: inout GraphicsContext, _ r: Ramp, view: HillStuntProjection) {
        let ppm = view.ppm
        let dark = Color(.sRGB, red: 0.47, green: 0.30, blue: 0.16, opacity: 1)
        let beam = Color(.sRGB, red: 0.68, green: 0.47, blue: 0.27, opacity: 1)
        let brace = Color(.sRGB, red: 0.33, green: 0.20, blue: 0.10, opacity: 1)
        let seam = Color(.sRGB, red: 0.24, green: 0.13, blue: 0.06, opacity: 0.75)
        let body = r.body
        c.fill(body, with: .color(dark))
        var inside = c
        inside.clip(to: body)
        let posts = stride(from: 0, to: r.nodes.count, by: 2).map { $0 }
        for (a, b) in zip(posts, posts.dropFirst()) {
            var x = Path()
            x.move(to: r.base[a]); x.addLine(to: r.deck[b])
            x.move(to: r.deck[a]); x.addLine(to: r.base[b])
            inside.stroke(x, with: .color(brace.opacity(0.85)), lineWidth: max(1.2, 0.06 * ppm))
        }
        for k in posts {
            var post = Path()
            post.move(to: r.base[k]); post.addLine(to: r.deck[k])
            inside.stroke(post, with: .color(beam), lineWidth: max(1.6, 0.11 * ppm))
        }
        // 덮개 판자(두께 약 0.24 m) + 이음매
        let thick = max(6, 0.24 * ppm)
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: thick / 2), with: .color(woodLit), style: StrokeStyle(lineWidth: thick, lineJoin: .round))
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: thick), with: .color(seam), lineWidth: 1)
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: 0.8), with: .color(.white.opacity(0.35)), lineWidth: 1)
        for (k, p) in r.deck.enumerated() where k > 0 && k < r.deck.count - 1 {
            var s = Path()
            s.move(to: CGPoint(x: p.x, y: p.y + 1)); s.addLine(to: CGPoint(x: p.x, y: p.y + thick - 1))
            c.stroke(s, with: .color(seam), lineWidth: 0.8)
        }
        // 입술(뜀판 끝 · 받이판 처음) 빨강 · 하양 띠
        drawLipStripes(&c, r, thick: thick, colors: [Color(.sRGB, red: 0.92, green: 0.26, blue: 0.24, opacity: 1), .white])
    }

    // MARK: 철제 점프대 — 강철 판 · 트러스 · 입술 노랑 · 검정 빗금 · 주황 등

    private static func drawSteelRamp(_ c: inout GraphicsContext, _ r: Ramp, view: HillStuntProjection) {
        let ppm = view.ppm
        let body = r.body
        let top = r.deck.map(\.y).min() ?? 0
        let bottom = r.base.map(\.y).max() ?? 0
        c.fill(body, with: .linearGradient(Gradient(colors: [Color(.sRGB, red: 0.34, green: 0.39, blue: 0.50, opacity: 1),
                                                             Color(.sRGB, red: 0.13, green: 0.15, blue: 0.21, opacity: 1)]),
                                           startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
        var inside = c
        inside.clip(to: body)
        let truss = Color(.sRGB, red: 0.66, green: 0.72, blue: 0.82, opacity: 0.6)
        let posts = stride(from: 0, to: r.nodes.count, by: 2).map { $0 }
        for (a, b) in zip(posts, posts.dropFirst()) {
            var d = Path()
            if (a / 2) % 2 == 0 { d.move(to: r.base[a]); d.addLine(to: r.deck[b]) } else { d.move(to: r.deck[a]); d.addLine(to: r.base[b]) }
            inside.stroke(d, with: .color(truss), lineWidth: 1.3)
        }
        for k in posts {
            var post = Path()
            post.move(to: r.base[k]); post.addLine(to: r.deck[k])
            inside.stroke(post, with: .color(truss), lineWidth: 1.3)
        }
        let thick = max(4, 0.16 * ppm)
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: thick / 2), with: .color(Color(.sRGB, red: 0.80, green: 0.84, blue: 0.90, opacity: 1)),
                 style: StrokeStyle(lineWidth: thick, lineJoin: .round))
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: 0.8), with: .color(.white.opacity(0.85)), lineWidth: 1.2)
        c.stroke(r.deckPath.offsetBy(dx: 0, dy: thick), with: .color(Color(.sRGB, red: 0.08, green: 0.09, blue: 0.13, opacity: 0.8)), lineWidth: 1)
        // 덮개 위 주황 등(1.5 m 마다 · 둘레 빛)
        for (k, p) in r.deck.enumerated() where k % 3 == 1 {
            let lamp = CGPoint(x: p.x, y: p.y + thick / 2)
            c.fill(Path(ellipseIn: CGRect(x: lamp.x - 6, y: lamp.y - 6, width: 12, height: 12)), with: .radialGradient(
                Gradient(colors: [Color(.sRGB, red: 1, green: 0.72, blue: 0.25, opacity: 0.55), Color(.sRGB, red: 1, green: 0.72, blue: 0.25, opacity: 0)]),
                center: lamp, startRadius: 0, endRadius: 6))
            c.fill(Path(ellipseIn: CGRect(x: lamp.x - 1.6, y: lamp.y - 1.6, width: 3.2, height: 3.2)),
                   with: .color(Color(.sRGB, red: 1, green: 0.86, blue: 0.55, opacity: 1)))
        }
        drawHazardFace(&c, r, view: view)
    }

    /// 입술 앞면(뜀판 끝 · 받이판 처음의 세로 면)에 노랑 · 검정 빗금.
    private static func drawHazardFace(_ c: inout GraphicsContext, _ r: Ramp, view: HillStuntProjection) {
        let k = r.takeoff ? r.deck.count - 1 : 0
        let topY = r.deck[k].y
        let bottomY = r.base[k].y
        guard bottomY - topY > 3 else { return }
        let w = max(5, 0.3 * view.ppm)
        let x0 = r.takeoff ? r.deck[k].x - w : r.deck[k].x
        let rect = CGRect(x: x0, y: topY, width: w, height: bottomY - topY)
        c.fill(Path(rect), with: .color(Color(.sRGB, red: 1, green: 0.80, blue: 0.16, opacity: 1)))
        var stripes = c
        stripes.clip(to: Path(rect))
        var y = topY - w
        while y < bottomY + w {
            var s = Path()
            s.move(to: CGPoint(x: x0, y: y)); s.addLine(to: CGPoint(x: x0 + w, y: y + w))
            s.addLine(to: CGPoint(x: x0 + w, y: y + w + 4)); s.addLine(to: CGPoint(x: x0, y: y + 4))
            s.closeSubpath()
            stripes.fill(s, with: .color(Color(.sRGB, red: 0.08, green: 0.08, blue: 0.1, opacity: 1)))
            y += 8
        }
    }

    // MARK: 빛나는 점프대 — 남보라 유리 몸통 · 분홍 빛 테두리 · 오르는 화살

    private static func drawNeonRamp(_ c: inout GraphicsContext, _ r: Ramp, view: HillStuntProjection, now: CGFloat) {
        let ppm = view.ppm
        let pink = Color(.sRGB, red: 1, green: 0.42, blue: 0.78, opacity: 1)
        let body = r.body
        c.fill(body, with: .color(Color(.sRGB, red: 0.17, green: 0.11, blue: 0.36, opacity: 0.92)))
        var inside = c
        inside.clip(to: body)
        for step in 1...4 {
            inside.stroke(r.deckPath.offsetBy(dx: 0, dy: CGFloat(step) * 0.3 * ppm), with: .color(pink.opacity(0.16)), lineWidth: 1)
        }
        for k in stride(from: 0, to: r.nodes.count, by: 2) {
            var v = Path()
            v.move(to: r.base[k]); v.addLine(to: r.deck[k])
            inside.stroke(v, with: .color(pink.opacity(0.12)), lineWidth: 1)
        }
        let deck = r.deckPath
        c.stroke(deck, with: .color(pink.opacity(0.16)), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
        c.stroke(deck, with: .color(pink.opacity(0.35)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        c.stroke(deck, with: .color(pink), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        c.stroke(deck, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        // 입술 세로 빛 막대
        let k = r.takeoff ? r.deck.count - 1 : 0
        var bar = Path()
        bar.move(to: r.deck[k]); bar.addLine(to: r.base[k])
        c.stroke(bar, with: .color(pink.opacity(0.3)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        c.stroke(bar, with: .color(pink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        // 뜀판 위로 오르는 화살 셋(^ 모양이 아니라 진행 쪽 >)
        guard r.takeoff, r.deck.count >= 3 else { return }
        let n = CGFloat(r.deck.count - 1)
        let phase = CGFloat(Int(now) % 50) / 50
        for a in 0..<3 {
            let t = ((CGFloat(a) / 3 + phase).truncatingRemainder(dividingBy: 1)) * n
            let j = min(r.deck.count - 2, Int(t))
            let f = t - CGFloat(j)
            let p0 = r.deck[j], p1 = r.deck[j + 1]
            let x = p0.x + (p1.x - p0.x) * f
            let y = p0.y + (p1.y - p0.y) * f - 9
            var chev = Path()
            chev.move(to: CGPoint(x: x - 3.5, y: y - 4)); chev.addLine(to: CGPoint(x: x + 1.5, y: y)); chev.addLine(to: CGPoint(x: x - 3.5, y: y + 4))
            c.stroke(chev, with: .color(pink.opacity(0.95)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }

    /// 입술 쪽 덮개 1 m 를 두 색 띠로(0.25 m 씩 번갈아).
    private static func drawLipStripes(_ c: inout GraphicsContext, _ r: Ramp, thick: CGFloat, colors: [Color]) {
        let span = min(r.deck.count - 1, 2)
        guard span >= 1 else { return }
        let idx = r.takeoff ? Array((r.deck.count - 1 - span)...(r.deck.count - 1)) : Array(0...span)
        var seg = 0
        for (a, b) in zip(idx, idx.dropFirst()) {
            let p0 = r.deck[a], p1 = r.deck[b]
            for h in 0..<2 {
                let t0 = CGFloat(h) / 2, t1 = CGFloat(h + 1) / 2
                var s = Path()
                s.move(to: CGPoint(x: p0.x + (p1.x - p0.x) * t0, y: p0.y + (p1.y - p0.y) * t0 + thick / 2))
                s.addLine(to: CGPoint(x: p0.x + (p1.x - p0.x) * t1, y: p0.y + (p1.y - p0.y) * t1 + thick / 2))
                c.stroke(s, with: .color(colors[seg % colors.count]), lineWidth: thick)
                seg += 1
            }
        }
    }
}
