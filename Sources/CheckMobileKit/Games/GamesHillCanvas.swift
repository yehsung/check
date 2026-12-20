import CheckCore
import SwiftUI

// MARK: - 아잉 언덕 드라이브 — 폰 판(캔버스 · 페달 줄)
//
// 2026-12-06 · 폰 1.0.24 후보(대표 #d_BUsrA9tavC4Q — 설계서 SPEC-v0.1 §5.3 · §6.3 추천값). 맥 잎 뷰 `MiniGameHill` 이
// 그림 · 글자 · 색의 정본이고, 여기는 그 그림을 폰 캔버스(폭 − 32 × 302/292 — 390pt 폰이면 358×370)에 놓고 아래에
// **페달 줄**(테트리스 버튼 줄 자리)을 붙인다.
//
// ── 판을 누가 돌리나 ─────────────────────────────────────────────────────────────────────────
// 엔진 · 시간 · 사건은 구동기(`GamesPlayController` 의 hill 갈래)다. 이 파일의 두 뷰는 **그리기만** 한다:
//   · `GamesHillCanvas` — 구동기의 `hill` 판 한 장 + "커피 가득!" 팝 + 시작/결과 카드. 시간을 읽지 않는다.
//   · `GamesHillPedalRow` — 누르고 있는 동안만 `setHillPedal(_, pressed: true)`. 밝힘은 **엔진의 눌림**(`gasHeld` ·
//     `brakeHeld`)을 따른다 — 정지 중 · 결과 화면에서 엔진이 무시한 누름은 밝지 않다(눌렀는데 차가 안 가면 안 밝아야 맞다).
//
// ── 플랫폼 ────────────────────────────────────────────────────────────────────────────────
// `#if os(iOS)` 가 **없다**(그림 `GamesHillDrawing` 과 같은 이유) — macOS `swift test` 가 두 뷰를 `ImageRenderer` 로 굽고
// 픽셀을 잰다(`V1024HillPhoneRenderTests`). 시뮬레이터가 잠긴 화면에서 멈춰도 그림 증거가 남는 길이다.

/// 페달 둘(폰). 맥은 키(→ · D / ← · A)라 이 열거가 없다.
package enum GamesHillPedal: String, CaseIterable, Sendable {
    case brake
    case gas
}

/// "커피 가득!" 팝 한 번 — 줍는 걸음의 사건 번호(뷰 정체성)와 걸음(0.8초 지나면 안 그린다).
package struct GamesHillCoffeePop: Equatable, Sendable {
    package let serial: Int
    package let tick: Int
    /// 뜨는 말 · 색(커피 줍기 "커피 가득!" 노랑 · 묘기 코스 한 바퀴 초록 · "더 빨리!" 흰색).
    package let text: String
    package let tint: Tint

    package enum Tint: Equatable, Sendable {
        case light
        case fuel
        case white
    }

    package init(serial: Int, tick: Int, text: String = "커피 가득!", tint: Tint = .light) {
        self.serial = serial
        self.tick = tick
        self.text = text
        self.tint = tint
    }

    /// 팝이 보이는 걸음 수(0.8초 — 설계서 §2.4 · 맥 `HillOverlay.coffeePopTicks` 와 같은 값).
    package static let ticksVisible = 96

    /// 지금 판에서 보이는가(걸음이 줍는 걸음 뒤 96 안). 새 판(걸음 0 부터)이면 구동기가 이미 비웠다.
    package func isVisible(in game: HillGame) -> Bool {
        game.tick >= tick && game.tick - tick < Self.ticksVisible
    }
}

// MARK: - 캔버스

/// 언덕 판 한 장(폰). 맥 `HillGameView.canvas` 와 같은 세 겹: 그림 → 팝 → 카드.
struct GamesHillCanvas: View {
    let game: HillGame
    let bestScore: Int
    let reduceMotion: Bool
    var coffeePop: GamesHillCoffeePop?

