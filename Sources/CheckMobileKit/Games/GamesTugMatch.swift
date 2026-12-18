#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

// 아잉 줄다리기 판 화면(폰) — 새 디자인(대표 확정 #d_GyLV4nDDYMBE ⑦ ⑧ · 시안 `yut/design-1211/web2` 줄다리기 · 세 판 두 판 #d_kH9fVK4xqz7l).
// 위에서부터: 점수 줄(나 ●○ · 세 판 중 n판 · 남은 시간 · 상대 ○○) → 위 막대(빨간 점 = 리본 자리) → 판(하늘 · '영차' 원 · 머리 위 힘 글 ·
// 끝에서 끝까지 밧줄 · 양 끝 아잉이 · 원목 마루 세 선) → 박자 점 줄 → 큰 [당기기] → 기권. 판 사이 쉼 = 판 위 '1 : 0' + 3초 세기.
// 결과 = 다른 게임과 같은 결과 덮개(`GamesResultOverlay`) + 아래 두 단추(`GamesResultActions`) — 폰 게임 틀(stage3-4 §2-4).
// 두 모드는 색만 다르다(#r_HxsSbcUerv2o). 그림은 서버에서 받은 것(`GamesYutTugArt`), 없으면 벡터.
// [당기기]는 손가락이 닿는 **순간** 센다(박자 판정 ±60ms — 손을 뗄 때까지 기다리면 늘 늦다). 판 루프 · 보고 · 방송은 코어 `TugStore`.
struct GamesTugMatchView: View {
    let store: GamesStore
    @State private var confirmingResign = false
    @State private var isFolded = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tug = store.tug
        let art = GamesYutTugArt.shared.sprites()
        TimelineView(.animation) { _ in
            let shot = tug.snapshot(at: tug.uptime())
            VStack(spacing: 0) {
                GamesTugScoreRow(shot: shot, opponentName: tug.match?.opponentName ?? TugNoticeText.someone)
                    .padding(.top, 4)
                GamesTugTopBar(position: shot.position)
                    .padding(.top, 14)
                ZStack {
                    GamesTugFieldView(shot: shot, art: art)
                    overlay(tug: tug, shot: shot)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 330)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(MobileTheme.label.opacity(0.08)))
                .padding(.top, 14)
                if shot.screen == .finished {
                    Spacer(minLength: 0)
                } else {
                    GamesTugBeatDotsRow(grades: shot.beatGrades)
                        .padding(.top, 12)
                    if tug.connectionTrouble {
                        Text(TugNoticeText.connectionTrouble)
                            .font(MobileTheme.type13)
                            .foregroundStyle(MobileTheme.label2)
                            .padding(.top, 6)
                    }
                    Spacer(minLength: 12)
                    pullButton(shot: shot)
                    Button(TugNoticeText.resign) {
                        if tug.match?.isPractice == true { Task { await tug.resign() } } else { confirmingResign = true }
                    }
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.vertical, 14)
                    .disabled(tug.match?.isFinished != false)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if tug.match?.isFinished == true {
                GamesBottomBar {
                    GamesResultActions(againTitle: tug.match?.isPractice == true ? TugNoticeText.againPractice : nil,
                                       onLobby: { tug.backToLobby() }, onAgain: { tug.startPractice() })
                }
            }
        }
        .hidesTabBar(for: .tugMatch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: TugNoticeText.title) {
                    if let match = tug.match, !match.isPractice {
                        GamesStakeLine(stake: match.stake, suffix: GomokuPhoneText.stakeGainSuffix(match.stake), gemSize: 13)
                    } else {
                        Text(TugNoticeText.practiceOpponent(tug.practiceLevel))
                    }
                }
            }
        }
        .onAppear { GamesYutTugArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo) }
        .onChange(of: tug.match?.id) { _, _ in isFolded = false }
        .sheet(isPresented: $confirmingResign) {
            AingConfirmSheet(title: GamesTugPhoneText.resignConfirm,
                             message: GamesTugPhoneText.resignWarning(stake: tug.match?.stake),
                             confirmTitle: GamesTugPhoneText.confirmResign, cancelTitle: GamesTugPhoneText.keepPlaying,
                             onConfirm: {
                                 confirmingResign = false
                                 Task { await tug.resign() }
                             },
                             onCancel: { confirmingResign = false })
        }
    }

    /// 큰 [당기기] — 닿는 순간에 센다(DragGesture minimumDistance 0 의 onChanged 첫 번). 손을 떼야 다시 센다(누르고 있기 = 한 번).
    private func pullButton(shot: TugSnapshot) -> some View {
        let live = shot.screen == .playing && !shot.waitingForResult
        return GamesTugPullPad(enabled: live) { _ = store.tug.press() }
            .accessibilityLabel(Text(GamesTugPhoneText.pullButton))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { _ = store.tug.press() }
    }

    @ViewBuilder
    private func overlay(tug: TugStore, shot: TugSnapshot) -> some View {
        switch shot.screen {
        case .waiting:
            GamesTugBanner(title: TugNoticeText.waitingReady, sub: tug.match?.otherDevice == true ? TugNoticeText.otherDevice : nil)
        case .countdown:
            GamesTugCountdown(shot: shot)
        case .playing:
            if shot.waitingForResult { GamesTugBanner(title: TugNoticeText.judging, sub: nil) }
        case .finished:
            result(tug: tug)
        case .lobby:
            EmptyView()
        }
    }

    private func result(tug: TugStore) -> some View {
        let match = tug.match
        let me = GamesMeIdentity.current(store.context)
        let tone: GamesResultTone = match?.outcome == .win ? .won : (match?.outcome == .loss ? .lost : .draw)
        let won: Bool? = match?.outcome == .win ? true : (match?.outcome == .loss ? false : nil)
        let delta = match?.rubyDelta ?? 0
        let score = (match?.rounds ?? 1) > 1
            ? TugNoticeText.roundScore(my: match?.myRoundWins ?? 0, opponent: match?.opponentRoundWins ?? 0) : nil
        return GamesResultOverlay(title: tone == .won ? TugNoticeText.won : (tone == .lost ? TugNoticeText.lost : TugNoticeText.drew),
                                  tone: tone,
                                  reason: match?.endReason.map { TugNoticeText.reasonText($0, won: won) },
                                  ruby: delta != 0 ? (delta, TugNoticeText.rubyDelta(delta)) : nil,
                                  highlight: score,
                                  isFolded: $isFolded) {
            CharacterPortrait(id: me.characterID, mood: .plain, size: GamesResultOverlayMetrics.portrait,
                              expression: tone == .lost ? .negative : .neutral)
        }
    }
}

