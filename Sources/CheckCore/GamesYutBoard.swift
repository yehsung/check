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

/// 자리 카드 오른쪽 아래에 잠깐 뜨는 이모지(세 기기 · 두 모드 같은 자리). 모양은 라미 · 마작의 반응 말풍선과 같다 —
/// 흰 둥근 판 + 자리 쪽 꼬리, 톡 튀어나와 마지막 0.3초에 옅어진다. 카드 안이라 말판은 안 가리고 카드의 자리도 안 바꾼다.
package struct GamesYutReactionLayer: View {
    let bubble: YutReactionBubble?
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(bubble: YutReactionBubble?, name: String) {
        self.bubble = bubble
        self.name = name
    }

    package var body: some View {
        ZStack {
            if let bubble {
                HStack(spacing: -1) {
                    Path { p in
                        p.move(to: CGPoint(x: 6, y: 0))
                        p.addLine(to: CGPoint(x: 0, y: 5))
                        p.addLine(to: CGPoint(x: 6, y: 10))
                        p.closeSubpath()
                    }
                    .fill(Color.white)
                    .frame(width: 6, height: 10)
                    Text(bubble.face)
                        .font(.system(size: 21))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name) 이모지 \(bubble.face)")
                .id(bubble.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .scale(scale: 0.5, anchor: .leading).animation(.spring(response: 0.25, dampingFraction: 0.6)),
                    removal: .opacity.animation(.linear(duration: 0.3))))
            }
        }
        .animation(.linear(duration: 0.3), value: bubble)
        .padding(7)
        .allowsHitTesting(false)
    }
}

/// 이모지 단추 — 누르는 동안 작아지고, 쉬는 동안 흐리다.
package struct GamesYutReactionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    package init() {}
    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.82 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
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

