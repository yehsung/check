import CoreGraphics
import Foundation

// 아잉 윷놀이 새 판 움직임(디자인 확정 #d_GyLV4nDDYMBE ③ ④ ⑤ · 시안 `yut/design-1211/web2/anim.py`) — 순수 계산(맥 `swift test` 가 잰다).
// 말판 그림(1000×1000)의 자리는 판 한 변의 15.5% ~ 84.5%(시안 `U = SZ / 1.16`, 모서리 ±0.4U). 말은 자리 위에 발을 딛고 선다.
// 윷 던지기 = 아래에서 날아와 두 번 튀고 미끄러져 멈춤 → 결과 크게 → 가락은 사라짐. 말 = 칸마다 폴짝 · 잡힌 말은 튕겨 나감 · 업힘은 숫자 하나.

/// 말판 한 변(`side`)에 맞춘 자리 · 크기.
package struct GamesYutGeometry: Equatable, Sendable {
    package let side: CGFloat

    package init(side: CGFloat) { self.side = side }

    /// 말판 1(시안 단위) = side / 1.16.
    package var unit: CGFloat { side / 1.16 }
    package var inset: CGFloat { side / 2 - 0.4 * unit }
    package var span: CGFloat { 0.8 * unit }

    /// 자리 → 말판 위 점(왼쪽 위 0,0). 대기 · 남(판 밖)은 참먹이 점.
    package func point(_ pos: Int) -> CGPoint {
        let p = YutBoard.isOnBoard(pos) ? YutBoard.point(pos) : YutBoard.point(YutBoard.start)
        return CGPoint(x: inset + CGFloat(p.x) * span, y: inset + CGFloat(p.y) * span)
    }

    /// 시안 단위 좌표(가운데 0,0 · 위가 +) → 말판 위 점.
    package func board(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: side / 2 + CGFloat(x) * unit, y: side / 2 - CGFloat(y) * unit)
    }

    /// 도착 고리 지름(말 폭의 1.15배 — 판 화면 고리 그림 · 누름 칸).
    package var ringDiameter: CGFloat { pieceWidth * 1.15 }

    /// 이 점(말판 위)이 고른 수의 도착 고리 안인가 — 고리는 `point(move.to)`(나는 수면 참먹이)에 선다.
    package func ringContains(_ p: CGPoint, move: YutMove) -> Bool {
        let c = point(move.to)
        return hypot(p.x - c.x, p.y - c.y) <= ringDiameter / 2
    }

    /// 말 그림 크기(시안 PW = 0.15U · 229×232).
    package var pieceWidth: CGFloat { 0.15 * unit }
    package var pieceHeight: CGFloat { pieceWidth * 232 / 229 }
    /// 말 그림 가운데 — 발(그림 아래 10%)이 자리 점에 닿게.
    package func pieceCenter(_ foot: CGPoint, lift: CGFloat = 0) -> CGPoint {
        CGPoint(x: foot.x, y: foot.y - pieceHeight * 0.40 - lift)
    }
    /// 윷가락 한 장(400×112) 크기.
    package var stickWidth: CGFloat { 0.33 * unit }
    package var stickHeight: CGFloat { stickWidth * 112 / 400 }
}