// MARK: - 점수 줄 · 위 막대 · 박자 점

/// 나 ●○ │ 세 판 중 n판 · 0:12 │ 상대 ○○ (점 = 이긴 판).
struct GamesTugScoreRow: View {
    let shot: TugSnapshot
    let opponentName: String

    var body: some View {
        HStack(alignment: .center) {
            side(name: TugNoticeText.me, wins: shot.myRoundWins, alignment: .leading)
            Spacer()
            VStack(spacing: 2) {
                Text(TugNoticeText.roundOf(shot.roundNo, rounds: shot.rounds))
                    .font(MobileTheme.type12Regular)
                    .foregroundStyle(MobileTheme.label2)
                Text(GamesTugPhoneText.clock(shot.screen == .finished ? 0 : shot.remainingSeconds))
                    .font(.system(size: 26, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label)
            }
            Spacer()
            side(name: opponentName, wins: shot.opponentRoundWins, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func side(name: String, wins: Int, alignment: HorizontalAlignment) -> some View {
        let need = shot.rounds / 2 + 1
        return VStack(alignment: alignment, spacing: 6) {
            Text(name)
                .font(MobileTheme.type15Strong)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(1)
            if shot.rounds > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<need, id: \.self) { i in
                        Circle()
                            .strokeBorder(GamesTugPalette.dot, lineWidth: 1.5)
                            .background(Circle().fill(i < wins ? GamesTugPalette.dot : .clear))
                            .frame(width: 11, height: 11)
                    }
                }
            }
        }
        .frame(maxWidth: 120, alignment: alignment == .leading ? .leading : .trailing)
    }
}

/// 위 막대 — 양 끝 띠(내 선 너머 초록 · 상대 선 너머 빨강) · 가운데 눈금 · 빨간 점(리본 자리) · 아래 한 줄.
struct GamesTugTopBar: View {
    let position: Int

