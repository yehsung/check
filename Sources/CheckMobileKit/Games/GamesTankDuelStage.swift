import CheckCore
import CheckMobileShared
import CoreGraphics
import SwiftUI

// MARK: - 아잉 탱크 1:1 — 폰 판 화면 몸통(12-18 · #d_n2D4WxXkAbNo)
//
// 축구 1:1 폰 판(`GamesSoccerStage`)과 같은 차례: 사람 줄(나 · 점수 · 시계 · 상대) → 판 캔버스(덮개 — 기다림 · 느린 연결 · 가림막) →
// 조작 띠(혼자 판 탱크와 같은 손짓 — 왼쪽 이동 막대 · 가운데 지뢰 · 오른쪽 겨눔 막대, 떼면 발사) 또는 결과 두 단추 → 판돈 줄.
// 판 그림은 혼자 판 폰 탱크와 같은 붓(`GamesTankDuelPainter`). 글은 코어 `TankDuelStore.scene(at:)` 한 곳(맥과 같은 식).
// 플랫폼 없음 — 맥 `swift test` 가 ImageRenderer 로 굽는다. 두 모드는 색만 다르다(구성 한 벌).

package enum GamesTankDuelLayout {
    static let topGap: CGFloat = 8
    static let peopleRowHeight: CGFloat = 56
    static let canvasGap: CGFloat = 10
    static let canvasRadius: CGFloat = 16
    static let controlGap: CGFloat = 12
    static let footerGap: CGFloat = 8
    static let footerHeight: CGFloat = 20
    static let faceSize: CGFloat = 40

    /// 판 캔버스 — 화면 폭 − 32, 판(13 × 11 칸)에 가장자리 3pt 만 두른 논리 비(292 × 248). 혼자 판의 위아래 머리 띠(점수 · 시계)는
    /// 1:1 에선 사람 줄이 맡아 캔버스에서 뺀다(빈 띠가 남지 않게).
    static let logicalInset = GamesTankGeometry.boardOrigin.x
    static let logicalSize = CGSize(width: GamesTankGeometry.boardSize.width + logicalInset * 2,
                                    height: GamesTankGeometry.boardSize.height + logicalInset * 2)

    package static func canvasSize(screenWidth: CGFloat) -> CGSize {
        let w = max(200, screenWidth - 32)
        return CGSize(width: w, height: (w * logicalSize.height / logicalSize.width).rounded())
    }
}

