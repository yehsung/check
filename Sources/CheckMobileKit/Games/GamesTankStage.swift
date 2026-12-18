import CheckCore
import CoreGraphics
import SwiftUI

// MARK: - 아잉 탱크 — 폰 판 화면(캔버스 · 위 아래 띠 · 시작/결과 카드 · 조작 띠)
//
// 설계서 v0.1 §2.2(폰 캔버스 = 폭−32 × 302/292) · §6(시작 · 판 깸 · 결과) · §7.2(조작 띠는 캔버스 밖 아래 — 왼쪽 이동 막대 ·
// 가운데 지뢰 단추 · 오른쪽 겨눔 막대) · §8(점수 글자) · v0.2(이름 · 그림). 화면 기준은 맥 렌더(render-mac-art-0235) — 같은 요소 ·
// 같은 글을 폰 꼴로: 맥 오른쪽 상태 칸(판 칩 · 동료 · 목숨 · 포탄 · 지뢰 · 판 시간)을 판 위 · 아래 띠로 접었다.
//
// 플랫폼 없음 — macOS `swift test` 가 ImageRenderer 로 판 · 카드 · 조작 띠를 굽는다(축구 `GamesSoccerStage` 와 같은 꼴).
// 판 위 톡 = 시작 · 다시(카드 단추 칸은 `GamesTankCardLayout` 한 표 — 그림과 판정이 같은 표를 읽는다). 놀이 중 판 위 톡은 아무것도 안 한다.

/// 폰 글자(맥과 같은 낱말 · v0.2 '판' · '포탄' · '지뢰').
package enum GamesTankText {
    /// 조작 줄(시작 카드 · 하는 법 두 번째 줄).
    package static let controlHint = "왼쪽 막대로 이동 · 오른쪽 막대를 끌어 겨누고 떼면 발사 · 지뢰 단추"
    /// 보이스오버 안내(설계서 §7.2 — 눈 없이 놀 수는 없다).
    package static let voiceOverNotice = "이 게임은 화면을 보며 해요"
    package static let startAction = "톡 해서 시작"
    package static let againAction = "톡 해서 다시"
    package static let blockedAction = "지금은 할 수 없어요"
    package static let clearStamp = "판 깸"
    package static let allClearStamp = "다 깸"
    package static let allClearLine = "20판을 다 깼어요!"
    package static let overTitle = "목숨을 다 썼어요"
    package static let timeWarning = "30초 남았어요"
    package static let moveStick = "이동"
    package static let aimStick = "겨눔"
    package static let mineButton = "지뢰"
    package static let mineTicking = "째깍"
}

/// 시작 · 결과 카드의 자리와 단추 칸(논리 292×302 좌표). 카드는 누름을 받지 않고, 판 위 톡 하나가 이 표로 단추를 가른다 —
/// 단추 밖 톡은 **기본 = 이어하기**(설계서 §6 · 맥 `TankCardLayout` 과 같은 규칙).
enum GamesTankCardLayout {
    static let size = CGSize(width: 232, height: 158)
    static var origin: CGPoint {
        CGPoint(x: ((MiniGameCanvas.logicalWidth - size.width) / 2).rounded(),
                y: (GamesTankGeometry.boardOrigin.y + (GamesTankGeometry.boardSize.height - size.height) / 2).rounded())
    }
    static let sidePadding: CGFloat = 16
    static let bottomPadding: CGFloat = 14
    static let buttonHeight: CGFloat = 32
    static let buttonSpacing: CGFloat = 8

    static func buttonRects(checkpoint: Int) -> [(button: TankStartChoice.Button, rect: CGRect)] {
        let y = origin.y + size.height - bottomPadding - buttonHeight
        let inner = size.width - sidePadding * 2
        guard TankStartChoice.checkpoint(stored: checkpoint) > 1 else {
            return [(.fromStart, CGRect(x: origin.x + sidePadding, y: y, width: inner, height: buttonHeight))]
        }
        let w = (inner - buttonSpacing) / 2
        return [(.fromStart, CGRect(x: origin.x + sidePadding, y: y, width: w, height: buttonHeight)),
                (.fromCheckpoint, CGRect(x: origin.x + sidePadding + w + buttonSpacing, y: y, width: w, height: buttonHeight))]
    }

    /// 논리 점이 든 단추(없으면 nil).
    static func hit(_ p: CGPoint, checkpoint: Int) -> TankStartChoice.Button? {
        buttonRects(checkpoint: checkpoint).first { $0.rect.contains(p) }?.button
    }