    /// 결과 카드의 비교 기준 — **판이 켜질 때의** 최고(맥 `bestAtStart`). 판이 끝나면 허브가 최고를 이 판 점수로 올리므로
    /// 끝난 뒤의 최고와 비교하면 "새 기록!" 이 영영 안 뜬다. nil 이면 아직 판을 안 켰다 → 지금 최고.
    @State private var bestAtStart: Int?

    /// 카드 강조색 — 차체 연보라(설계서 §4 `#C9B8FF`, 맥 `HillOverlay.tint` 와 같은 값).
    static let tint = GamesHillDrawing.body.color
    static let coffeePopText = "커피 가득!"

    var body: some View {
        let snapshot = game
        let best = bestScore
        let calm = reduceMotion
        let mascot = GamesHillMascot.image
        ZStack {
            Canvas(rendersAsynchronously: false) { context, size in
                GamesHillDrawing.draw(&context, size: size, game: snapshot, bestScore: best, reduceMotion: calm, mascot: mascot)
            }
            popLayer
            overlayCard
        }
        .onChange(of: game.isPlaying) { _, playing in
            if playing { bestAtStart = bestScore }
        }
    }

    // MARK: 팝

    @ViewBuilder
    private var popLayer: some View {
        if let coffeePop, coffeePop.isVisible(in: game) {
            GeometryReader { geo in
                let t = MiniGameProjection(container: geo.size)
                let frame = GamesHillFrame(game: game)
                // 자리는 맥과 같다: 차 위 56(논리) · 좌우 50 안쪽으로 묶음.
                GamesScorePop(text: coffeePop.text, tint: Self.popColor(coffeePop.tint), reduceMotion: reduceMotion, scale: t.scale)
                    .id(coffeePop.serial)
                    .position(t.point(min(max(frame.sx(frame.cx) + 6, 50), MiniGameCanvas.logicalWidth - 50),
                                      max(frame.sy(frame.cy) - 56, 40)))
            }
            .allowsHitTesting(false)
        }
    }

    static func popColor(_ tint: GamesHillCoffeePop.Tint) -> Color {
        switch tint {
        case .light: GamesHillDrawing.light.color
        case .fuel: GamesHillDrawing.fuel.color
        case .white: .white
        }
    }

    // MARK: 카드