/// 윷 던지기 움직임(시안 `stick_css` 를 시각 함수로 옮김). 시각 t 는 던지기 시작부터 초.
package enum GamesYutThrowMotion {
    /// 가락 넷의 (최종 x, y, 각도, 시작 x, 구르기 바퀴) — 시안 `STICKS`. 셋째(2)가 빽도 가락.
    package static let sticks: [(x: Double, y: Double, angle: Double, launchX: Double, turns: Int)] = [
        (-0.10, 0.06, 8, -0.05, 3), (0.19, 0.02, -60, -0.02, 4), (0.02, -0.15, 28, 0.03, 3), (-0.16, -0.27, -18, 0.06, 4),
    ]
    package static let backStick = 2
    /// 결과 글이 뜨는 때 · 가락이 사라지기 시작하는 때 · 다 끝나는 때.
    package static let landed: Double = 1.25
    package static let fadeStart: Double = 2.43
    package static let end: Double = 2.78
    /// 결과 크게 보이는 끝.
    package static let labelEnd: Double = 2.95

    /// 배(평평한 면)가 위인 가락 — 결과의 '배 수'와 같다. 빽도는 빽도 가락 하나만 배, 도는 빽도 가락이 아닌 하나.
    package static func flats(_ t: YutThrow) -> [Bool] {
        let order = [0, 3, 1, 2]
        let n: Int
        switch t {
        case .backDo: return (0..<4).map { $0 == backStick }
        case .do_: n = 1
        case .gae: n = 2
        case .geol: n = 3
        case .yut: n = 4
        case .mo: n = 0
        }
        let on = Set(order.prefix(n))
        return (0..<4).map { on.contains($0) }
    }

    package struct Stick: Equatable, Sendable {
        /// 시안 단위 자리(가운데 0,0 · 위 +).
        package var x: Double
        package var y: Double
        /// 떠 있는 높이(0 = 바닥) — 크기 · 그림자에 쓴다.
        package var height: Double
        package var angle: Double
        /// 그림 시트 장(0 = 등 위 · 8 = 배 위, 16장).
        package var frame: Int
        package var opacity: Double
    }

    private static func easeOut(_ s: Double, _ p: Double = 3) -> Double { let s = min(1, max(0, s)); return 1 - pow(1 - s, p) }
    private static func easeInOut(_ s: Double) -> Double { let s = min(1, max(0, s)); return s * s * (3 - 2 * s) }

    /// 가락 i 의 시각 t 모습.
    package static func stick(_ i: Int, at t: Double, flat: Bool) -> Stick {
        let st = sticks[i]
        let t0 = 0.035 * Double(i)
        let t1 = t0 + 0.60, t2 = t1 + 0.20, t3 = t2 + 0.12, t4 = t3 + 0.20
        let ly = -0.80
        let p1x = st.x - 0.05 + (0.03 * Double(i)).truncatingRemainder(dividingBy: 0.05)
        let p1y = st.y - 0.11
        let a0 = st.angle + Double(190 + 40 * i) * (i % 2 == 1 ? 1 : -1)
        let fEnd = flat ? 8 : 0
        let tc = min(max(t, t0), t4 + 0.5)
        var x: Double, y: Double, h: Double
        if tc < t1 {
            let s = (tc - t0) / (t1 - t0)
            let se = easeInOut(s * 0.9 + 0.1 * s * s)
            x = st.launchX + (p1x - st.launchX) * s
            y = ly + (p1y - ly) * se
            h = 4 * 0.36 * s * (1 - s) + 0.12 * (1 - s)
        } else {
            let s = (tc - t1) / (t4 - t1)
            let e = easeOut(s, 3)
            x = p1x + (st.x - p1x) * e
            y = p1y + (st.y - p1y) * e
            if tc < t2 { let q = (tc - t1) / (t2 - t1); h = 4 * 0.07 * q * (1 - q) }
            else if tc < t3 { let q = (tc - t2) / (t3 - t2); h = 4 * 0.022 * q * (1 - q) }
            else { h = 0 }
        }
        let a = st.angle + (a0 - st.angle) * (1 - easeOut((tc - t0) / (t4 - t0), 2.4))
        let r = 1 - easeOut((tc - t0) / (t3 - t0), 1.8)
        var fr = Double(fEnd) + 16 * Double(st.turns) * r
        if tc > t3 && !flat {
            let q = (tc - t3) / 0.45
            if q < 1 { fr += 1.3 * cos(q * .pi * 3) * (1 - q) }
        }
        let frame = ((Int(fr.rounded()) % 16) + 16) % 16
        var opacity = t < t0 ? 0 : min(1, (t - t0) / 0.06)
        if t >= fadeStart { opacity = max(0, 1 - (t - fadeStart) / (end - fadeStart)) }
        return Stick(x: x, y: y, height: max(0, h), angle: a, frame: frame, opacity: opacity)
    }
}