    /// 화면 점(캔버스 폭 `width` — 캔버스는 폭이 정하므로 레터박스가 없다) → 논리 점.
    static func logical(_ p: CGPoint, canvasWidth width: CGFloat) -> CGPoint {
        guard width > 0 else { return .zero }
        let k = MiniGameCanvas.logicalWidth / width
        return CGPoint(x: p.x * k, y: p.y * k)
    }
}

// MARK: - 캔버스(판 + 띠 + 카드)

/// 폰 탱크 캔버스 한 장. 논리 292×302 로 짓고 폭에 맞춰 키운다(비율 유지 · 캔버스는 폭이 정한다).
struct GamesTankCanvas: View {
    let screen: TankScreen
    let checkpoint: Int
    let blockReason: String?
    let sprites: GamesTankSprites
    var reduceMotion = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = GamesTankPalette(scheme)
        GeometryReader { geo in
            let k = min(geo.size.width / MiniGameCanvas.logicalWidth, geo.size.height / MiniGameCanvas.logicalHeight)
            GamesTankLogicalBoard(screen: screen, checkpoint: checkpoint, blockReason: blockReason, sprites: sprites,
                                  palette: palette, reduceMotion: reduceMotion)
                .frame(width: MiniGameCanvas.logicalWidth, height: MiniGameCanvas.logicalHeight)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .background(palette.floor)
    }
}

/// 논리 크기 판 한 장(띠 · 판 · 카드) — 그림 크기는 논리pt 그대로.
struct GamesTankLogicalBoard: View {
    let screen: TankScreen
    let checkpoint: Int
    let blockReason: String?
    let sprites: GamesTankSprites
    let palette: GamesTankPalette
    let reduceMotion: Bool
    /// 〔게임 스위치 12-12〕 서버가 탱크를 껐다 — 카드의 시작 · 다시 단추를 숨기고 그 자리에 안내 한 줄(v2 — 다른 혼자 게임 카드와 같게)
    /// (판 위 톡도 `GamesPlayController.newRoundsAllowed` 가 막는다).
    @Environment(\.gamesNewRoundsOff) private var newRoundsOff

    var body: some View {
        let hud = screen.hud
        ZStack(alignment: .topLeading) {
            palette.floor
            Canvas { ctx, _ in
                GamesTankPainter(screen: screen, palette: palette, sprites: sprites, meRider: nil, enemyRider: nil,
                                 reduceMotion: reduceMotion).draw(&ctx)
            }
            .frame(width: MiniGameCanvas.logicalWidth, height: MiniGameCanvas.logicalHeight)
            topBand(hud)
            bottomBand(hud)
            overlay
        }
        .frame(width: MiniGameCanvas.logicalWidth, height: MiniGameCanvas.logicalHeight, alignment: .topLeading)
    }

    // MARK: 위 띠 — 판 칩 · 남은 동료 얼굴 동그라미 · 목숨 ♥(설계서 §6)

    private func topBand(_ hud: TankHUD) -> some View {
        HStack(spacing: 6) {
            Text(TankScoreText.stageName(hud.stage))
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(palette.text)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(palette.chip))
                .overlay(Capsule().stroke(palette.chipStroke, lineWidth: 1))
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                ForEach(Array(hud.mates.prefix(12).enumerated()), id: \.offset) { _, alive in
                    Circle()
                        .fill(alive ? GamesTankColors.enRider : palette.faint)
                        .overlay(Circle().stroke(alive ? GamesTankColors.enOutline : .clear, lineWidth: 1))
                        .frame(width: 10, height: 10)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(0..<TankConst.lives, id: \.self) { i in
                    Image(systemName: i < hud.lives ? "heart.fill" : "heart")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(i < hud.lives ? palette.warn : palette.faint)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(width: MiniGameCanvas.logicalWidth, height: GamesTankGeometry.boardOrigin.y)
    }

    // MARK: 아래 띠 — 포탄 4알 · 지뢰 · 판 시간(150초부터 '30초 남았어요')

    private func bottomBand(_ hud: TankHUD) -> some View {
        let top = GamesTankGeometry.boardOrigin.y + GamesTankGeometry.boardSize.height
        return HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(0..<TankConst.meMaxShells, id: \.self) { i in
                    Circle()
                        .fill(i < hud.shellsLeft ? GamesTankColors.shellMe : palette.faint)
                        .overlay(Circle().stroke(GamesTankColors.meTrack.opacity(i < hud.shellsLeft ? 0.8 : 0.3), lineWidth: 1))
                        .frame(width: 9, height: 9)
                }
            }
            minePill(hud)
            Spacer(minLength: 0)
            Text(TankScoreText.clock(deciseconds: hud.stageDeciseconds))
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(hud.timeWarning ? palette.warn : palette.text)
        }
        .padding(.horizontal, 8)
        .frame(width: MiniGameCanvas.logicalWidth, height: MiniGameCanvas.logicalHeight - top)
        .offset(y: top)
    }

