import SwiftUI

// 언덕 묘기 코스 점프대 그림(12-18 · 대표 #d_xIpOdmqn7Ikb 메모 "점프대가 별론데 좀 더 잘 표현해봐").
// 땅이 솟은 모양만으로는 점프대로 안 읽혀서, 오르막(뜀판)과 건너편 내리막(받이판)을 지은 구조물로 그린다.
// 물리는 그대로(땅 높이 · 골 칸은 엔진이 정한다) — 그림만 덧입힌다. 골은 밑 선 높이부터 어둡고, 양쪽 벼랑에 바위 결.

// 모습은 철제 하나(12-18 시안 셋 — 나무 · 철제 · 빛 — 중 대표 #d_0aeDIZHSXfto "철제 점프대로 하기"). 안드로이드 `HillStuntPainter.kt` 와 같은 그림.

extension HillStuntDrawing {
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
        for r in [takeoff, landing] { drawSteelRamp(&c, r, view: view) }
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

    // MARK: 철제 점프대 — 강철 몸통 · 철골 · 덮개 등 · 입술 앞면 노랑 검정 빗금(대표 #d_0aeDIZHSXfto "철제 점프대로 하기")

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
}