/// 말 움직임 한 번(판 앞뒤 상태를 견줘 얻는다).
package struct GamesYutMove: Equatable, Sendable {
    package var side: Int
    /// 같이 가는 말(편 안 번호).
    package var pieces: [Int]
    /// 출발 자리(대기면 `YutBoard.home`) 다음부터 지나는 자리들(도착 포함 · 나가면 마지막이 `out`).
    package var from: Int
    package var path: [Int]
    /// 잡힌 말(편 · 잡힌 자리).
    package var captured: [(side: Int, piece: Int, at: Int)]
    /// 도착해서 업힌 뒤 그 자리 우리 말 수(업히지 않았으면 nil).
    package var stackedCount: Int?

    package init(side: Int, pieces: [Int], from: Int, path: [Int], captured: [(side: Int, piece: Int, at: Int)], stackedCount: Int?) {
        self.side = side
        self.pieces = pieces
        self.from = from
        self.path = path
        self.captured = captured
        self.stackedCount = stackedCount
    }

    package static func == (a: GamesYutMove, b: GamesYutMove) -> Bool {
        a.side == b.side && a.pieces == b.pieces && a.from == b.from && a.path == b.path && a.stackedCount == b.stackedCount
            && a.captured.map { [$0.side, $0.piece, $0.at] } == b.captured.map { [$0.side, $0.piece, $0.at] }
    }

    /// 한 칸 폴짝 시간(시안 HOPD 0.30).
    package static let hop: Double = 0.30
    /// 잡힌 말이 튕겨 나가는 시간.
    package static let fling: Double = 0.62
    package var duration: Double { Double(max(1, path.count)) * Self.hop + (captured.isEmpty ? 0.1 : Self.fling) }

    /// 시각 t(움직임 시작부터 초)의 발 자리 · 들림(시안 단위 0.075U 높이) · 눌림(1 = 그대로).
    package func foot(at t: Double, geometry g: GamesYutGeometry) -> (point: CGPoint, lift: CGFloat, squash: CGFloat, opacity: Double) {
        let stops = [from] + path
        let k = min(max(0, Int(t / Self.hop)), stops.count - 1)
        if t >= Double(path.count) * Self.hop || path.isEmpty {
            let last = stops.last ?? from
            return (g.point(last), 0, 1, last == YutBoard.out ? 0 : 1)
        }
        let a = g.point(stops[k]), b = g.point(stops[min(k + 1, stops.count - 1)])
        let s = (t - Double(k) * Self.hop) / Self.hop
        let e = s * s * (3 - 2 * s)
        let p = CGPoint(x: a.x + (b.x - a.x) * e, y: a.y + (b.y - a.y) * e)
        let lift = 4 * 0.075 * g.unit * CGFloat(s * (1 - s))
        var sq: CGFloat = 1
        if s < 0.15 { sq = 1 - 0.12 * CGFloat(1 - s / 0.15) } else if s > 0.85 { sq = 1 - 0.14 * CGFloat((s - 0.85) / 0.15) }
        let fadesOut = stops[min(k + 1, stops.count - 1)] == YutBoard.out
        return (p, lift, sq, fadesOut ? 1 - s : 1)
    }

    /// 잡힌 말이 튕겨 나가는 모습(도착 뒤부터 초): 옮김 · 돌기 · 크기 · 불투명도.
    package func flung(at t: Double, geometry g: GamesYutGeometry) -> (dx: CGFloat, dy: CGFloat, angle: Double, scale: CGFloat, opacity: Double) {
        let land = Double(path.count) * Self.hop
        let s = min(1, max(0, (t - land) / Self.fling))
        let e = 1 - (1 - s) * (1 - s)
        let dx = 0.16 * g.unit * CGFloat(e)
        let dy = -0.22 * g.unit * CGFloat(sin(.pi * s * 0.9)) - 0.10 * g.unit * CGFloat(e)
        return (dx, dy, 220 * e, 1 - 0.45 * CGFloat(e), t < land ? 1 : 1 - pow(e, 3))
    }
}