    private func minePill(_ hud: TankHUD) -> some View {
        let ticking: Bool
        if case .ticking = hud.mine { ticking = true } else { ticking = false }
        return HStack(spacing: 3) {
            Circle().fill(GamesTankColors.mine).overlay(Circle().stroke(GamesTankColors.cream, lineWidth: 1.2)).frame(width: 9, height: 9)
            Text(ticking ? GamesTankText.mineTicking : GamesTankText.mineButton)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(ticking ? palette.warn : palette.subtext)
        }
        .padding(.horizontal, 6)
        .frame(height: 16)
        .background(Capsule().fill(palette.chip))
    }

    // MARK: 판 위 카드(누름을 받지 않는다 — 판 위 톡이 `GamesTankCardLayout` 으로 가른다)

    @ViewBuilder
    private var overlay: some View {
        let engine = screen.engine
        switch engine.phase {
        case .ready:
            dim
            card(result: false)
        case .result:
            dim
            card(result: true)
        case .intro:
            dim
            memo(title: TankScoreText.stageName(engine.stage), line: engine.stageDef(engine.stage).line, stamp: nil,
                 pop: Double(TankConst.introTicks - engine.phaseLeft))
        case .cleared:
            memo(title: TankScoreText.stageName(engine.stage), line: engine.stageDef(engine.stage).line, stamp: GamesTankText.clearStamp,
                 pop: Double(TankConst.clearTicks - engine.phaseLeft))
        case .allClear:
            dim
            memo(title: TankResultText.title(score: engine.score), line: GamesTankText.allClearLine, stamp: GamesTankText.allClearStamp, pop: 30)
        case .over:
            dim
            memo(title: GamesTankText.overTitle, line: TankScoreText.stageName(engine.stage), stamp: nil, pop: 30)
        case .playing, .hit:
            if engine.phase == .playing, engine.stageTick >= TankConst.timeWarnFrom {
                Text(GamesTankText.timeWarning)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(Capsule().fill(palette.warn))
                    .frame(width: MiniGameCanvas.logicalWidth)
                    .offset(y: GamesTankGeometry.boardOrigin.y + 8)
            }
        }
    }

    private var dim: some View {
        palette.dim
            .frame(width: GamesTankGeometry.boardSize.width, height: GamesTankGeometry.boardSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .offset(x: GamesTankGeometry.boardOrigin.x, y: GamesTankGeometry.boardOrigin.y)
    }

    private func memo(title: String, line: String, stamp: String?, pop: Double) -> some View {
        let k = reduceMotion ? 1 : min(1, max(0, pop / 10))
        return VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(line)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 16)
        .frame(width: 204, height: 72)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.cardStroke, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if let stamp {
                Text(stamp)
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(GamesTankColors.stamp)
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(GamesTankColors.stamp, lineWidth: 2))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 12, y: -11)
            }
        }
        .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.15), radius: 10, y: 4)
        .scaleEffect(0.88 + 0.12 * k)
        .frame(width: MiniGameCanvas.logicalWidth, height: GamesTankGeometry.boardSize.height)
        .offset(y: GamesTankGeometry.boardOrigin.y)
    }

    /// 시작 카드 · 결과 카드(단추 칸은 `GamesTankCardLayout` 표 그대로 — 판정과 같은 자리).
    private func card(result: Bool) -> some View {
        let engine = screen.engine
        let blocked = blockReason != nil
        let open = TankStartChoice.checkpoint(stored: checkpoint)
        let title = result ? TankResultText.title(score: engine.score) : MiniGameKind.tank.title
        let subtitle: String
        if let blockReason { subtitle = blockReason }
        else if result { subtitle = TankResultText.subtitle(score: engine.score, bestAtStart: screen.bestAtStart) }
        else { subtitle = MiniGameKind.tank.howToPlay }
        let record = result && TankResultText.isRecord(score: engine.score, bestAtStart: screen.bestAtStart)
        let rects = GamesTankCardLayout.buttonRects(checkpoint: blocked ? 1 : open)
        let size = GamesTankCardLayout.size
        let origin = GamesTankCardLayout.origin
        let lockTint = palette.subtext
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 5) {
                Image(systemName: blocked ? "lock.fill" : (result ? "flag.checkered" : MiniGameKind.tank.icon))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(blocked ? lockTint : palette.accent)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill((blocked ? lockTint : palette.accent).opacity(0.16)))
                Text(title)
                    .font(.system(size: result ? 20 : 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: record ? .bold : .regular))
                    .foregroundStyle(blocked ? lockTint : (record ? palette.good : palette.subtext))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            .padding(.horizontal, GamesTankCardLayout.sidePadding)
            .frame(width: size.width, height: size.height - GamesTankCardLayout.bottomPadding - GamesTankCardLayout.buttonHeight - 4,
                   alignment: .top)
            ForEach(Array((newRoundsOff ? [] : rects).enumerated()), id: \.offset) { _, item in
                let primary = item.button == .fromCheckpoint || rects.count == 1
                let label: String = {
                    if blocked { return GamesTankText.blockedAction }
                    if rects.count == 1 { return result ? GamesTankText.againAction : GamesTankText.startAction }
                    return item.button == .fromStart ? TankStartChoice.fromStartTitle : TankStartChoice.checkpointTitle(open)
                }()
                let tint = blocked ? palette.subtext : palette.accent
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(primary && !blocked ? Color.white : tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: item.rect.width, height: item.rect.height)
                    .background(Capsule().fill(primary && !blocked ? tint : tint.opacity(0.14)))
                    .overlay(Capsule().stroke(tint.opacity(0.45), lineWidth: 1))
                    .offset(x: item.rect.minX - origin.x, y: item.rect.minY - origin.y)
            }
            // 〔게임 스위치 v2〕 단추 줄 자리에 안내 한 줄(카드 보조 글자색 · 빨강 아님).
            if newRoundsOff {
                Text(GameSwitchText.off)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.subtext)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: size.width, height: GamesTankCardLayout.buttonHeight)
                    .offset(y: size.height - GamesTankCardLayout.bottomPadding - GamesTankCardLayout.buttonHeight)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(LinearGradient(colors: [palette.accent.opacity(0.45), palette.cardStroke], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1))
        .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.15), radius: 10, y: 4)
        .offset(x: origin.x, y: origin.y)
    }
}