    /// 시작 카드: 제목 · "오늘의 코스 · 12월 6일" · 규칙 두 줄 · "탭하거나 페달을 밟으면 출발".
    /// 결과 카드: "1,985 m" · "새 기록!" 또는 "최고 2,410 m" · "화면을 탭해서 다시"(페달은 결과에서 무시 — 엔진 `setControls`).
    @ViewBuilder
    private var overlayCard: some View {
        GeometryReader { geo in
            let scale = MiniGameProjection(container: geo.size).scale
            Group {
                switch game.phase {
                case .ready:
                    GamesOverlayCard(
                        title: MiniGameKind.hill.title,
                        subtitle: Self.courseCaption(seed: game.seed) + "\n"
                            + (HillStuntText.startLine(game.course) ?? GamesMiniGameText.howToPlay(.hill)),
                        action: GamesMiniGameText.hillStartAction,
                        icon: MiniGameKind.hill.icon,
                        tint: Self.tint, scale: scale * 0.82)
                case .result:
                    let best = bestAtStart ?? bestScore
                    GamesOverlayCard(
                        title: MiniGameKind.hill.scoreText(game.score),
                        titleIsScore: true,
                        subtitle: Self.resultSubtitle(score: game.score, best: best),
                        subtitleIsHighlighted: game.score > best,
                        action: GamesMiniGameText.againAction,
                        icon: MiniGameKind.hill.icon,
                        tint: Self.tint, scale: scale * 0.82)
                case .running, .over:
                    EmptyView()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
    }

    /// "오늘의 코스 · 12월 6일" — **판의 씨앗에서** 읽는다(씨앗 = 서울 yyyymmdd, `HillCourse.seed`). 시계를 읽으면 자정을
    /// 넘긴 화면에서 글자는 오늘인데 길은 어제 코스인 판이 생긴다 — 씨앗은 그 판이 실제로 깐 길이다(맥 `courseCaption` 과 같은 글자).
    static func courseCaption(seed: UInt64) -> String {
        let month = Int((seed / 100) % 100)
        let day = Int(seed % 100)
        return "오늘의 코스 · \(month)월 \(day)일"
    }

    /// 결과 카드 부제 — "새 기록!" 또는 "최고 2,410 m"(맥 `HillOverlay.resultSubtitle` 과 같은 글자).
    static func resultSubtitle(score: Int, best: Int) -> String {
        score > best ? "새 기록!" : "최고 " + MiniGameKind.hill.scoreText(best)
    }
}

// MARK: - 페달 줄

/// 캔버스 아래 페달 둘: [◀ 브레이크] 12 [가속 ▶]. 높이 92 · 둥근 20pt(설계서 §5.3).
///
/// - 누르고 있기: 페달마다 **따로 뷰 + `DragGesture(minimumDistance: 0)` + `@GestureState`** — 취소(전화 · 제어 센터 ·
///   다른 손가락이 시스템 제스처를 가져감)면 `@GestureState` 가 저절로 false 로 돌아가 `onChange` 가 놓음을 건넨다.
///   그래도 안 오는 출구(정지 · 장면 내림 · 화면 닫기 · 결과 진입)는 구동기가 놓는다(`setPauseState` · `endRound` · 엔진 `end`).
///   이 뷰가 사라질 때도 놓는다(`onDisappear`).
/// - 페달 안 그림은 **둥근 단추 + 겹화살표**다. 원작식 금속 페달(넓은 판 + 긴 판 + 홈 줄무늬)은 그리지 않는다(설계서 §4 · §6.5).
/// - 누르는 동안 햅틱 없음(연속 입력이라 시끄럽다). 커피 주울 때 `.light` 한 번은 화면이 건다(`coffeeSerial`).
struct GamesHillPedalRow: View {
    /// 엔진의 눌림(밝힘의 근거).
    let gasHeld: Bool
    let brakeHeld: Bool
    let onPedal: (GamesHillPedal, Bool) -> Void
    var onRelease: () -> Void = {}

    static let height: CGFloat = 92
    static let spacing: CGFloat = 12

    var body: some View {
        HStack(spacing: Self.spacing) {
            GamesHillPedalButton(pedal: .brake, isLit: brakeHeld, onChange: onPedal)
            GamesHillPedalButton(pedal: .gas, isLit: gasHeld, onChange: onPedal)
        }
        .frame(height: Self.height)
        // 페달 글자는 `accessibility1` 까지(설계서 §5.3) — 그 위는 92pt 판을 넘친다.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onDisappear { onRelease() }
    }
}

/// 페달 하나. 밝힘(초록 테두리 `#59E0A1` + 바탕 진하게)은 엔진 눌림을 따른다.
struct GamesHillPedalButton: View {
    let pedal: GamesHillPedal
    let isLit: Bool
    let onChange: (GamesHillPedal, Bool) -> Void

    @GestureState private var touching = false
    @Environment(\.colorScheme) private var colorScheme

    /// 눌림 테두리 — 근무 초록(`CheckTheme.working` = #59E0A1).
    static let litBorder = CheckTheme.working
    /// 둘레: 라이트면 흰 판, 다크면 `#2C2C2E`(설계서 §5.3).
    static let lightPanel = Color.white
    static let darkPanel = Color(.sRGB, red: 0x2C / 255.0, green: 0x2C / 255.0, blue: 0x2E / 255.0, opacity: 1)
    static let cornerRadius: CGFloat = 20

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        // 배치는 시안(`mock/phone.png` · hill-mock.html `.pedal` — 대표 #d_BUsrA9tavC4Q "시안대로")을 따른다: 두 페달 모두
        // **단추가 왼쪽**, 글자는 그 오른쪽에 왼쪽 맞춤(간격 8 · 안쪽 여백 14). 가속 단추를 바깥(오른쪽)으로 뒤집지 않는다.
        HStack(spacing: 8) {
            knob
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isLit ? litText : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(shape.fill(panel))
        .overlay(shape.strokeBorder(isLit ? Self.litBorder : idleBorder, lineWidth: isLit ? 3 : 1))
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($touching) { _, state, _ in state = true }
        )
        .onChange(of: touching) { _, pressed in onChange(pedal, pressed) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pedal == .gas ? GamesMiniGameText.hillGas : GamesMiniGameText.hillBrake)
        .accessibilityHint(GamesMiniGameText.hillPedalHint)
        .accessibilityAddTraits(isLit ? [.isButton, .isSelected] : [.isButton])
        // 보이스오버는 두 번 탭한 채 누르고 있으면 손가락이 그대로 통과한다(직접 조작) — 누르고 있기가 그 길이다.
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    private var title: String {
        pedal == .gas ? GamesMiniGameText.hillGas + " ▶" : "◀ " + GamesMiniGameText.hillBrake
    }

    private var caption: String {
        pedal == .gas ? GamesMiniGameText.hillGasCaption : GamesMiniGameText.hillBrakeCaption
    }

    /// 바탕 — 밝히면 진하게(라이트: 흰 판 위 초록 16% · 다크: #2C2C2E 위 초록 22%).
    private var panel: Color {
        let base = colorScheme == .dark ? Self.darkPanel : Self.lightPanel
        guard isLit else { return base }
        return colorScheme == .dark
            ? Color(.sRGB, red: 0.17 + (0.35 - 0.17) * 0.22, green: 0.17 + (0.88 - 0.17) * 0.22, blue: 0.18 + (0.63 - 0.18) * 0.22, opacity: 1)
            : Color(.sRGB, red: 1 - (1 - 0.35) * 0.16, green: 1 - (1 - 0.88) * 0.16, blue: 1 - (1 - 0.63) * 0.16, opacity: 1)
    }

    private var idleBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.10)
    }

    /// 밝힌 글자 — 라이트는 시안의 진한 초록 `#147A4A`(흰 판 위 대비), 다크는 근무 초록 그대로.
    private var litText: Color {
        colorScheme == .dark ? CheckTheme.working : Self.hex(0x147A4A)
    }

    /// 단추 선 · 화살표 색(시안: 라이트 눌림 `#2FA870` · 쉼 `#8E8E98`). 다크는 눌림 근무 초록 · 쉼 흰 45%.
    private var knobStroke: Color {
        switch (isLit, colorScheme == .dark) {
        case (true, true): CheckTheme.working
        case (true, false): Self.hex(0x2FA870)
        case (false, true): Color.white.opacity(0.45)
        case (false, false): Self.hex(0x8E8E98)
        }
    }

    /// 단추 안 바탕(시안: 라이트 눌림 `#D9F7E9` · 쉼 `#F2F2F7`). 다크는 눌림 근무 초록 18% · 쉼 흰 6%.
    private var knobFill: Color {
        switch (isLit, colorScheme == .dark) {
        case (true, true): CheckTheme.working.opacity(0.18)
        case (true, false): Self.hex(0xD9F7E9)
        case (false, true): Color.white.opacity(0.06)
        case (false, false): Self.hex(0xF2F2F7)
        }
    }

    private static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255, opacity: 1)
    }

    /// 둥근 단추 + 겹화살표(« · »). 금속 페달 그림이 아니다. 크기는 시안 그대로 38(원 34 · 선 2.2), 밟으면 살짝 눌린다
    /// (시안 `.pedal.on .pic` — 0.94배 · 아래로 2).
    private var knob: some View {
        Image(systemName: pedal == .gas ? "chevron.right.2" : "chevron.left.2")
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(knobStroke)
            .frame(width: 34, height: 34)
            .background(Circle().fill(knobFill))
            .overlay(Circle().strokeBorder(knobStroke, lineWidth: 2.2))
            .frame(width: 38, height: 38)
            .scaleEffect(isLit ? 0.94 : 1)
            .offset(y: isLit ? 2 : 0)
            .accessibilityHidden(true)
    }
}