/// 판 한 장의 값(스토어를 읽어 한 번에 만든다 — 몸통은 값만 그린다).
package struct GamesTankDuelMatchModel {
    package typealias Person = GamesSoccerMatchModel.Person
    package typealias Cover = GamesSoccerMatchModel.Cover

    package enum Controls: Equatable {
        /// 조작 띠. `enabled` 거짓 = 흐리게(준비 · 느린 연결 · 결과 기다림 — 누름은 코어가 버린다).
        /// `holdsMove` 참 = 흐린 동안에도 이동 막대만 손가락을 따라 쥔 값을 적는다(준비 기다림 — 판이 서는 첫 장에 눌린다 · 12-22 검토 ④).
        case sticks(enabled: Bool, holdsMove: Bool = false)
        case result(primary: String, secondary: String, unlocked: Bool, primaryEnabled: Bool)
    }

    package var left: Person
    package var right: Person
    package var myScore: Int64?
    package var theirScore: Int64?
    package var scene: TankDuelScene
    package var controls: Controls
    package var footer: String?
    package var cover: Cover

    @MainActor
    package static func duel(store: TankDuelStore, now: TimeInterval, myName: String, myCharacter: String?) -> GamesTankDuelMatchModel? {
        guard let match = store.match else { return nil }
        let screen = store.screen(at: now)
        let scene = store.scene(at: now)
        var myTrouble: String?
        var theirTrouble: String?
        if screen == .playing || screen == .countdown, store.waitLevel == .curtain {
            if store.curtainIsMine { myTrouble = GamesSoccerText.disconnected } else { theirTrouble = GamesSoccerText.disconnected }
        } else if screen == .slowLink {
            myTrouble = GamesSoccerText.slow
        }
        let left = Person(name: GamesSoccerText.nameWithDevice(myName, platform: "ios"), characterID: myCharacter, isMe: true,
                          trouble: myTrouble)
        let right = Person(name: GamesSoccerText.nameWithDevice(match.opponentName, platform: match.opponentPlatform),
                           characterID: match.opponentCharacter ?? AingCharacterArt.resolvedID(nil), isMe: false, trouble: theirTrouble)
        let controls: Controls = match.isFinished
            ? .result(primary: GamesSoccerText.rematch(stake: match.stake), secondary: TankDuelText.backToLobby,
                      unlocked: store.resultUnlocked, primaryEnabled: !match.opponentID.isEmpty && !match.otherDevice && !store.isSwitchedOff)
            : .sticks(enabled: store.takesKeys, holdsMove: store.holdsMoveStick)
        let cover: Cover
        switch screen {
        case .lobby, .finished:
            cover = .none
        case .waiting:
            cover = .waiting(line: TankDuelText.waitingLine(match), subline: TankDuelText.waitingSubline(match))
        case .slowLink:
            let slow = match.slowLink
            let answered: String? = slow?.me == "no" || store.slowAnswer == false ? TankDuelText.slowQuit
                : (slow?.me != nil || store.slowAnswer != nil ? TankDuelText.slowMineContinued : nil)
            let opponent: String = switch slow?.opponent {
            case "ok": TankDuelText.slowOpponentContinued
            case "no": TankDuelText.slowOpponentQuit
            default: TankDuelText.slowOpponentPicking
            }
            cover = .slow(rttLine: TankDuelText.slowRTTLine(slow?.rttMs ?? store.readyRTTMs), opponent: opponent, answered: answered,
                          deadlineSeconds: slow?.deadlineMs.map { Int((($0 - store.estimatedServerNowMs) / 1000).rounded(.up)) })
        case .countdown, .playing:
            if store.waitLevel == .curtain {
                cover = .curtain(mine: store.curtainIsMine, seconds: store.curtainSeconds(at: now),
                                 score: "\(store.myScore) : \(store.theirScore)")
            } else if store.finalSent || match.meFinalSent {
                cover = .resultChecking
            } else if store.waitLevel == .hint {
                cover = .hint
            } else {
                cover = .none
            }
        }
        let unknown = store.scoreUnknown
        let mine: Int64? = unknown ? nil : (match.isFinished ? (match.myFinalGoals ?? store.myScore) : store.myScore)
        let theirs: Int64? = unknown ? nil : (match.isFinished ? (match.theirFinalGoals ?? store.theirScore) : store.theirScore)
        return GamesTankDuelMatchModel(left: left, right: right, myScore: mine, theirScore: theirs, scene: scene, controls: controls,
                                       footer: GamesSoccerText.stakeFooter(match.stake), cover: cover)
    }
}