/// 말판 — 한 변 `side`. 판 위 말 · 새 말 · 갈 곳 잔상 · 윷 던지기 · 결과 글 · 말풍선을 그린다. 누름은 판 전체가 한 칸으로 받아
/// `GamesYutPickRule.tap` 이 뜻을 정하고 `onAct` 로 낸다(그림마다 따로 받지 않는다 — 겹친 그림이 누름을 가로채지 않게).
package struct GamesYutBoardView: View {
    let game: YutGameState
    let mySide: Int?
    let side: CGFloat
    let art: GamesYutTugSprites
    /// 내가 지금 둘 수 있는 수(누를 수 없는 때면 빈 줄).
    var legal: [YutMove] = []
    /// 사람이 고른 말 자리(`YutBoard.home` = 새 말).
    var picked: Int?
    /// 지금 움직임(없으면 nil)과 그 시작부터 흐른 초.
    var event: GamesYutEvent?
    var elapsed: Double = 0
    var onAct: (GamesYutPickRule.Tap) -> Void = { _ in }
    private static let space = "games-yut-board"

    package init(game: YutGameState, mySide: Int?, side: CGFloat, art: GamesYutTugSprites, legal: [YutMove] = [], picked: Int? = nil,
                 event: GamesYutEvent? = nil, elapsed: Double = 0, onAct: @escaping (GamesYutPickRule.Tap) -> Void = { _ in }) {
        self.game = game
        self.mySide = mySide
        self.side = side
        self.art = art
        self.legal = legal
        self.picked = picked
        self.event = event
        self.elapsed = elapsed
        self.onAct = onAct
    }

    private var newOpacity: Double { GamesYutPickRule.newPieceOpacity(event: event, elapsed: elapsed) }

    private var g: GamesYutGeometry { GamesYutGeometry(side: side) }
    private func mine(_ s: Int) -> Bool { s == (mySide ?? 0) }

    package var body: some View {
        let sources = GamesYutPickRule.sources(legal: legal, in: game, newPieceOpacity: newOpacity)
        let pick = GamesYutPickRule.effectivePick(picked, legal: legal, in: game, sources: sources)
        let targets = GamesYutPickRule.targets(from: pick, legal: legal, in: game, geometry: g)
        // 오른쪽 칸부터 그린다 — 옆 칸에 말이 붙어 서 있어도 뒤에서 내민 잔상이 그 말에 가리지 않게.
        let stacks = stacksToDraw.sorted { (g.point($0.pos).x, $0.side) > (g.point($1.pos).x, $1.side) }
        let standingAt = Set(stacks.map(\.pos))
        ZStack(alignment: .topLeading) {
            board
            // 갈 곳이 보이는 동안 판을 살짝 가라앉혀 잔상이 떠 보이게.
            if !targets.isEmpty {
                RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.12, green: 0.07, blue: 0.03).opacity(0.26))
                    .frame(width: side * 0.858, height: side * 0.858)
                    .position(x: side / 2, y: side / 2)
            }
            // 고를 말이 하나뿐이라 갈 곳이 저절로 보이면, 멈춘 윷가락과 결과 글은 말 · 잔상 아래에 깔린다(갈 곳을 가리지 않게).
            if case .thrown(let t) = event, !targets.isEmpty { sticks(t) }
            ForEach(stacks, id: \.self) { stack in
                let isMine = mine(stack.side)
                let canPick = isMine && sources.contains(stack.pos)
                ForEach(targets.filter { !$0.move.exits && $0.move.to == stack.pos }, id: \.move) { ghost($0, behind: true) }
                standing(mine: isMine, count: stack.pieces.count, foot: GamesYutPickRule.standingFoot(stack.pos, targets: targets, geometry: g), picked: isMine && pick == stack.pos,
                         glowing: canPick && pick == nil, label: "\(isMine ? YutNoticeText.me : "상대") 말 \(stack.pieces.count)개",
                         source: canPick ? stack.pos : nil)
            }
            if legal.contains(where: { GamesYutPickRule.source($0, in: game) == YutBoard.home }), newOpacity > 0 {
                newPiece(picked: pick == YutBoard.home, glowing: pick == nil).opacity(newOpacity)
            }
            ForEach(targets.filter { $0.move.exits || !standingAt.contains($0.move.to) }, id: \.move) { ghost($0, behind: false) }
            if case .moved(let move) = event { moving(move) }
            if case .thrown(let t) = event, targets.isEmpty { sticks(t) }
            // 누름은 맨 위 투명한 판 하나가 받는다 — 그림이 누름을 가로채지 못하고, 읽어 주기 칸도 말마다 제 크기로 남는다
            // (누름을 바깥 판에 붙이면 고를 수 있는 첫 말의 칸이 판 전체로 커진다 — 12-22 시뮬레이터 손가락 한 판에서 잡음).
            Color.clear
                .frame(width: side, height: side)
                .contentShape(Rectangle().inset(by: -g.tapOutset))
                .onTapGesture(coordinateSpace: .named(Self.space)) { location in
                    guard !legal.isEmpty else { return }
                    onAct(GamesYutPickRule.tap(at: location, picked: pick, sources: sources, targets: targets, geometry: g))
                }
                .accessibilityHidden(true)
        }
        .frame(width: side, height: side)
        .coordinateSpace(.named(Self.space))
    }

    /// 갈 곳 잔상 하나. 말이 서 있는 칸(`behind`)이면 그 말 뒤에서 살짝 내미니 조금 더 진하게.
    private func ghost(_ target: GamesYutPickRule.Target, behind: Bool) -> some View {
        GamesYutPiece(mine: true, art: art, width: g.pieceWidth, count: target.move.group.count)
            .opacity(behind ? 0.75 : 0.6)
            .accessibilityElement()
            .accessibilityLabel(Text(YutNoticeText.targetLabel(target.move)))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onAct(.move(target.move)) }
            .position(g.pieceCenter(target.foot))
    }

    /// 자리에 선 말 하나 — 고른 말은 살짝 들리고 밝게, 고를 수 있는 말은 은은하게 빛난다.
    /// 읽어 주기 칸은 `.position` 앞에서 정한다 — 뒤에 붙이면 칸이 판 전체가 된다(12-22 시뮬레이터 손가락 한 판에서 잡음).
    private func standing(mine: Bool, count: Int, foot: CGPoint, picked: Bool, glowing: Bool, label: String, source: Int?) -> some View {
        GamesYutPiece(mine: mine, art: art, width: g.pieceWidth, count: count, glowing: picked || glowing)
            .accessibilityElement()
            .accessibilityLabel(Text(label))
            .accessibilityHidden(source != nil)
            // 누를 수 있을 때만 버튼으로 읽힌다(동작을 늘 달면 상대 말 · 윷이 도는 중의 말도 버튼이 된다).
            .overlay {
                if let source {
                    Color.clear.accessibilityElement().accessibilityLabel(Text(label)).accessibilityAddTraits(.isButton)
                        .accessibilityAction { onAct(.pick(source)) }
                }
            }
            .position(g.pieceCenter(foot, lift: picked ? g.pieceHeight * 0.1 : 0))
    }

    /// 새 말 — 판 안 방과 아랫줄 사이.
    private func newPiece(picked: Bool, glowing: Bool) -> some View {
        let foot = g.newPieceFoot
        return ZStack(alignment: .topLeading) {
            standing(mine: true, count: 1, foot: foot, picked: picked, glowing: glowing, label: YutNoticeText.newPiece, source: YutBoard.home)
            Text(YutNoticeText.newPiece)
                .font(.system(size: max(11, side * 0.032), weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(Color(red: 0.49, green: 0.39, blue: 0.86)))
                .position(x: foot.x, y: foot.y - g.pieceHeight * 1.2)
                .accessibilityHidden(true)
        }
        .frame(width: side, height: side)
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
            let f = move.foot(at: elapsed, geometry: g, homeFoot: mine(move.side) ? g.newPieceFoot : nil)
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
