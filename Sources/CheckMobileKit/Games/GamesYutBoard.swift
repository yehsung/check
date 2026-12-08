#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 폰 말판 · 말 · 윷가락 그림(맥 `YutBoardView.swift` 와 같은 그림 — 직접 그린 도형만, 남의 화면 · 말 그림을 쓰지 않는다).
// 말판은 한지 빛 정사각 + 먹선, 말은 편 색의 아잉이(동글 몸 · 두 눈 · 볼). 게임 판이라 사람 사진이 아니라 캐릭터를 그린다(12-06 얼굴 규칙).
// 맥과 다른 점은 크기뿐이다 — 폰은 화면 폭에 맞춰 말판 한 변을 받는다.

enum GamesYutPalette {
    static let paper = Color(red: 0.96, green: 0.92, blue: 0.84)
    static let paperEdge = Color(red: 0.84, green: 0.77, blue: 0.66)
    static let ink = Color(red: 0.33, green: 0.27, blue: 0.22)
    static let station = Color(red: 0.99, green: 0.97, blue: 0.93)
    static let bigStation = Color(red: 0.93, green: 0.84, blue: 0.70)
    static let highlight = Color(red: 1.0, green: 0.82, blue: 0.25)

    static func side(_ side: Int) -> Color {
        switch side {
        case 0: Color(red: 0.33, green: 0.58, blue: 0.96)
        case 1: Color(red: 0.98, green: 0.58, blue: 0.27)
        case 2: Color(red: 0.36, green: 0.78, blue: 0.48)
        default: Color(red: 0.70, green: 0.48, blue: 0.93)
        }
    }
}

/// 아잉이 말 하나(편 색 · 업힌 수).
struct GamesYutToken: View {
    let side: Int
    var count: Int = 1
    var size: CGFloat = 28
    var glowing = false