/// 판 화면 몸통. 손가락 · 단추는 닫힘으로 건넨다(스토어를 읽지 않는다 — 시험이 그대로 굽는다).
package struct GamesTankDuelMatchColumn: View {
    package let model: GamesTankDuelMatchModel
    package let sprites: GamesTankSprites
    package let screenWidth: CGFloat
    package var onMove: (Int) -> Void = { _ in }
    package var onAim: (Int?) -> Void = { _ in }
    package var onFire: () -> Void = {}
    package var onMine: () -> Void = {}
    package var onPrimary: () -> Void = {}
    package var onSecondary: () -> Void = {}
    package var onSlowAnswer: (Bool) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme

    package init(model: GamesTankDuelMatchModel, sprites: GamesTankSprites, screenWidth: CGFloat,
                 onMove: @escaping (Int) -> Void = { _ in }, onAim: @escaping (Int?) -> Void = { _ in },
                 onFire: @escaping () -> Void = {}, onMine: @escaping () -> Void = {},
                 onPrimary: @escaping () -> Void = {}, onSecondary: @escaping () -> Void = {},
                 onSlowAnswer: @escaping (Bool) -> Void = { _ in }) {
        self.model = model
        self.sprites = sprites
        self.screenWidth = screenWidth
        self.onMove = onMove
        self.onAim = onAim
        self.onFire = onFire
        self.onMine = onMine
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
        self.onSlowAnswer = onSlowAnswer
    }

    package var body: some View {
        let L = GamesTankDuelLayout.self
        let canvas = L.canvasSize(screenWidth: screenWidth)
        VStack(spacing: 0) {
            GamesTankDuelPeopleRow(left: model.left, right: model.right, myScore: model.myScore, theirScore: model.theirScore,
                                   clock: model.scene.result == nil ? model.scene.clockText : nil)
                .frame(height: L.peopleRowHeight)
                .padding(.top, L.topGap)
            GamesTankDuelCanvas(scene: model.scene, sprites: sprites)
                .frame(width: canvas.width, height: canvas.height)
                .overlay { GamesSoccerCoverView(cover: model.cover, onResume: {}, onSlowAnswer: onSlowAnswer) }
                .clipShape(RoundedRectangle(cornerRadius: L.canvasRadius, style: .continuous))
                .padding(.top, L.canvasGap)
            Group {
                switch model.controls {
                case .sticks(let enabled, let holdsMove):
                    GamesTankDuelControls(enabled: enabled, holdsMove: holdsMove,
                                          onMove: onMove, onAim: onAim, onFire: onFire, onMine: onMine)
                        .opacity(enabled ? 1 : 0.45)
                case .result(let primary, let secondary, let unlocked, let primaryEnabled):
                    // 결과 두 단추는 제 높이(축구와 같은 줄) — 조작 띠 자리 위에 붙이고 아래는 비운다(화면이 출렁이지 않게 자리는 같다).
                    VStack(spacing: 0) {
                        GamesSoccerResultRow(primary: primary, secondary: secondary, unlocked: unlocked, primaryEnabled: primaryEnabled,
                                             onPrimary: onPrimary, onSecondary: onSecondary)
                            .frame(height: GamesSoccerLayout.buttonRowHeight)
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: GamesTankControlLayout.height)
            .padding(.top, L.controlGap)
            Text(model.footer ?? "")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: L.footerHeight)
                .padding(.top, L.footerGap)
        }
        .frame(width: canvas.width)
    }
}

/// 사람 줄 — [얼굴 · 이름 | 점수 · 시계 | 이름 · 얼굴]. 판 안 색 점으로 탱크와 잇는다.
struct GamesTankDuelPeopleRow: View {
    let left: GamesTankDuelMatchModel.Person
    let right: GamesTankDuelMatchModel.Person
    let myScore: Int64?
    let theirScore: Int64?
    let clock: String?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            face(left)
            label(left, ink: GamesTankColors.meHull, alignment: .leading)
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                HStack(spacing: 6) {
                    Text(myScore.map { "\($0)" } ?? TankDuelText.unknownScore).foregroundStyle(GamesTankColors.meHull)
                    Text(":").foregroundStyle(color(MobileThemePalette.label2))
                    Text(theirScore.map { "\($0)" } ?? TankDuelText.unknownScore).foregroundStyle(GamesTankColors.shellEn)
                }
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .monospacedDigit()
                Text(clock ?? " ")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color(MobileThemePalette.label2))
            }
            .fixedSize()
            Spacer(minLength: 4)
            label(right, ink: GamesTankColors.shellEn, alignment: .trailing)
            face(right)
        }
        .accessibilityElement(children: .combine)
    }

    private func color(_ pair: MobileThemePalette.Pair) -> Color { GamesSoccerPalette.color(pair, scheme) }

    private func label(_ person: GamesTankDuelMatchModel.Person, ink: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 5) {
                if alignment == .leading { Circle().fill(ink).frame(width: 8, height: 8) }
                Text(person.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(color(MobileThemePalette.label))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if alignment == .trailing { Circle().fill(ink).frame(width: 8, height: 8) }
            }
            if let trouble = person.trouble {
                Text(trouble)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color(trouble == GamesSoccerText.slow ? MobileThemePalette.pending : MobileThemePalette.danger))
            }
        }
    }

    private func face(_ person: GamesTankDuelMatchModel.Person) -> some View {
        let size = GamesTankDuelLayout.faceSize
        return ZStack {
            Circle().fill(color(MobileThemePalette.fill))
            if let image = AingCharacterArt.portraitImage(id: AingCharacterArt.resolvedID(person.characterID), expression: .neutral) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit().padding(size * 0.08)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 판 캔버스 — 논리 판(292 × 248 — 판 + 가장자리 3)을 폭에 맞춰 키운다(혼자 판 `GamesTankCanvas` 와 같은 길). 판 위 글은 누름을 받지 않는다.
package struct GamesTankDuelCanvas: View {
    package let scene: TankDuelScene
    package let sprites: GamesTankSprites
    @Environment(\.colorScheme) private var scheme

    package init(scene: TankDuelScene, sprites: GamesTankSprites) {
        self.scene = scene
        self.sprites = sprites
    }

    package var body: some View {
        let palette = GamesTankPalette(scheme)
        let logical = GamesTankDuelLayout.logicalSize
        GeometryReader { geo in
            let k = min(geo.size.width / logical.width, geo.size.height / logical.height)
            ZStack(alignment: .top) {
                palette.floor
                Canvas { ctx, _ in
                    guard let picture = scene.picture else { return }
                    // 판 자리(혼자 판 기하 — 위 머리 띠 30pt)를 가장자리 3pt 로 끌어올린다.
                    ctx.translateBy(x: 0, y: GamesTankDuelLayout.logicalInset - GamesTankGeometry.boardOrigin.y)
                    GamesTankDuelPainter(picture: picture, palette: palette, sprites: sprites, meRider: nil, enemyRider: nil).draw(&ctx)
                }
                if scene.result == nil, let point = scene.pointText {
                    Text(point)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10).frame(height: 22)
                        .background(Capsule().fill(GamesTankColors.meHull.opacity(0.9)))
                        .padding(.top, 4)
                }
                if scene.result == nil, let digit = scene.countdownDigit {
                    Text("\(digit)")
                        .font(.system(size: 64, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                        .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let result = scene.result {
                    GamesTankDuelResultCard(result: result)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: logical.width, height: logical.height, alignment: .top)
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .background(palette.floor)
        .accessibilityElement()
        .accessibilityLabel(GamesTankDuelCanvas.accessibility(scene))
    }

    package static func accessibility(_ scene: TankDuelScene) -> String {
        if let result = scene.result {
            let headline = result.headline ?? TankDuelNoticeText.headline(result.outcome)
            if result.hidesScore || result.scoreUnknown { return headline }
            return "\(headline) · 나 \(result.mine) 대 \(result.theirs)"
        }
        return "\(TankDuelNoticeText.gameName) 판 · \(scene.clockText ?? "")"
    }
}

/// 결과 카드(판 가운데 — 논리pt). 이김/짐/비김(또는 무효) · 점수 · 까닭 · 아랫줄.
struct GamesTankDuelResultCard: View {
    let result: TankDuelScene.Result

    var body: some View {
        ZStack {
            Rectangle().fill(Color.black.opacity(0.42))
            VStack(spacing: 5) {
                Text(result.headline ?? TankDuelNoticeText.headline(result.outcome))
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(ink)
                if !result.hidesScore {
                    Text(result.scoreUnknown ? TankDuelText.unknownScore : "\(result.mine) : \(result.theirs)")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                }
                if !result.reason.isEmpty {
                    Text(result.reason)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(result.footnote)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Color.white.opacity(0.65))
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: 230)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 0.12, green: 0.13, blue: 0.26).opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ink.opacity(0.6), lineWidth: 1))
        }
    }

    private var ink: Color {
        if result.headline != nil { return Color(red: 0.58, green: 0.68, blue: 0.80) }
        switch result.outcome {
        case .win: return Color(red: 0.35, green: 0.88, blue: 0.63)
        case .loss: return Color(red: 1.0, green: 0.45, blue: 0.46)
        case .draw: return Color(red: 0.58, green: 0.68, blue: 0.80)
        }
    }
}

/// 조작 띠 — 혼자 판 `GamesTankControls` 와 같은 모양 · 같은 손짓(왼쪽 이동 막대 · 가운데 지뢰 · 오른쪽 겨눔 막대 — 떼면 발사).
/// 눌림은 `@GestureState` 라 전화 · 제어 센터로 놓음이 안 와도 굳지 않는다(값이 nil 로 돌아오는 순간 이동을 놓는다).
/// 띠가 사라질 때(판 끝 — 결과 단추로 바뀜 · 화면 떠남)는 `@GestureState` 가 버려져 `onChange` 가 안 불리므로 이동을 놓는다(`onDisappear` —
/// 언덕 페달 줄과 같은 꼴 · 12-22 검토 ①).
struct GamesTankDuelControls: View {
    /// 키를 받는 단계(3-2-1 · 판) — 세 조작 모두 손을 받는다.
    let enabled: Bool
    /// 준비 기다림에도 이동 막대만 손가락을 따른다(쥔 값만 적는다 — 겨눔 · 지뢰는 막는다).
    let holdsMove: Bool
    let onMove: (Int) -> Void
    let onAim: (Int?) -> Void
    let onFire: () -> Void
    let onMine: () -> Void

    @Environment(\.colorScheme) private var scheme
    @GestureState private var moveDrag: CGSize?
    @GestureState private var aimDrag: CGSize?
    @GestureState private var minePressed = false
    @State private var aimGesture = GamesTankAimGesture()

    var body: some View {
        let palette = GamesTankPalette(scheme)
        HStack(spacing: 0) {
            stick(title: GamesTankText.moveStick, offset: moveDrag, tint: GamesTankColors.meHull, palette: palette)
                .gesture(DragGesture(minimumDistance: 0).updating($moveDrag) { value, state, _ in state = value.translation })
                .allowsHitTesting(enabled || holdsMove)
            Spacer(minLength: 8)
            mineButton(palette)
                .gesture(DragGesture(minimumDistance: 0).updating($minePressed) { _, state, _ in state = true })
                .allowsHitTesting(enabled)
            Spacer(minLength: 8)
            stick(title: GamesTankText.aimStick, offset: aimDrag, tint: GamesTankColors.shellEn, palette: palette)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($aimDrag) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        if aimGesture.releaseFires(value.translation) { onFire() }
                        aimGesture = GamesTankAimGesture()
                    })
                .allowsHitTesting(enabled)
        }
        .padding(.horizontal, 6)
        .frame(height: GamesTankControlLayout.height)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.panelStroke, lineWidth: 1))
        .onChange(of: moveDrag) { _, t in onMove(t.map(GamesTankControlLayout.moveBits) ?? 0) }
        .onChange(of: aimDrag) { old, t in
            if old == nil { aimGesture = GamesTankAimGesture() }
            guard let t else { return }
            onAim(aimGesture.drag(t))
        }
        .onChange(of: minePressed) { _, pressed in if pressed { onMine() } }
        .onDisappear { onMove(0) }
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

extension TankDuelStore {
    /// 이동 막대가 손가락을 따라 쥔 값을 받아 두는가 — 이 기기 판이 안 끝났고 끝 확정 전(준비 기다림 · 느린 연결 · 3-2-1 · 판).
    /// 키를 받는 단계(`takesKeys` — 3-2-1 · 판)보다 넓다: 준비 기다림에 막대에 올려 둔 엄지가 판이 서는 첫 장에 눌린다(12-22 검토 ④ —
    /// 전에는 흐린 막대가 누름을 안 받아 떼고 다시 대야 갔다). 누름 자체는 코어가 키를 받을 때만 들어간다(`GamesStore.syncTankDuelMoves`).
    package var holdsMoveStick: Bool {
        guard let match, !match.isFinished, !match.otherDevice, session?.final == nil else { return false }
        return true
    }
}