/// 판 앞뒤 상태로 알아낸 일.
package enum GamesYutEvent: Equatable, Sendable {
    case thrown(YutThrow)
    case moved(GamesYutMove)

    /// 앞 상태 → 뒤 상태. 같은 판이 아니거나 알 수 없으면 nil(움직임 없이 그대로 그린다).
    package static func diff(before: YutGameState, after: YutGameState) -> GamesYutEvent? {
        guard before.setup == after.setup, before != after else { return nil }
        let sides = min(before.pieces.count, after.pieces.count)
        var movers: [(side: Int, piece: Int)] = []
        var captured: [(side: Int, piece: Int, at: Int)] = []
        for s in 0..<sides {
            for j in 0..<min(before.pieces[s].count, after.pieces[s].count) where before.pieces[s][j] != after.pieces[s][j] {
                let b = before.pieces[s][j], a = after.pieces[s][j]
                if b.isOnBoard && a.isHome && s != before.turnSide { captured.append((s, j, b.pos)) } else if a.pos != b.pos { movers.append((s, j)) }
            }
        }
        if movers.isEmpty {
            if captured.isEmpty, let t = after.lastThrow,
               after.pending.count > before.pending.count || after.turnIndex != before.turnIndex || after.throwsLeft != before.throwsLeft {
                return .thrown(t)
            }
            return nil
        }
        let side = movers[0].side
        let group = movers.filter { $0.side == side }
        guard group.count == movers.count else { return nil }
        let first = before.pieces[side][group[0].piece]
        let to = after.pieces[side][group[0].piece].pos
        let tried = before.pending + (before.lastThrow.map { [$0] } ?? []) + YutThrow.allCases
        guard let t = tried.first(where: { YutBoard.destination(from: first.pos, prev: first.prev, throw: $0)?.pos == to }) else { return nil }
        let path = YutBoard.path(from: first.pos, prev: first.prev, throw: t)
        let together = after.pieces[side].filter { $0.pos == to && YutBoard.isOnBoard(to) }.count
        let joined = before.pieces[side].contains { $0.pos == to && YutBoard.isOnBoard(to) }
        return .moved(GamesYutMove(side: side, pieces: group.map(\.piece), from: first.pos, path: path, captured: captured,
                                   stackedCount: joined && together > 1 ? together : nil))
    }

    package var duration: Double {
        switch self {
        case .thrown: GamesYutThrowMotion.labelEnd
        case .moved(let m): m.duration + (m.captured.isEmpty ? 0 : 1.2) + (m.stackedCount == nil ? 0 : 1.0)
        }
    }
}

/// 말판에 그릴 말 묶음(같은 편 · 같은 자리 = 하나 + 숫자).
package struct GamesYutStack: Hashable, Sendable {
    package let side: Int
    package let pos: Int
    package let pieces: [Int]

    package init(side: Int, pos: Int, pieces: [Int]) {
        self.side = side
        self.pos = pos
        self.pieces = pieces
    }

    package static func stacks(_ game: YutGameState) -> [GamesYutStack] {
        var out: [GamesYutStack] = []
        for (s, pieces) in game.pieces.enumerated() {
            var byPos: [Int: [Int]] = [:]
            for (j, p) in pieces.enumerated() where p.isOnBoard { byPos[p.pos, default: []].append(j) }
            for (pos, js) in byPos.sorted(by: { $0.key < $1.key }) { out.append(GamesYutStack(side: s, pos: pos, pieces: js)) }
        }
        return out
    }
}