// MARK: - 조작 띠(캔버스 밖 아래 · 높이 132 — 설계서 §7.2)

/// 조작 띠의 수치(순수 — 시험이 잰다).
enum GamesTankControlLayout {
    static let height: CGFloat = 132
    static let stickDiameter: CGFloat = 104
    static let mineDiameter: CGFloat = 56
    static var stickRadius: CGFloat { stickDiameter / 2 }

    /// 이동 막대 끌기 → 이동 비트(30% 안은 멈춤 · 8방향 — 엔진과 같은 정수 방향 함수).
    static func moveBits(_ t: CGSize) -> Int {
        TankBoardGeometry.stickMoveBits(dx: Double(t.width), dy: Double(t.height), radius: Double(stickRadius))
    }

    /// 겨눔 막대 끌기 → 방향 번호(25% 안이면 nil).
    static func aim(_ t: CGSize) -> Int? {
        TankBoardGeometry.stickAim(dx: Double(t.width), dy: Double(t.height), radius: Double(stickRadius))
    }

    /// 손잡이 자리(막대 둥근 판 밖으로 안 나가게 자른다).
    static func knob(_ t: CGSize) -> CGSize {
        let r = stickRadius - 18
        let d = (t.width * t.width + t.height * t.height).squareRoot()
        guard d > r, d > 0 else { return t }
        return CGSize(width: t.width * r / d, height: t.height * r / d)
    }
}

/// 겨눔 막대 한 접촉의 판정(뗌 = 발사 · 톡 = 발사 · 밖으로 끌었다 가운데로 돌아와 떼면 취소) — 순수 값(시험이 잰다).
struct GamesTankAimGesture: Equatable {
    /// 이 접촉이 한 번이라도 25% 밖으로 나갔나.
    private(set) var wentOut = false

    /// 끌기 한 프레임 — 지금 든 방향(nil = 가운데).
    mutating func drag(_ t: CGSize) -> Int? {
        let k = GamesTankControlLayout.aim(t)
        if k != nil { wentOut = true }
        return k
    }

    /// 뗌 — 발사하나.
    func releaseFires(_ t: CGSize) -> Bool {
        GamesTankControlLayout.aim(t) != nil || !wentOut
    }
}

/// 조작 띠. 세 부품은 **서로 다른 뷰의 제스처**라 동시에 눌린다. 눌림은 `@GestureState` 라 시스템 제스처 · 전화로 `onEnded` 가
/// 안 와도 굳지 않는다(값이 nil 로 돌아오는 순간 이동을 놓는다). 정지 중에는 죽어 있다(구동기가 입력을 막는다).
struct GamesTankControls: View {
    let controller: GamesPlayController

