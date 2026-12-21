import SwiftUI

// 아잉 윷놀이 새 말판(폰 · 디자인 확정 #d_GyLV4nDDYMBE ① ~ ⑤) — 원목 말판 그림(서버에서 받은 것 · 없으면 벡터 나무판) 위에
// 말(라벤더 = 나 · 주황 = 상대, 업힌 말은 하나 + 둥근 숫자), 갈 길 점선 · 도착 고리, 윷가락 던지기, 결과 크게, '업었다!' · '잡았다!'.
// 움직임 계산은 `GamesYutMotion`(맥 시험이 잰다). 이 파일은 그리기와 누르기만 한다. 두 모드는 색만 다르다(#r_HxsSbcUerv2o).
// 폰 판 화면(`GamesYutMatch`)과 맥 윷 창(`YutPanel`)이 같은 한 벌을 쓴다 — 그래서 CheckCore 에 있다(맥은 CheckMobileKit 을 링크하지 않는다).

package enum GamesYutPalette {
    package static let woodLight = Color(red: 0.80, green: 0.60, blue: 0.38)
    package static let woodDark = Color(red: 0.62, green: 0.42, blue: 0.24)
    package static let burn = Color(red: 0.30, green: 0.18, blue: 0.10)
    package static let me = Color(red: 0.73, green: 0.64, blue: 1.0)
    package static let opponent = Color(red: 1.0, green: 0.66, blue: 0.40)
    package static let path = Color(red: 0.98, green: 0.96, blue: 1.0)
    package static let glow = Color(red: 0.86, green: 0.80, blue: 1.0)

    /// 편 색 — 내 편(관전이면 0 편) 라벤더 · 그 밖 주황.
    package static func side(_ side: Int, mine: Int?) -> Color { side == (mine ?? 0) ? me : opponent }
}

/// 아잉이 말 하나(그림 · 없으면 벡터) + 업힌 수 숫자.
package struct GamesYutPiece: View {
    let mine: Bool
    let art: GamesYutTugSprites
    let width: CGFloat
    var count: Int = 1
    var glowing = false

    package init(mine: Bool, art: GamesYutTugSprites, width: CGFloat, count: Int = 1, glowing: Bool = false) {
        self.mine = mine
        self.art = art
        self.width = width
        self.count = count
        self.glowing = glowing
    }

    package var body: some View {
        let height = width * 232 / 229
        ZStack(alignment: .topLeading) {
            Group {
                if let sprite = art[mine ? .yutPieceMe : .yutPieceBot] {
                    sprite.image.resizable().aspectRatio(contentMode: .fit)
                } else {
                    GamesAingBlob(color: mine ? GamesYutPalette.me : GamesYutPalette.opponent, size: width * 0.86)
                }
            }
            .frame(width: width, height: height)
            .shadow(color: glowing ? GamesYutPalette.glow.opacity(0.95) : .black.opacity(0.28), radius: glowing ? 9 : 2.5, y: glowing ? 0 : 2)
            if count > 1 {
                GamesYutCountBadge(count: count, mine: mine, size: max(16, width * 0.36))
                    .position(x: width * 0.90, y: height * 0.06)
            }
        }
        .frame(width: width, height: height)
    }
}

/// 업힌 수 — 흰 동그라미 · 편 색 테두리 · 숫자.
package struct GamesYutCountBadge: View {
    let count: Int
    let mine: Bool
    let size: CGFloat

    package init(count: Int, mine: Bool, size: CGFloat) {
        self.count = count
        self.mine = mine
        self.size = size
    }

    package var body: some View {
        Text("\(count)")
            .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(red: 0.18, green: 0.14, blue: 0.26))
            .frame(width: size, height: size)
            .background(Circle().fill(.white))
            .overlay(Circle().strokeBorder(mine ? GamesYutPalette.me : GamesYutPalette.opponent, lineWidth: max(2, size * 0.14)))
    }
}