/// 말 누르기 규칙 — **세 기기가 이 한 곳을 따른다**(안드로이드는 코어 `YutTapRule` 같은 값). 대표 결재 #d_5YqkAN0xzflo 로 정한다.
/// `confirmsWithSecondTap` = true: 먼저 갈 길(점선)과 도착 고리를 보여 주고 한 번 더 눌러 옮긴다 · false: 한 번 눌러 바로 옮긴다(12-11 확정 시안대로).
package enum GamesYutTapRule {
    package static let confirmsWithSecondTap = true

    package enum Outcome: Equatable {
        /// 갈 길만 보여 준다(고른 말 = 이것).
        case show(YutMove)
        /// 옮긴다.
        case move(YutMove)
    }

    /// 빛나는 말(또는 기다리는 말)을 눌렀을 때. 이미 고른 말을 다시 누르면 옮긴다.
    package static func tap(_ move: YutMove, picked: YutMove?, secondTap: Bool = confirmsWithSecondTap) -> Outcome {
        if !secondTap || picked == move { return .move(move) }
        return .show(move)
    }

    /// 판 위 말 묶음 누름이 할 일.
    package enum StackTap: Equatable {
        /// 고른 수를 옮긴다(도착 고리 누름).
        case confirm
        /// 그 말을 고른다(이미 고른 말이면 옮긴다 — `tap(_:picked:)`).
        case pick(Outcome)
        /// 아무 일 없음.
        case none
    }

    /// 고른 수의 도착 고리가 서는 자리 — 판 밖(나는 수)이면 참먹이(`GamesYutGeometry.point` 와 같은 규칙).
    package static func ringPosition(_ move: YutMove) -> Int { YutBoard.isOnBoard(move.to) ? move.to : YutBoard.start }

    /// 판 위 말 묶음(자리 `stackPos` · 편 `stackSide`)을 눌렀다. `stackMove` = 그 묶음을 지금 결과로 옮기는 수(내 차례 · 갈 수 있을 때만),
    /// `inRing` = 누른 점이 고른 수의 도착 고리 안인가(nil = 자리를 모름 — 읽어 주기 누름).
    ///
    /// 〔12-21 → 12-22 입력 연결 검토 ② · ⑤〕 폰 말판은 말 그림이 도착 고리보다 위 겹이라, 고리가 말 그림 밑에 깔린 자리(잡기 · 업기 ·
    /// '나는' 수의 참먹이)에서는 고리를 눌러도 그 말이 누름을 받는다. 그 누름의 뜻:
    ///   · 고리 안(발 자리 둘레) 누름 = 옮김 — 어느 말 그림이 위에 있어도. 안드로이드는 고리 누름 칸이 말 칸 위에 놓여 같은 뜻이다.
    ///   · 고리 자리에 선 말인데 고를 뜻이 없다(상대 말 · 이번 결과로 못 가는 말) = 옮김(그 말 머리를 눌러도).
    ///   · 고를 수 있는 내 말의 머리 쪽(고리 밖) = 그 말 고르기 — 안드로이드(말 칸 윗부분) · 맥(누른 말이 간다)과 같은 뜻.
    ///     12-21 고침은 업기 자리 내 말을 누르면 늘 옮겨(업혀) 그 말을 고를 길이 없었다.
    ///   · '나는' 수는 도착이 판 밖(99)이고 고리는 참먹이(0)에 선다 — 비교는 고리 자리(`ringPosition`)로 한다(12-21 고침이 빠뜨린 자리).
    package static func stackTap(stackPos: Int, stackSide: Int, turnSide: Int, picked: YutMove?, stackMove: YutMove?,
                                 inRing: Bool?) -> StackTap {
        if let picked {
            if inRing == true { return .confirm }
            if stackPos == ringPosition(picked), stackSide != turnSide || stackMove == nil { return .confirm }
        }
        guard stackSide == turnSide, let stackMove else { return .none }
        return .pick(tap(stackMove, picked: picked))
    }
}

/// 데모 캡처 전용 — 윷 판 화면이 멈춰 그릴 움직임(`GamesStore.demoYutFreeze`). 값 타입이라 DEBUG 밖에 둔다(쓰는 자리는 DEBUG 뿐).
package struct GamesYutDemoFreeze: Equatable, Sendable {
    package var event: GamesYutEvent?
    package var elapsed: Double
    package var picksFirst: Bool

    package init(event: GamesYutEvent?, elapsed: Double, picksFirst: Bool) {
        self.event = event
        self.elapsed = elapsed
        self.picksFirst = picksFirst
    }
}
