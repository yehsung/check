#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 줄다리기 판 화면(폰). 맥 `TugMatchView` 와 같은 그림(줄 · 리본 · 내 선 · 상대 선 · 두 아잉이 · '영차' 원)과 같은 스냅샷
// (`store.snapshot(at:)`)을 그린다. 맥의 스페이스 자리에 큰 [당기기] 단추 하나 — 손가락이 닿는 **순간**(손을 떼는 순간이 아니라) 누른 것으로
// 센다(박자 판정은 ±60ms 라 손을 뗄 때까지 기다리면 늘 늦다). 판 루프 · 보고 · 방송은 코어 `TugStore` 가 한다. '생존' · 다리 무대 연출 없음.
struct GamesTugMatchView: View {
    let store: GamesStore
    @State private var confirmingResign = false

    var body: some View {
        let tug = store.tug
        TimelineView(.animation) { _ in
            let shot = tug.snapshot(at: tug.uptime())
            VStack(spacing: MobileTheme.space3) {
                header(tug: tug, shot: shot)
                ZStack {
                    GamesTugField(position: shot.position)
                    if shot.screen == .playing || shot.screen == .countdown {
                        GamesTugBeatCircle(closeness: shot.beatCloseness, grade: shot.lastGrade,
                                           live: shot.screen == .playing && !shot.waitingForResult)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .padding(.top, 8)
                    }
                    overlay(tug: tug, shot: shot)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GamesTugPalette.window))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if tug.connectionTrouble {
                    Text(TugNoticeText.connectionTrouble)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                }
                Spacer(minLength: 0)
                pullButton(shot: shot)
                if shot.screen != .finished, tug.match?.isFinished == false {
                    Button(TugNoticeText.resign) {
                        if tug.match?.isPractice == true { Task { await tug.resign() } } else { confirmingResign = true }
                    }
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.space3)
        }
        .confirmationDialog(GamesTugPhoneText.resignWarning(stake: tug.match?.stake), isPresented: $confirmingResign,
                            titleVisibility: .visible) {
            Button(GamesTugPhoneText.confirmResign, role: .destructive) { Task { await tug.resign() } }
            Button(GamesTugPhoneText.keepPlaying, role: .cancel) {}
        }
    }

    private func header(tug: TugStore, shot: TugSnapshot) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(TugNoticeText.me).font(.headline)
                Text(TugNoticeText.pullCount(shot.myPower)).font(.caption).monospacedDigit().foregroundStyle(MobileTheme.label2)
            }
            Spacer()
            Text(shot.screen == .finished ? GamesTugPhoneText.clock(0) : GamesTugPhoneText.clock(shot.remainingSeconds))
                .font(.title3.weight(.bold))
                .monospacedDigit()
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(tug.match?.opponentName ?? TugNoticeText.someone).font(.headline).lineLimit(1)
                Text(TugNoticeText.pullCount(shot.opponentPower)).font(.caption).monospacedDigit().foregroundStyle(MobileTheme.label2)
            }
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
            banner(TugNoticeText.waitingReady, sub: tug.match?.otherDevice == true ? TugNoticeText.otherDevice : nil)
        case .countdown:
            let n = Int((shot.countdown ?? 0).rounded(.up))
            Text(n > 0 ? "\(n)" : TugNoticeText.go)
                .font(.system(size: 64, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(radius: 8)
                .offset(y: -36)
        case .playing:
            if shot.waitingForResult { banner(TugNoticeText.judging, sub: nil) }
        case .finished:
            GamesTugResultCard(store: store)
        case .lobby:
            EmptyView()
        }
    }

    private func banner(_ title: String, sub: String?) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.title3.weight(.bold)).foregroundStyle(.white)
            if let sub { Text(sub).font(.callout).foregroundStyle(.white.opacity(0.75)) }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.55)))
    }
}

/// 누르는 판(닿는 순간 한 번). 시스템 단추는 손을 뗄 때 불려서 박자 판정에 늦다.
struct GamesTugPullPad: View {
    let enabled: Bool
    let onPress: () -> Void
    @State private var isDown = false

    var body: some View {
        Text(GamesTugPhoneText.pullButton)
            .font(.title2.weight(.heavy))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(GamesTugPalette.button.opacity(isDown ? 0.7 : 1)))
            .scaleEffect(isDown ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.45)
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

/// 결과 카드(판 위).
struct GamesTugResultCard: View {
    let store: GamesStore

    var body: some View {
        let tug = store.tug
        let match = tug.match
        let won: Bool? = match?.outcome == .win ? true : (match?.outcome == .loss ? false : nil)
        VStack(spacing: 10) {
            Text(title(match?.outcome))
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(match?.outcome == .win ? GamesTugPalette.highlight : .white)
            if let reason = match?.endReason {
                Text(TugNoticeText.reasonText(reason, won: won)).font(.callout).foregroundStyle(.white.opacity(0.8))
            }
            if let delta = match?.rubyDelta, delta != 0 {
                Text(TugNoticeText.rubyDelta(delta)).font(.headline).monospacedDigit()
                    .foregroundStyle(delta > 0 ? GamesTugPalette.myLine : GamesTugPalette.opponentLine)
            }
            HStack(spacing: 10) {
                if match?.isPractice == true {
                    AingButton(TugNoticeText.againPractice, kind: .filled, size: .sm) { tug.startPractice() }.fixedSize()
                }
                AingButton(TugNoticeText.backToLobby, kind: .gray, size: .sm) { tug.backToLobby() }.fixedSize()
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 26).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.62)))
    }

    private func title(_ outcome: TugOutcome?) -> String {
        switch outcome {
        case .win: return TugNoticeText.won
        case .loss: return TugNoticeText.lost
        case .draw, nil: return TugNoticeText.drew
        }
    }
}

