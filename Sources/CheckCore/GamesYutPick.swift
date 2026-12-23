import CoreGraphics
import Foundation

// 아잉 윷놀이 **말 고르기 규칙** — 세 기기가 이 한 곳을 따른다(안드로이드는 코어 `YutPickRule` 같은 규칙). 대표 확정 #d_w4LHqlxyiRT0(12-22).
//   · 말(판 위 · 새 말)을 누르면 **쌓인 결과 전부로** 갈 수 있는 곳이 잔상으로 한꺼번에 보이고, 잔상을 누르면 그 결과로 간다 — 쓰는 순서는 사람이 정한다.
//   · 잔상 곁에 고리 · 글자를 두지 않는다(대표 "흰색 표시는 굳이야 … 글자로 표시하지마"). 말이 있는 자리(잡기 · 업기)는 **그 칸 안에서**
//     둘이 거의 겹친다 — 서 있는 말이 앞 · 잔상이 뒤에서 살짝 내민다(대표 12-22 "이동하는 칸이 어딘지 헷갈릴정도야" — 위로 띄우던 것을 없앰).
//   · 나가는 결과가 여럿이면 잔상은 하나 · 가장 작은 결과를 쓴다(큰 결과를 남긴다).
//   · 다른 말 = 그 말로 바꾸기 · 같은 말이나 빈 곳 = 취소 · 움직일 말이 하나뿐이면 저절로 골라진다.
//   · 새 말은 판 안 방과 아랫줄 사이에 선다(대표 "윷판 가운데 살짝 아래 쪽 그 공간") — 윷이 떨어지는 자리라 윷이 걷힌 뒤에 나타난다.
// 앞 결정 #d_5YqkAN0xzflo(길 보이고 한 번 더 눌러 옮기기)를 대신한다. 규칙 · 서버는 그대로다(둘 다 결과를 아무 순서로나 받는다).

extension GamesYutGeometry {
    /// 새 말의 발 자리.
    package var newPieceFoot: CGPoint { CGPoint(x: side / 2, y: inset + 0.83 * span) }
    /// 나가는 잔상의 발 자리 — 참먹이 아래 판 밖.
    package var exitFoot: CGPoint { CGPoint(x: point(YutBoard.start).x, y: side + 0.01 * side) }
    /// 말판이 누름을 받는 칸을 이만큼 넓힌다(나가는 잔상 아랫부분).
    package var tapOutset: CGFloat { side * 0.04 }
}

package enum GamesYutPickRule {
    /// 갈 곳 하나(잔상).
    package struct Target: Equatable, Sendable {
        package let move: YutMove
        /// 잔상의 발 자리.
        package let foot: CGPoint
    }

    package enum Tap: Equatable, Sendable {
        /// 이 수로 옮긴다.
        case move(YutMove)
        /// 이 자리의 말을 고른다(`YutBoard.home` = 새 말).
        case pick(Int)
        /// 고른 것을 푼다.
        case cancel
    }

    /// 그 수가 떠나는 자리(대기 말이면 `YutBoard.home`).
    package static func source(_ move: YutMove, in game: YutGameState) -> Int {
        let side = game.turnSide
        guard game.pieces.indices.contains(side), game.pieces[side].indices.contains(move.piece) else { return YutBoard.home }
        return game.pieces[side][move.piece].pos
    }

    /// 지금 고를 수 있는 자리들. 새 말은 윷이 걷힌 뒤에만(`newPieceOpacity`).
    package static func sources(legal: [YutMove], in game: YutGameState, newPieceOpacity: Double = 1) -> Set<Int> {
        Set(legal.map { source($0, in: game) }.filter { $0 != YutBoard.home || newPieceOpacity >= 0.5 })
    }

    /// 화면이 고른 것으로 치는 자리 — 사람이 고른 말, 없으면 하나뿐인 말.
    package static func effectivePick(_ picked: Int?, legal: [YutMove], in game: YutGameState, sources: Set<Int>) -> Int? {
        if let picked, sources.contains(picked) { return picked }
        let all = Set(legal.map { source($0, in: game) })
        return all.count == 1 && sources == all ? all.first : nil
    }

    /// 고른 말이 갈 수 있는 곳 전부.
    package static func targets(from pick: Int?, legal: [YutMove], in game: YutGameState, geometry g: GamesYutGeometry) -> [Target] {
        guard let pick else { return [] }
        let mine = legal.filter { source($0, in: game) == pick }
        let exit = mine.filter(\.exits).min { $0.result < $1.result }
        return mine.filter { !$0.exits || $0 == exit }.map { move in
            if move.exits { return Target(move: move, foot: g.exitFoot) }
            let p = g.point(move.to)
            let occupied = !move.captures.isEmpty || !move.stacksWith.isEmpty
            return Target(move: move, foot: CGPoint(x: p.x + (occupied ? overlapShift * g.pieceWidth : 0), y: p.y))
        }
    }

    /// 말이 있는 칸의 잔상은 오른쪽으로, 서 있는 말은 왼쪽으로 말 폭의 이만큼씩만 비킨다 — 둘의 한가운데가 그 칸이다(높이는 그대로).
    package static let overlapShift: CGFloat = 0.18

    /// 서 있는 말의 발 자리 — 갈 곳으로 보이는 칸이면 살짝 비켜 선다.
    package static func standingFoot(_ pos: Int, targets: [Target], geometry g: GamesYutGeometry) -> CGPoint {
        let p = g.point(pos)
        return CGPoint(x: p.x - (targets.contains { !$0.move.exits && $0.move.to == pos } ? overlapShift * g.pieceWidth : 0), y: p.y)
    }

    /// 말의 발 자리(새 말 · 판 위 말).
    package static func foot(of source: Int, geometry g: GamesYutGeometry) -> CGPoint {
        source == YutBoard.home ? g.newPieceFoot : g.point(source)
    }

    /// 말판 위 한 점을 눌렀다. 가까운 잔상이 먼저, 그다음 고를 수 있는 말, 둘 다 아니면 취소.
    package static func tap(at p: CGPoint, picked: Int?, sources: Set<Int>, targets: [Target], geometry g: GamesYutGeometry) -> Tap {
        func distance(_ foot: CGPoint) -> CGFloat {
            let c = g.pieceCenter(foot)
            return hypot(p.x - c.x, (p.y - c.y) * 0.9)
        }
        let best = targets.map { (target: $0, d: distance($0.foot)) }.min { $0.d < $1.d }
        let near = sources.map { (source: $0, d: distance(foot(of: $0, geometry: g))) }.min { ($0.d, $0.source) < ($1.d, $1.source) }
        // 업히는 자리에 선 내 말을 눌러도 그 자리로 간다.
        if let near, near.d < g.pieceWidth * 0.70, near.d < (best?.d ?? .infinity),
           let onIt = targets.first(where: { $0.move.to == near.source }) { return .move(onIt.move) }
        if let best, best.d < g.pieceWidth * 0.75, best.d <= (near?.d ?? .infinity) { return .move(best.target.move) }
        if let near, near.d < g.pieceWidth * 0.80 { return near.source == picked ? .cancel : .pick(near.source) }
        return .cancel
    }

    /// 새 말의 진하기 — 던진 윷이 걷히는 동안 나타난다.
    package static func newPieceOpacity(event: GamesYutEvent?, elapsed: Double) -> Double {
        guard case .thrown = event else { return 1 }
        return min(1, max(0, (elapsed - GamesYutThrowMotion.fadeStart) / (GamesYutThrowMotion.end - GamesYutThrowMotion.fadeStart)))
    }
}