    var body: some View {
        VStack(spacing: 7) {
            GeometryReader { geo in
                let bar = GamesTugBarLayout(width: geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(GamesTugPalette.track).frame(height: 6)
                    Capsule().fill(GamesTugPalette.myZone).frame(width: bar.zoneWidth, height: 6)
                    Capsule().fill(GamesTugPalette.opponentZone).frame(width: bar.zoneWidth, height: 6)
                        .offset(x: geo.size.width - bar.zoneWidth)
                    Rectangle().fill(MobileTheme.label3).frame(width: 1.5, height: 14).offset(x: geo.size.width / 2 - 0.75)
                    Circle().fill(GamesTugPalette.ribbonDot)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                        .frame(width: 18, height: 18)
                        .offset(x: bar.dotX(position) - 9)
                        .animation(.easeOut(duration: 0.25), value: position)
                }
                .frame(height: 18)
            }
            .frame(height: 18)
            Text(TugNoticeText.ribbonHint)
                .font(MobileTheme.type12Regular)
                .foregroundStyle(MobileTheme.label2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(TugNoticeText.ribbonHint))
        .accessibilityValue(Text("\(position)"))
    }
}

/// 박자 점 12개 + '박자 맞춤 n/k'.
struct GamesTugBeatDotsRow: View {
    let grades: [TugRules.Grade]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(GamesTugBeatDots.dots(grades).enumerated()), id: \.offset) { _, dot in
                Circle()
                    .fill(color(dot))
                    .frame(width: 11, height: 11)
            }
            Spacer(minLength: 8)
            Text(TugNoticeText.beatsHit(GamesTugBeatDots.hitCount(grades), of: grades.count))
                .font(MobileTheme.type12Regular)
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(TugNoticeText.beatsHit(GamesTugBeatDots.hitCount(grades), of: grades.count)))
    }

    private func color(_ dot: GamesTugBeatDots.Dot) -> Color {
        switch dot {
        case .hit: return GamesTugPalette.dot
        case .missed: return GamesTugPalette.dotMissed
        case .upcoming: return GamesTugPalette.dotUpcoming
        }
    }
}

// MARK: - 판

/// 하늘 · '영차' 원 · 머리 위 힘 글 · 밧줄 · 리본 · 양 끝 아잉이 · 원목 마루 세 선.
struct GamesTugFieldView: View {
    let shot: TugSnapshot
    let art: GamesYutTugSprites