/// 말판 — 한 변 `side`. 판 위 말 · 고른 말의 길 · 윷 던지기 · 결과 글 · 말풍선을 그린다. 말을 누르면 `onTapStack`(그 묶음 · 누른 점이 도착 고리 안인가 —
/// 뜻은 `GamesYutTapRule.stackTap` 한 곳), 도착 고리를 누르면 `onConfirm`.
package struct GamesYutBoardView: View {
    let game: YutGameState
    let mySide: Int?
    let side: CGFloat
    let art: GamesYutTugSprites
    /// 빛나는(움직일 수 있는) 묶음 자리.
    var glowing: Set<Int> = []
    /// 고른 움직임(길 · 도착 고리).
    var picked: YutMove?
    var pickedFrom: Int?
    /// 지금 움직임(없으면 nil)과 그 시작부터 흐른 초.
    var event: GamesYutEvent?
    var elapsed: Double = 0
    var onTapStack: (GamesYutStack, Bool?) -> Void = { _, _ in }
    var onConfirm: () -> Void = {}
    /// 말 누름 자리를 재는 좌표계(말판 왼쪽 위 0,0 — `GamesYutGeometry.point` 와 같은 자리).
    private static let space = "games-yut-board"

    package init(game: YutGameState, mySide: Int?, side: CGFloat, art: GamesYutTugSprites, glowing: Set<Int> = [], picked: YutMove? = nil,
                 pickedFrom: Int? = nil, event: GamesYutEvent? = nil, elapsed: Double = 0,
                 onTapStack: @escaping (GamesYutStack, Bool?) -> Void = { _, _ in }, onConfirm: @escaping () -> Void = {}) {
        self.game = game
        self.mySide = mySide
        self.side = side
        self.art = art
        self.glowing = glowing
        self.picked = picked
        self.pickedFrom = pickedFrom
        self.event = event
        self.elapsed = elapsed
        self.onTapStack = onTapStack
        self.onConfirm = onConfirm
    }

    private var g: GamesYutGeometry { GamesYutGeometry(side: side) }
    private func mine(_ s: Int) -> Bool { s == (mySide ?? 0) }

    package var body: some View {
        ZStack(alignment: .topLeading) {
            board
            if let picked, let from = pickedFrom { route(picked, from: from) }
            ForEach(stacksToDraw, id: \.self) { stack in
                let foot = g.point(stack.pos)
                let isGlowing = glowing.contains(stack.pos) && mine(stack.side)
                ZStack {
                    if isGlowing {
                        Ellipse().fill(GamesYutPalette.glow.opacity(0.55))
                            .frame(width: g.pieceWidth * 1.1, height: g.pieceWidth * 0.5)
                            .blur(radius: 4)
                            .offset(y: g.pieceHeight * 0.40)
                    }
                    GamesYutPiece(mine: mine(stack.side), art: art, width: g.pieceWidth, count: stack.pieces.count, glowing: isGlowing)
                }
                .contentShape(Rectangle())
                .position(g.pieceCenter(foot))
                // 누른 점이 도착 고리 안이면 고리 누름이다(고리가 이 말 그림 밑에 깔린 자리 — `GamesYutTapRule.stackTap`).
                .onTapGesture(coordinateSpace: .named(Self.space)) { location in
                    onTapStack(stack, picked.map { g.ringContains(location, move: $0) })
                }
                .accessibilityElement()
                .accessibilityLabel(Text("\(mine(stack.side) ? YutNoticeText.me : "상대") 말 \(stack.pieces.count)개"))
                .accessibilityAddTraits(isGlowing ? .isButton : [])
                .accessibilityAction { onTapStack(stack, nil) }
            }
            if case .moved(let move) = event { moving(move) }
            if case .thrown(let t) = event { sticks(t) }
        }
        .frame(width: side, height: side)
        .coordinateSpace(.named(Self.space))
    }

    // MARK: 말판

    @ViewBuilder
    private var board: some View {
        if let wood = art[.yutBoard] {
            wood.image.resizable().aspectRatio(contentMode: .fill).frame(width: side, height: side)
        } else {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: side * 0.03, style: .continuous)
                    .fill(LinearGradient(colors: [GamesYutPalette.woodLight, GamesYutPalette.woodDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: side * 0.9, height: side * 0.9)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
                    .position(x: side / 2, y: side / 2)
                Canvas { ctx, _ in
                    var lines = Path()
                    lines.move(to: g.point(0))
                    for pos in [5, 10, 15, 0] { lines.addLine(to: g.point(pos)) }
                    lines.move(to: g.point(5)); lines.addLine(to: g.point(15))
                    lines.move(to: g.point(10)); lines.addLine(to: g.point(0))
                    ctx.stroke(lines, with: .color(GamesYutPalette.burn.opacity(0.75)), lineWidth: max(2, side * 0.006))
                    for pos in 0..<YutBoard.stationCount {
                        let r = (YutBoard.isBigStation(pos) ? 0.045 : 0.028) * side
                        let p = g.point(pos)
                        let circle = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                        ctx.fill(circle, with: .color(GamesYutPalette.woodLight))
                        ctx.stroke(circle, with: .color(GamesYutPalette.burn.opacity(0.85)), lineWidth: max(1.5, side * 0.005))
                    }
                }
            }
            .frame(width: side, height: side)
        }
    }

    // MARK: 갈 길(점선 · 지나는 점 · 도착 고리 · 잡을 수 있어요)

    private func route(_ move: YutMove, from: Int) -> some View {
        let steps = YutBoard.path(from: from, prev: pickedPrev(move), throw: move.result)
        let points = ([from] + steps).map { g.point($0) }
        let dest = g.point(move.to)
        return ZStack(alignment: .topLeading) {
            Path { p in
                guard let first = points.first else { return }
                p.move(to: first)
                for q in points.dropFirst() { p.addLine(to: q) }
            }
            .stroke(GamesYutPalette.path.opacity(0.95), style: StrokeStyle(lineWidth: max(3, side * 0.008), lineCap: .round, dash: [side * 0.012, side * 0.02]))
            .shadow(color: .black.opacity(0.35), radius: 1.5)
            ForEach(Array(points.dropFirst().dropLast().enumerated()), id: \.offset) { _, q in
                Circle().fill(GamesYutPalette.path).frame(width: side * 0.022, height: side * 0.022).position(q)
            }
            Circle()
                .strokeBorder(GamesYutPalette.path, style: StrokeStyle(lineWidth: max(3, side * 0.009), dash: [side * 0.016, side * 0.01]))
                .background(Circle().fill(GamesYutPalette.glow.opacity(0.25)))
                .frame(width: g.ringDiameter, height: g.ringDiameter)
                .contentShape(Circle())
                .position(dest)
                .onTapGesture { onConfirm() }
                .accessibilityLabel(Text(YutNoticeText.confirmMove))
                .accessibilityAddTraits(.isButton)
            if !move.captures.isEmpty {
                Text(YutNoticeText.canCapture)
                    .font(.system(size: max(11, side * 0.032), weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color(red: 0.88, green: 0.30, blue: 0.34)))
                    .position(x: dest.x, y: dest.y + g.pieceWidth * 0.85)
            }
        }
        .allowsHitTesting(true)
    }

    private func pickedPrev(_ move: YutMove) -> Int {
        let side = game.turnSide
        guard game.pieces.indices.contains(side), game.pieces[side].indices.contains(move.piece) else { return -1 }
        return game.pieces[side][move.piece].prev
    }

    // MARK: 움직이는 말 · 잡힌 말 · 말풍선

    /// 지금 그릴 묶음 — 움직이는 중이면 움직이는 말은 빼고(따로 그린다), 내려앉은 뒤엔 그대로.
    private var stacksToDraw: [GamesYutStack] {
        let stacks = GamesYutStack.stacks(game)
        guard case .moved(let move) = event, elapsed < Double(move.path.count) * GamesYutMove.hop else { return stacks }
        return stacks.compactMap { stack in
            guard stack.side == move.side else { return stack }
            let rest = stack.pieces.filter { !move.pieces.contains($0) }
            return rest.isEmpty ? nil : GamesYutStack(side: stack.side, pos: stack.pos, pieces: rest)
        }
    }

    @ViewBuilder
    private func moving(_ move: GamesYutMove) -> some View {
        let landed = elapsed >= Double(move.path.count) * GamesYutMove.hop
        if !landed {
            let f = move.foot(at: elapsed, geometry: g)
            GamesYutPiece(mine: mine(move.side), art: art, width: g.pieceWidth, count: move.pieces.count)
                .scaleEffect(x: 1 / f.squash, y: f.squash, anchor: .bottom)
                .opacity(f.opacity)
                .position(g.pieceCenter(f.point, lift: f.lift))
                .allowsHitTesting(false)
        }
        ForEach(Array(move.captured.enumerated()), id: \.offset) { _, c in
            let fl = move.flung(at: elapsed, geometry: g)
            GamesYutPiece(mine: mine(c.side), art: art, width: g.pieceWidth)
                .rotationEffect(.degrees(fl.angle))
                .scaleEffect(fl.scale)
                .opacity(fl.opacity)
                .position(g.pieceCenter(g.point(c.at)))
                .offset(x: fl.dx, y: fl.dy)
                .allowsHitTesting(false)
        }
        let land = Double(move.path.count) * GamesYutMove.hop
        if let n = move.stackedCount, n > 1, elapsed >= land, elapsed < land + 1.2, let to = move.path.last {
            Text(YutNoticeText.stackedBubble)
                .font(.system(size: max(12, side * 0.036), weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(Color(red: 0.49, green: 0.39, blue: 0.86)))
                .position(x: g.point(to).x, y: g.point(to).y - g.pieceHeight * 1.15)
                .allowsHitTesting(false)
        }
        if !move.captured.isEmpty, mine(move.side), elapsed >= land + 0.3, elapsed < land + 1.6 {
            VStack(spacing: 2) {
                Text(YutNoticeText.captureBanner).font(.system(size: side * 0.09, weight: .heavy))
                Text(YutNoticeText.captureBannerSub).font(.system(size: side * 0.038, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.55)))
            .position(x: side / 2, y: side / 2)
            .allowsHitTesting(false)
        }
    }

    // MARK: 윷 던지기 · 결과 크게

    @ViewBuilder
    private func sticks(_ result: YutThrow) -> some View {
        let flats = GamesYutThrowMotion.flats(result)
        ForEach(0..<4, id: \.self) { i in
            let s = GamesYutThrowMotion.stick(i, at: elapsed, flat: flats[i])
            let p = g.board(s.x, s.y)
            let scale = 1 + 1.5 * s.height
            let shadowX = (0.30 * s.height * Double(g.unit)) + 3
            let shadowY = (0.42 * s.height * Double(g.unit)) + 4
            ZStack {
                Capsule().fill(Color.black.opacity(max(0.10, 0.5 - 1.2 * s.height)))
                    .frame(width: g.stickWidth * 0.96, height: g.stickHeight * 0.8)
                    .blur(radius: 2 + 40 * s.height * Double(side) / 1000)
                    .offset(x: shadowX, y: shadowY)
                stick(i: i, frame: s.frame)
            }
            .frame(width: g.stickWidth, height: g.stickHeight)
            .rotationEffect(.degrees(s.angle))
            .scaleEffect(scale)
            .opacity(s.opacity)
            .position(p)
            .allowsHitTesting(false)
        }
        if elapsed >= GamesYutThrowMotion.landed && elapsed < GamesYutThrowMotion.labelEnd {
            let fade = min(1, (elapsed - GamesYutThrowMotion.landed) / 0.18) * min(1, (GamesYutThrowMotion.labelEnd - elapsed) / 0.2)
            VStack(spacing: 6) {
                Text(result.name)
                    .font(.system(size: side * 0.17, weight: .black))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                Text(YutNoticeText.throwDetail(result))
                    .font(.system(size: side * 0.038, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
            }
            .scaleEffect(0.85 + 0.15 * fade)
            .opacity(fade)
            .position(g.board(0, 0.27))
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func stick(i: Int, frame: Int) -> some View {
        let kind: GamesYutTugArt.Kind = i == GamesYutThrowMotion.backStick ? .yutStickBack : .yutStick
        if let image = art[kind]?.frame(frame, of: GamesYutTugArt.Kind.stickFrames) {
            image.resizable().frame(width: g.stickWidth, height: g.stickHeight)
        } else {
            let belly = (4...12).contains(frame)
            ZStack {
                Capsule().fill(belly ? Color(red: 0.93, green: 0.82, blue: 0.62) : Color(red: 0.70, green: 0.48, blue: 0.28))
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.3), lineWidth: 1))
                if !belly {
                    HStack(spacing: g.stickWidth * 0.12) {
                        ForEach(0..<3, id: \.self) { _ in Text("✕").font(.system(size: g.stickHeight * 0.55, weight: .black)) }
                    }
                    .foregroundStyle(GamesYutPalette.burn)
                } else if i == GamesYutThrowMotion.backStick {
                    Text("빽").font(.system(size: g.stickHeight * 0.55, weight: .black)).foregroundStyle(GamesYutPalette.burn)
                }
            }
            .frame(width: g.stickWidth, height: g.stickHeight)
        }
    }
}

/// 아잉이 한 마리(그림이 없을 때 — 동그란 몸 · 눈 둘 · 볼).
package struct GamesAingBlob: View {
    let color: Color
    let size: CGFloat

    package init(color: Color, size: CGFloat) {
        self.color = color
        self.size = size
    }

    package var body: some View {
        ZStack {
            Ellipse().fill(color).frame(width: size * 0.9, height: size)
            HStack(spacing: size * 0.18) {
                Circle().fill(Color(white: 0.15)).frame(width: size * 0.13)
                Circle().fill(Color(white: 0.15)).frame(width: size * 0.13)
            }
            .offset(y: -size * 0.12)
            HStack(spacing: size * 0.36) {
                Ellipse().fill(Color(red: 1, green: 0.56, blue: 0.7)).frame(width: size * 0.18, height: size * 0.1)
                Ellipse().fill(Color(red: 1, green: 0.56, blue: 0.7)).frame(width: size * 0.18, height: size * 0.1)
            }
            .offset(y: size * 0.08)
        }
        .frame(width: size, height: size)
    }
}