// MARK: - 그림(맥 TugPanel 의 줄 · 원 · 아잉이와 같은 모양 · 같은 색)

enum GamesTugPalette {
    static let window = Color(red: 0.12, green: 0.14, blue: 0.19)
    static let ground = Color(red: 0.23, green: 0.25, blue: 0.32)
    static let rope = Color(red: 0.85, green: 0.70, blue: 0.48)
    static let ribbon = Color(red: 1.0, green: 0.36, blue: 0.56)
    static let myLine = Color(red: 0.44, green: 0.83, blue: 0.64)
    static let opponentLine = Color(red: 1.0, green: 0.54, blue: 0.54)
    static let beat = Color(red: 0.62, green: 0.71, blue: 1.0)
    static let button = Color(red: 0.42, green: 0.55, blue: 1.0)
    static let me = Color(red: 0.73, green: 0.64, blue: 1.0)
    static let opponent = Color(red: 1.0, green: 0.79, blue: 0.47)
    static let highlight = Color(red: 1.0, green: 0.84, blue: 0.45)

    static func grade(_ grade: TugRules.Grade?) -> Color {
        switch grade {
        case .great: return myLine
        case .good: return beat
        case .ok: return highlight
        case .slip, .miss: return opponentLine
        case nil: return .white
        }
    }
}

/// 줄 · 리본 · 두 선 · 두 아잉이. 리본은 가운데에서 `position` 칸만큼 **내 쪽(왼쪽)** 으로 간다.
struct GamesTugField: View {
    let position: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let centerX = w / 2
            let figure = min(64, w * 0.16)
            let unit = (w * 0.30) / CGFloat(TugRules.line)
            let groundY = h * 0.72
            let ropeY = groundY - 30
            let ribbonX = centerX - CGFloat(position) * unit
            let lean = CGFloat(position) / CGFloat(TugRules.line)
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(GamesTugPalette.ground)
                    .frame(width: w - 8, height: 8).position(x: centerX, y: groundY)
                line(x: centerX - CGFloat(TugRules.line) * unit, color: GamesTugPalette.myLine, label: TugNoticeText.myLine, y: groundY)
                line(x: centerX + CGFloat(TugRules.line) * unit, color: GamesTugPalette.opponentLine, label: TugNoticeText.opponentLine,
                     y: groundY)
                Path { p in
                    p.move(to: CGPoint(x: figure, y: ropeY))
                    p.addQuadCurve(to: CGPoint(x: w - figure, y: ropeY), control: CGPoint(x: centerX, y: ropeY + 10))
                }
                .stroke(GamesTugPalette.rope, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                Path { p in
                    p.move(to: CGPoint(x: centerX, y: ropeY - 26))
                    p.addLine(to: CGPoint(x: centerX, y: groundY))
                }
                .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                RoundedRectangle(cornerRadius: 3).fill(GamesTugPalette.ribbon)
                    .frame(width: 14, height: 28)
                    .position(x: ribbonX, y: ropeY + 4)
                    .animation(.easeOut(duration: 0.25), value: position)
                GamesTugAingFigure(color: GamesTugPalette.me, size: figure, lean: -0.25 - max(0, lean) * 0.2)
                    .position(x: figure * 0.6, y: ropeY - 4)
                GamesTugAingFigure(color: GamesTugPalette.opponent, size: figure, lean: 0.25 + max(0, -lean) * 0.2)
                    .position(x: w - figure * 0.6, y: ropeY - 4)
            }
        }
    }

    private func line(x: CGFloat, color: Color, label: String, y: CGFloat) -> some View {
        ZStack {
            Rectangle().fill(color).frame(width: 5, height: 70).position(x: x, y: y - 26)
            Text(label).font(.caption2).foregroundStyle(color).position(x: x, y: y + 16)
        }
    }
}

/// '영차' 원 — 박자 정각에 가까울수록 커지고 밝아진다. 끝난 박자의 이름표를 가운데에 쓴다.
struct GamesTugBeatCircle: View {
    let closeness: Double
    let grade: TugRules.Grade?
    let live: Bool

    var body: some View {
        ZStack {
            Circle().stroke(GamesTugPalette.beat, lineWidth: 4).frame(width: 60, height: 60)
            Circle().fill(GamesTugPalette.beat.opacity(0.2 + 0.5 * closeness))
                .frame(width: 28 + 32 * closeness, height: 28 + 32 * closeness)
            Text(live ? (grade.map(TugNoticeText.gradeText) ?? "영차!") : "영차!")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(live ? GamesTugPalette.grade(grade) : .white)
        }
        .frame(width: 84, height: 84)
    }
}

/// 아잉이 한 마리(맥 `TugAingFigure` 와 같은 그림 — 동그란 몸 · 눈 둘 · 볼). `lean` 은 −1…1.
struct GamesTugAingFigure: View {
    let color: Color
    let size: CGFloat
    let lean: CGFloat

    var body: some View {
        ZStack {
            Ellipse().fill(color).frame(width: size * 0.9, height: size)
            HStack(spacing: size * 0.18) {
                Circle().fill(GamesTugPalette.window).frame(width: size * 0.13)
                Circle().fill(GamesTugPalette.window).frame(width: size * 0.13)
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