    var body: some View {
        GeometryReader { geo in
            let layout = GamesTugLayout(width: geo.size.width, height: geo.size.height)
            let position = shot.position
            ZStack(alignment: .topLeading) {
                GamesTugPalette.sky
                floor(layout)
                if shot.screen == .playing || (shot.screen == .countdown && !shot.isRoundBreak) {
                    GamesTugBeatCircle(closeness: shot.beatCloseness, grade: shot.lastGrade,
                                       live: shot.screen == .playing && !shot.waitingForResult)
                        .position(x: layout.centerX, y: layout.height * 0.17)
                }
                if shot.screen == .playing {
                    Group {
                        powerLabel(shot.myLastLabel, grade: shot.lastGrade)
                            .position(x: max(36, layout.myFigureX(position)), y: layout.labelY)
                        powerLabel(shot.opponentLastLabel, grade: shot.opponentLastGrade)
                            .position(x: min(layout.width - 36, layout.opponentFigureX(position)), y: layout.labelY)
                    }
                    .animation(.easeOut(duration: 0.25), value: position)
                }
                Group {
                    rope(layout)
                    ribbon(layout, position: position)
                    figure(art[.tugMe], vector: GamesTugPalette.me, size: layout.figure, lean: -1)
                        .position(x: layout.myFigureX(position), y: layout.ropeY - layout.figure * 0.05)
                    figure(art[.tugBot], vector: GamesTugPalette.opponent, size: layout.figure, lean: 1)
                        .position(x: layout.opponentFigureX(position), y: layout.ropeY - layout.figure * 0.05)
                }
                .animation(.easeOut(duration: 0.25), value: position)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(TugNoticeText.ribbonHint))
    }

    private func floor(_ layout: GamesTugLayout) -> some View {
        let height = layout.height - layout.floorTop
        return ZStack(alignment: .top) {
            if let wood = art[.tugFloor] {
                wood.image.resizable().aspectRatio(contentMode: .fill)
                    .frame(width: layout.width, height: height).clipped()
            } else {
                LinearGradient(colors: [GamesTugPalette.woodTop, GamesTugPalette.woodBottom], startPoint: .top, endPoint: .bottom)
            }
            floorLine(x: layout.myLineX, color: GamesTugPalette.myZone, label: TugNoticeText.myLine, height: height)
            floorLine(x: layout.centerX, color: .white.opacity(0.85), label: TugNoticeText.center, height: height)
            floorLine(x: layout.opponentLineX, color: GamesTugPalette.opponentLine, label: TugNoticeText.opponentLine, height: height)
        }
        .frame(width: layout.width, height: height)
        .offset(y: layout.floorTop)
    }

    private func floorLine(x: CGFloat, color: Color, label: String, height: CGFloat) -> some View {
        VStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 3, height: height * 0.62)
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
        }
        .padding(.top, height * 0.08)
        .position(x: x, y: height * 0.5)
    }

    private func rope(_ layout: GamesTugLayout) -> some View {
        let extra = CGFloat(TugRules.line) * layout.unit
        let width = layout.width + extra * 2
        return Group {
            if let rope = art[.tugRope] {
                let h: CGFloat = 12
                rope.image.resizable(resizingMode: .tile)
                    .frame(width: width, height: h)
                    .scaleEffect(x: 1, y: h / max(1, rope.size.height) * rope.size.height / h)
            } else {
                Capsule().fill(GamesTugPalette.rope).frame(width: width, height: 8)
                    .overlay(Capsule().strokeBorder(GamesTugPalette.ropeEdge, lineWidth: 1))
            }
        }
        .position(x: layout.centerX - layout.shift(shot.position), y: layout.ropeY)
    }

    private func ribbon(_ layout: GamesTugLayout, position: Int) -> some View {
        Group {
            if let ribbon = art[.tugRibbon] {
                ribbon.image.resizable().aspectRatio(contentMode: .fit).frame(width: 34, height: 34)
            } else {
                Image(systemName: "bowtie.fill").font(.system(size: 26)).foregroundStyle(GamesTugPalette.ribbonDot)
            }
        }
        .position(x: layout.ribbonX(position), y: layout.ropeY + 10)
    }

    @ViewBuilder
    private func figure(_ sprite: GamesYutTugSprite?, vector: Color, size: CGFloat, lean: CGFloat) -> some View {
        if let sprite {
            sprite.image.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            GamesTugAingFigure(color: vector, size: size * 0.8, lean: lean * 0.3)
        }
    }

    @ViewBuilder
    private func powerLabel(_ text: String?, grade: TugRules.Grade?) -> some View {
        if let text {
            Text(text)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(GamesTugPalette.grade(grade))
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        }
    }
}

/// 카운트다운 · 판 사이 쉼 — 쉼이면 '1 : 0' + '이번 판은 이겼어요' 위에 남은 초.
struct GamesTugCountdown: View {
    let shot: TugSnapshot

    var body: some View {
        let n = Int((shot.countdown ?? 0).rounded(.up))
        VStack(spacing: 6) {
            if shot.isRoundBreak {
                Text(TugNoticeText.roundScore(my: shot.myRoundWins, opponent: shot.opponentRoundWins))
                    .font(.system(size: 38, weight: .heavy))
                    .monospacedDigit()
                Text(TugNoticeText.roundBreakLine(shot.lastRoundOutcome))
                    .font(MobileTheme.type15Strong)
                Text(TugNoticeText.roundLabel(shot.roundNo) + " · \(min(n, TugRules.countdownMs / 1000))")
                    .font(MobileTheme.type13)
                    .monospacedDigit()
                    .opacity(n <= TugRules.countdownMs / 1000 ? 1 : 0)
            } else {
                Text(n > 0 ? "\(n)" : TugNoticeText.go)
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.55)))
        .offset(y: -68)
    }
}