    var body: some View {
        ZStack {
            Ellipse()
                .fill(GamesYutPalette.side(side))
                .frame(width: size, height: size * 0.92)
                .overlay(Ellipse().stroke(Color.black.opacity(0.25), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            HStack(spacing: size * 0.2) {
                Capsule().fill(Color.black.opacity(0.78)).frame(width: size * 0.09, height: size * 0.17)
                Capsule().fill(Color.black.opacity(0.78)).frame(width: size * 0.09, height: size * 0.17)
            }
            .offset(y: -size * 0.04)
            HStack(spacing: size * 0.38) {
                Circle().fill(Color.pink.opacity(0.55)).frame(width: size * 0.15)
                Circle().fill(Color.pink.opacity(0.55)).frame(width: size * 0.15)
            }
            .offset(y: size * 0.1)
            if count > 1 {
                Text("×\(count)")
                    .font(.system(size: max(10, size * 0.34), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(Capsule().fill(Color.black.opacity(0.7)))
                    .offset(x: size * 0.42, y: -size * 0.42)
            }
        }
        .overlay(
            Circle()
                .stroke(GamesYutPalette.highlight, lineWidth: glowing ? 3 : 0)
                .frame(width: size + 10, height: size + 10)
        )
        .frame(width: size + 12, height: size + 12)
    }
}

/// 말판 — 정사각 한 변(`side`)을 받는다. 고른 결과로 갈 수 있는 자리는 점선 원, 움직일 수 있는 말은 빛난다. 말을 누르면 `onPick`.
struct GamesYutBoardView: View {
    let table: YutTable
    var selected: YutThrow?
    let side: CGFloat
    var onPick: (YutMove) -> Void = { _ in }

    private var inset: CGFloat { side * 0.08 }
    private var span: CGFloat { side - inset * 2 }
    private var scale: CGFloat { side / 560 }

    private func point(_ pos: Int) -> CGPoint {
        let p = YutBoard.point(pos)
        return CGPoint(x: inset + p.x * span, y: inset + p.y * span)
    }

    /// 고른 결과로 할 수 있는 움직임(말판 위 말만 — 대기 말은 아래 '새 말' 단추).
    private var pickable: [YutMove] {
        guard let selected, table.isMyTurn, table.game.phase == .moving else { return [] }
        return table.legal.filter { $0.result == selected }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18 * scale + 6)
                .fill(GamesYutPalette.paper)
                .overlay(RoundedRectangle(cornerRadius: 18 * scale + 6).stroke(GamesYutPalette.paperEdge, lineWidth: 2.5))
            Canvas { ctx, _ in
                var lines = Path()
                lines.move(to: point(0))
                for pos in [5, 10, 15, 0] { lines.addLine(to: point(pos)) }
                lines.move(to: point(5))
                lines.addLine(to: point(15))
                lines.move(to: point(10))
                lines.addLine(to: point(0))
                ctx.stroke(lines, with: .color(GamesYutPalette.ink.opacity(0.55)), lineWidth: max(2, 3 * scale))
            }
            ForEach(0..<YutBoard.stationCount, id: \.self) { pos in
                let big = YutBoard.isBigStation(pos)
                Circle()
                    .fill(big ? GamesYutPalette.bigStation : GamesYutPalette.station)
                    .overlay(Circle().stroke(GamesYutPalette.ink.opacity(0.7), lineWidth: big ? 2 : 1.2))
                    .frame(width: (big ? 44 : 28) * scale + 6, height: (big ? 44 : 28) * scale + 6)
                    .position(point(pos))
            }
            Text("참먹이")
                .font(.system(size: max(10, 12 * scale + 2), weight: .bold, design: .rounded))
                .foregroundStyle(GamesYutPalette.ink)
                .position(x: point(0).x, y: point(0).y + 30 * scale + 10)
            ForEach(destinations, id: \.self) { pos in
                Circle()
                    .stroke(GamesYutPalette.highlight, style: StrokeStyle(lineWidth: 3, dash: [5, 4]))
                    .frame(width: 46 * scale + 8, height: 46 * scale + 8)
                    .position(point(pos == YutBoard.out ? 0 : pos))
            }
            ForEach(groups, id: \.self) { group in
                let move = pickable.first { $0.group.contains(group.pieces.first ?? -1) && group.side == table.game.turnSide }
                GamesYutToken(side: group.side, count: group.pieces.count, size: 34 * scale + 6, glowing: move != nil)
                    .contentShape(Circle())
                    .position(point(group.pos))
                    .onTapGesture { if let move { onPick(move) } }
                    .accessibilityElement()
                    .accessibilityLabel(Text("\(table.sideName(group.side)) 말 \(group.pieces.count)개"))
                    .accessibilityAddTraits(move != nil ? .isButton : [])
            }
        }
        .frame(width: side, height: side)
    }

    private struct Group: Hashable { let side: Int; let pos: Int; let pieces: [Int] }

    private var groups: [Group] {
        var out: [Group] = []
        for (s, pieces) in table.game.pieces.enumerated() {
            var byPos: [Int: [Int]] = [:]
            for (j, p) in pieces.enumerated() where p.isOnBoard { byPos[p.pos, default: []].append(j) }
            for (pos, js) in byPos.sorted(by: { $0.key < $1.key }) { out.append(Group(side: s, pos: pos, pieces: js)) }
        }
        return out
    }

    /// 고른 결과로 갈 수 있는 자리(남이면 참먹이에 표시).
    private var destinations: [Int] { Array(Set(pickable.map(\.to))).sorted() }
}

/// 윷가락 넷(마지막 결과).
struct GamesYutSticksView: View {
    let result: YutThrow?
    var height: CGFloat = 64

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                let flat = result?.sticksFlat[i] ?? false
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(flat ? Color(red: 0.97, green: 0.90, blue: 0.74) : Color(red: 0.55, green: 0.36, blue: 0.22))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.black.opacity(0.35), lineWidth: 1))
                    if flat {
                        VStack(spacing: height * 0.14) {
                            ForEach(0..<3, id: \.self) { _ in
                                Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).foregroundStyle(GamesYutPalette.ink.opacity(0.6))
                            }
                        }
                    }
                    if i == 0 && result == .backDo {
                        Text("뒤").font(.system(size: 10, weight: .heavy)).foregroundStyle(.red.opacity(0.8))
                            .offset(y: height * 0.34)
                    }
                }
                .frame(width: 18, height: height)
                .opacity(result == nil ? 0.35 : 1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(result?.name ?? ""))
    }
}
#endif