    @Environment(\.colorScheme) private var scheme
    @GestureState private var moveDrag: CGSize?
    @GestureState private var aimDrag: CGSize?
    @GestureState private var minePressed = false
    @State private var aimGesture = GamesTankAimGesture()

    var body: some View {
        let palette = GamesTankPalette(scheme)
        HStack(spacing: 0) {
            stick(title: GamesTankText.moveStick, offset: moveDrag, tint: GamesTankColors.meHull, palette: palette)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($moveDrag) { value, state, _ in state = value.translation })
            Spacer(minLength: 8)
            mineButton(palette)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($minePressed) { _, state, _ in state = true })
            Spacer(minLength: 8)
            stick(title: GamesTankText.aimStick, offset: aimDrag, tint: GamesTankColors.shellEn, palette: palette)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($aimDrag) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        if aimGesture.releaseFires(value.translation) { controller.tankFire() }
                        aimGesture = GamesTankAimGesture()
                    })
        }
        .padding(.horizontal, 6)
        .frame(height: GamesTankControlLayout.height)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.panelStroke, lineWidth: 1))
        .onChange(of: moveDrag) { _, t in controller.tankMove(bits: t.map(GamesTankControlLayout.moveBits) ?? 0) }
        .onChange(of: aimDrag) { old, t in
            if old == nil { aimGesture = GamesTankAimGesture() }
            guard let t else { return }
            controller.tankAim(aimGesture.drag(t))
        }
        .onChange(of: minePressed) { _, pressed in if pressed { controller.tankMine() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GamesTankText.voiceOverNotice)
    }

    private func stick(title: String, offset: CGSize?, tint: Color, palette: GamesTankPalette) -> some View {
        let d = GamesTankControlLayout.stickDiameter
        let knob = GamesTankControlLayout.knob(offset ?? .zero)
        return ZStack {
            Circle().fill(palette.chip)
            Circle().stroke(palette.chipStroke, lineWidth: 1.5)
            Circle().stroke(palette.faint, style: StrokeStyle(lineWidth: 1, dash: [3, 4])).padding(d * 0.30)
            Circle()
                .fill(tint.opacity(offset == nil ? 0.75 : 0.95))
                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1.5))
                .frame(width: 40, height: 40)
                .offset(knob)
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.subtext)
                .offset(y: d / 2 - 12)
        }
        .frame(width: d, height: d)
        .contentShape(Circle())
    }

    private func mineButton(_ palette: GamesTankPalette) -> some View {
        let d = GamesTankControlLayout.mineDiameter
        return VStack(spacing: 4) {
            ZStack {
                Circle().fill(GamesTankColors.mine.opacity(minePressed ? 1 : 0.88))
                Circle().stroke(GamesTankColors.cream, lineWidth: 3).padding(3)
                Circle().fill(GamesTankColors.cream).frame(width: 10, height: 10)
            }
            .frame(width: d, height: d)
            .scaleEffect(minePressed ? 0.94 : 1)
            Text(GamesTankText.mineButton)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.subtext)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - 게임 탭 타일 그림

/// 게임 탭 타일(무대 색 — 두 모드 같음): 무늬 없는 어두운 바닥 위 보라 네모 탱크 · 옥빛 동료 둘.
struct GamesTankTileArt: View {
    let size: CGSize

    var body: some View {
        Canvas { ctx, sz in
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(gamesTankHex(0x262B38)))
            func tank(_ c: CGPoint, _ s: CGFloat, me: Bool) {
                let body = CGRect(x: c.x - s / 2, y: c.y - s / 2, width: s, height: s)
                ctx.fill(Path(roundedRect: body, cornerRadius: s * 0.22), with: .color(me ? GamesTankColors.meHull : GamesTankColors.enHull))
                ctx.fill(Path(ellipseIn: body.insetBy(dx: s * 0.28, dy: s * 0.28)), with: .color(me ? GamesTankColors.meRider : GamesTankColors.enRider))
            }
            tank(CGPoint(x: sz.width * 0.30, y: sz.height * 0.66), min(sz.width, sz.height) * 0.30, me: true)
            tank(CGPoint(x: sz.width * 0.72, y: sz.height * 0.30), min(sz.width, sz.height) * 0.22, me: false)
            tank(CGPoint(x: sz.width * 0.80, y: sz.height * 0.72), min(sz.width, sz.height) * 0.22, me: false)
            ctx.fill(Path(ellipseIn: CGRect(x: sz.width * 0.48, y: sz.height * 0.47, width: 6, height: 6)), with: .color(GamesTankColors.shellMe))
        }
        .frame(width: size.width, height: size.height)
    }
}