struct GamesTugBanner: View {
    let title: String
    let sub: String?

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(MobileTheme.type17Bold).foregroundStyle(.white)
            if let sub { Text(sub).font(MobileTheme.type13).foregroundStyle(.white.opacity(0.75)) }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.55)))
        .offset(y: -68)
    }
}

/// 누르는 판(닿는 순간 한 번). 시스템 단추는 손을 뗄 때 불려서 박자 판정에 늦다.
struct GamesTugPullPad: View {
    let enabled: Bool
    let onPress: () -> Void
    @State private var isDown = false

    var body: some View {
        Text(GamesTugPhoneText.pullButton)
            .font(.system(size: 24, weight: .heavy))
            .foregroundStyle(GamesTugPalette.buttonInk)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(GamesTugPalette.button.opacity(isDown ? 0.82 : 1)))
            .shadow(color: GamesTugPalette.button.opacity(0.35), radius: isDown ? 6 : 14, y: isDown ? 2 : 8)
            .scaleEffect(isDown ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !isDown else { return }
                    isDown = true
                    if enabled { onPress() }
                }
                .onEnded { _ in isDown = false })
    }
}

// MARK: - 색(두 모드 — 구성은 같고 색만 다르다)

enum GamesTugPalette {
    private static func pair(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }

    static let sky = pair(0xEDE8FA, 0x2C2B48)
    static let track = pair(0xDCD7EA, 0x3A3C49)
    static let myZone = pair(0x8FDDBF, 0x5CC79E)
    static let opponentZone = pair(0xF2A6AC, 0xB9676B)
    static let opponentLine = pair(0xF07C84, 0xE0767E)
    static let ribbonDot = pair(0xE5383F, 0xE5383F)
    static let dot = pair(0xA996F5, 0xB7A6FF)
    static let dotMissed = pair(0xC9C2DD, 0x5A5870)
    static let dotUpcoming = pair(0xE2DDF0, 0x34343F)
    static let button = pair(0xC6B6FF, 0xC3B2FF)
    static let buttonInk = pair(0x2A2244, 0x221C38)
    static let woodTop = pair(0xA9784B, 0x8A5F3A)
    static let woodBottom = pair(0x7E5533, 0x60412A)
    static let rope = pair(0xD2A86E, 0xC79C63)
    static let ropeEdge = pair(0x8A6436, 0x7A5630)
    static let me = Color(red: 0.73, green: 0.64, blue: 1.0)
    static let opponent = Color(red: 1.0, green: 0.72, blue: 0.47)
    static let beat = pair(0xA996F5, 0xB7A6FF)
    static let beatFill = pair(0xD9CFFF, 0x47406E)

    static func grade(_ grade: TugRules.Grade?) -> Color {
        switch grade {
        case .great: return pair(0x2FA97A, 0x6BD6A8)
        case .good, .ok: return pair(0xE07A3E, 0xF0A15E)
        case .slip, .miss: return pair(0xD9555D, 0xF08088)
        case nil: return MobileTheme.label
        }
    }
}

/// '영차' 원 — 박자 정각에 가까울수록 차오른다. 끝난 박자의 이름표를 가운데에 쓴다.
struct GamesTugBeatCircle: View {
    let closeness: Double
    let grade: TugRules.Grade?
    let live: Bool

    var body: some View {
        ZStack {
            Circle().fill(GamesTugPalette.beatFill.opacity(0.55 + 0.45 * closeness))
            Circle().strokeBorder(GamesTugPalette.beat, lineWidth: 2.5)
            Text(live ? (grade.map(TugNoticeText.gradeText) ?? "영차!") : "영차!")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(live ? GamesTugPalette.grade(grade) : MobileTheme.label)
        }
        .frame(width: 62 + 8 * closeness, height: 62 + 8 * closeness)
    }
}

/// 아잉이 한 마리(그림이 없을 때 — 맥 `TugAingFigure` 와 같은 모양). `lean` 은 −1…1.
struct GamesTugAingFigure: View {
    let color: Color
    let size: CGFloat
    let lean: CGFloat

    var body: some View {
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
        .rotationEffect(.degrees(Double(lean) * 18))
    }
}
#endif
