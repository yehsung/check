import CheckCore
import CheckMobileShared
import SwiftUI

// MARK: - 아잉 언덕 드라이브 1:1 — 폰 판 무대(유령 경주 · 대표 #d_BUsrA9tavC4Q · 계약 §7)
//
// 맥 `Sources/check/HillDuelPanel.swift`(0e7a0174 · bb540cd4 검토 고침)의 판 그림 · 진행 막대 · 글자 겹 · 결과 카드를 폰에 옮긴 것이다.
// 판 그림은 혼자 판 그림(`GamesHillDrawing` — 맥 `HillDrawing` 을 옮긴 것)의 조각을 그대로 쓰고 결승 깃발 · 상대 유령만 더한다
// (맥 `HillDuelDrawing` 과 같은 순서 · 같은 수치: 하늘 → 땅 → 표지 → 커피 → 결승 → **유령**(내 차 뒤) → 내 차 → 위 화면).
//
// ── 폰이 맥과 다른 곳 ─────────────────────────────────────────────────────────────────────
//  · 배치: 맥은 판 그림 오른쪽에 상대 카드 열(210pt)이 선다. 폰은 폭이 없어 **위 진행 카드(두 줄 막대)** → 판 그림(폭 − 32 × 302/292) →
//    넘어진 횟수 한 줄 → 페달 줄(혼자 판 것 그대로)로 세운다. 상대 이름 · 상태는 진행 카드와 한 줄에 싣는다.
//  · 진행 카드 · 판 무대 · 결과 카드는 **두 모드 모두 어두운 판**이다(판 하늘이 해질녘 · 밤이라 — 맥 창과 같은 판). 판 밖 글자(넘어진 횟수 ·
//    경고)만 화면 모드 색(`MobileThemePalette`)을 따른다.
//  · 얼굴 규칙(12-06): 판 무대(진행 막대 점 · 유령 · 결과)는 **캐릭터**, 로비 · 신청 줄은 **사진**(사진은 호출부가 `PersonAvatar` 로 넣는다).
//
// ── 플랫폼 ────────────────────────────────────────────────────────────────────────────────
// `#if os(iOS)` 가 **없다**(혼자 판 그림과 같은 까닭) — macOS `swift test` 가 이 뷰들을 `ImageRenderer` 로 굽고 픽셀을 잰다
// (`V1024HillDuelRenderTests`). 스토어 · 라우터 · 폰 부품(`MobileTheme` · `AingButton`)을 읽지 않는다 — 값만 받는다.
// ⚠️ 반복 애니메이션 · 흐림 필터 · 층 그리기 금지(맥과 같은 규약). 흐리게는 불투명도로만.

// MARK: - 색

package enum GamesHillDuelPalette {
    /// 상대 유령(계약 §7 `#FFC978`, 불투명도 0.38 · 1초 넘게 안 오면 0.2).
    static let ghost = GamesHillRGB(hex: 0xFFC978)
    package static let ghostOpacity: Double = 0.38
    package static let ghostStaleOpacity: Double = 0.2
    /// 내 막대 · 내 점(맥 `myBar`).
    static let myBar = GamesHillRGB(hex: 0x54ABFF)
    static let running = GamesHillRGB(hex: 0x5EE0A0)
    static let warning = GamesHillRGB(hex: 0xFF7375)
    /// 어두운 판(진행 카드 · 결과 카드 · 글자 겹 받침) — 맥 창 바탕과 같은 값.
    static let board = Color(.sRGB, red: 0.118, green: 0.125, blue: 0.161, opacity: 1)
    static let boardCard = Color(.sRGB, red: 0.09, green: 0.10, blue: 0.13, opacity: 1)
    static let boardLine = Color.white.opacity(0.10)
    static let boardSecondary = Color.white.opacity(0.62)
    /// 판돈 칩 글자(루비 보라 — 맥 판 머리 칩의 마름모와 같은 색). 진행 카드는 두 모드 모두 어두운 판이라 한 색이다.
    static let stakeChip = Color(.sRGB, red: 0.86, green: 0.47, blue: 1, opacity: 1)

    /// 유령 불투명도(1초 넘게 프레임이 없으면 흐리게 — 계약 §7).
    package static func ghostAlpha(stale: Bool) -> Double { stale ? ghostStaleOpacity : ghostOpacity }

    /// 폰 색 토큰(라이트 · 다크 한 쌍)을 지금 화면 모드의 색으로. 판 밖 글자 · 신청 카드가 쓴다(`MobileTheme` 은 iOS 층이라 못 읽는다).
    static func color(_ pair: MobileThemePalette.Pair, _ scheme: ColorScheme) -> Color {
        let rgb = scheme == .dark ? pair.dark : pair.light
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: rgb.alpha)
    }
}

// MARK: - 판 그림

/// 1:1 판 그림(맥 `HillDuelDrawing` 을 옮긴 것). 혼자 판 그림의 조각 + 결승 깃발 + 상대 유령.
/// 큰 거리 숫자(12-07 결정 · 맥 4392df11 · 안드로이드 ece57fd4 와 같은 뜻): `shownDistance` = 진행 카드 · 결과 카드와 같은 '내 거리'
/// (한 장의 `myDistance` — 서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종). 판 중 앱을 다시 켜면 새 엔진은 출발선부터라
/// 엔진 거리(16 m)가 진행 막대(38 m)보다 작게 찍혔다.
enum GamesHillDuelDrawing {
    static let finishPoleHeight: CGFloat = 2.6

    static func draw(_ context: inout GraphicsContext, size: CGSize, game: HillGame, goal: Int, ghost: HillDuelGhost.Pose?,
                     ghostName: String, ghostStale: Bool, ghostStatus: HillGame.DuelStatus? = nil, mascot: Image?,
                     shownDistance: Int) {
        let palette = GamesHillPalette.forDistance(Double(game.score))
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.skyTop.color))
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        var c = context
        c.translateBy(x: t.origin.x, y: t.origin.y)
        c.scaleBy(x: t.scale, y: t.scale)

        let frame = GamesHillFrame(game: game)
        GamesHillDrawing.drawSky(&c, palette: palette, frame: frame)
        GamesHillDrawing.drawGround(&c, palette: palette, frame: frame, game: game)
        GamesHillDrawing.drawMarkers(&c, frame: frame, game: game, bestScore: 0)
        GamesHillDrawing.drawCoffeeCups(&c, frame: frame, game: game)
        drawFinish(&c, frame: frame, game: game, goal: goal)
        if let ghost {
            drawGhost(&c, frame: frame, pose: ghost, name: ghostName, stale: ghostStale, status: ghostStatus, mascot: mascot)
        }
        GamesHillDrawing.drawCar(&c, frame: frame, game: game, mascot: mascot)
        GamesHillDrawing.drawHUD(&c, palette: palette, game: game, reduceMotion: true, meters: shownDistance)
    }

    /// 결승(출발 + 결승 m) — 체크 깃발 기둥. 혼자 판의 큰 거리 깃발(높이 46)이 같은 자리에 서므로 그 위로 올린다(맥 12-06 렌더 고침과 같다).
    static func drawFinish(_ c: inout GraphicsContext, frame: GamesHillFrame, game: HillGame, goal: Int) {
        let rawX = game.car.originX + Int64(goal) * HillFixed.one
        let x = CGFloat(Double(rawX) / GamesHillFrame.q)
        let sx = frame.sx(x)
        guard sx > -40, sx < GamesHillDrawing.logicalWidth + 40 else { return }
        let ground = CGFloat(Double(game.terrain.ground(at: rawX)) / GamesHillFrame.q)
        let ppm = frame.ppm
        let base = frame.point(x, ground)
        let cell = max(2, 0.22 * ppm)
        let lift = max(finishPoleHeight * ppm, 46 + 3 * cell + 4)
        let top = CGPoint(x: base.x, y: base.y - lift)
        var pole = Path()
        pole.move(to: base)
        pole.addLine(to: top)
        c.stroke(pole, with: .color(.white), style: StrokeStyle(lineWidth: max(1.2, 0.08 * ppm), lineCap: .round))
        for row in 0..<3 {
            for col in 0..<5 {
                let light = (row + col) % 2 == 0
                c.fill(Path(CGRect(x: top.x + CGFloat(col) * cell, y: top.y + CGFloat(row) * cell, width: cell, height: cell)),
                       with: .color(light ? .white : Color(.sRGB, red: 0.13, green: 0.14, blue: 0.18, opacity: 1)))
            }
        }
    }

    /// 상대 유령(`#FFC978` · 0.38, 1초 넘게 안 오면 0.2). 바퀴는 서스펜션 없이 고정 자리. 이름표는 차 위 · 판 안에 온전히.
    /// 상대 판이 끝났으면(결승 · 커피 끝) 이름표 오른쪽에 그 칩(`HillDuelNoticeText.ghostChip` — 유령 색 바탕 · 어두운 글자 · 맥과 같다).
    static func drawGhost(_ c: inout GraphicsContext, frame: GamesHillFrame, pose: HillDuelGhost.Pose, name: String, stale: Bool,
                          status: HillGame.DuelStatus? = nil, mascot: Image?) {
        let ppm = frame.ppm
        let x = CGFloat(pose.x)
        let y = CGFloat(pose.y)
        let sx = frame.sx(x)
        guard sx > -60, sx < GamesHillDrawing.logicalWidth + 60 else { return }
        let tint = GamesHillDuelPalette.ghost
        var g = c
        g.opacity = GamesHillDuelPalette.ghostAlpha(stale: stale)
        var b = g
        b.translateBy(x: sx, y: frame.sy(y))
        b.rotate(by: .radians(-pose.angle))
        b.scaleBy(x: ppm, y: -ppm)
        let q = GamesHillFrame.q
        let wheelY = CGFloat(Double(HillCar.wheelRadius + HillCar.startWheelGap - HillCar.startBodyLift) / q)
        let r = GamesHillDrawing.wheelRadius
        for wx in [CGFloat(Double(HillCar.rearAnchorX) / q), CGFloat(Double(HillCar.frontAnchorX) / q)] {
            var axle = Path()
            axle.move(to: CGPoint(x: wx, y: GamesHillDrawing.anchorY))
            axle.addLine(to: CGPoint(x: wx, y: wheelY))
            b.stroke(axle, with: .color(tint.color(1)), lineWidth: 0.09)
            let disc = Path(ellipseIn: CGRect(x: wx - r, y: wheelY - r, width: r * 2, height: r * 2))
            b.fill(disc, with: .color(tint.color(0.35)))
            b.stroke(disc, with: .color(tint.color(1)), lineWidth: 0.07)
            b.fill(Path(ellipseIn: CGRect(x: wx - r * 0.3, y: wheelY - r * 0.3, width: r * 0.6, height: r * 0.6)),
                   with: .color(tint.color(1)))
        }
        if let mascot {
            var a = b
            a.scaleBy(x: 1, y: -1)
            let box = GamesHillDrawing.mascotBox
            a.draw(mascot, in: CGRect(x: box.minX, y: -box.maxY, width: box.width, height: box.height))
        }
        b.fill(GamesHillDrawing.bodyOutline, with: .color(tint.color(0.85)))
        b.stroke(GamesHillDrawing.bodyOutline, with: .color(tint.color(1)), style: StrokeStyle(lineWidth: 0.07, lineJoin: .round))

        // 이름표(유령보다 진하게 — 누구인지는 흐려도 읽혀야 한다). 판 가장자리에 걸려도 판 안에 온전히 선다.
        let label = c.resolve(Text(name).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(tint.color(1)))
        let w = label.measure(in: CGSize(width: 120, height: 20)).width + 14
        let ink = Color(.sRGB, red: 0.07, green: 0.08, blue: 0.11, opacity: 1)
        let chip = HillDuelNoticeText.ghostChip(status).map {
            c.resolve(Text($0).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(ink))
        }
        let chipWidth = chip.map { $0.measure(in: CGSize(width: 120, height: 20)).width + 12 } ?? 0
        let gap: CGFloat = chip == nil ? 0 : 4
        let group = w + gap + chipWidth
        // 이름표(+ 칩) 묶음이 판 안에 온전히 선다.
        let groupX = min(max(sx, group / 2 + 4), GamesHillDrawing.logicalWidth - group / 2 - 4)
        let center = CGPoint(x: groupX - group / 2 + w / 2, y: frame.sy(y) - 1.85 * ppm)
        var tag = c
        tag.opacity = stale ? 0.45 : 0.95
        let pill = Path(roundedRect: CGRect(x: center.x - w / 2, y: center.y - 8, width: w, height: 16), cornerRadius: 8)
        tag.fill(pill, with: .color(ink.opacity(0.75)))
        tag.stroke(pill, with: .color(tint.color(1)), lineWidth: 1)
        tag.draw(label, at: center, anchor: .center)
        if let chip {
            let chipCenter = CGPoint(x: groupX + group / 2 - chipWidth / 2, y: center.y)
            tag.fill(Path(roundedRect: CGRect(x: chipCenter.x - chipWidth / 2, y: chipCenter.y - 8, width: chipWidth, height: 16),
                          cornerRadius: 8), with: .color(tint.color(1)))
            tag.draw(chip, at: chipCenter, anchor: .center)
        }
    }
}

// MARK: - 글자 겹(3-2-1 · 준비 · 넘어짐 · 판정 · 연결)

/// 판 그림 위 글자 겹 하나 — 화면 한 장(`HillDuelSnapshot`)에서 고른다(맥 `HillDuelStage.overlay` 와 같은 규칙). 순수 값이라 시험이 직접 잰다.
package enum GamesHillDuelOverlay: Equatable, Sendable {
    package enum Tone: Equatable, Sendable { case ghost, plain, warning }
    package struct Pill: Equatable, Sendable {
        package var title: String
        package var subtitle: String?
        package var tone: Tone
    }

    case none
    /// 준비 기다림(상대가 화면을 열기 전 · 다른 기기 판).
    case waiting(title: String, subtitle: String?)
    /// 3-2-1 · 출발!
    case countdown(String)
    /// 달리는 중 아래 알약(넘어짐 3초 · 판정 기다림 · 연결 확인 중).
    case pills([Pill])

    package static func resolve(shot: HillDuelSnapshot, otherDevice: Bool, connectionTrouble: Bool) -> GamesHillDuelOverlay {
        switch shot.screen {
        case .waiting:
            // 다른 기기 판은 이 기기에 엔진이 없어 판 내내 이 겹이다 — '곧 출발해요'를 붙이면 이미 달리는 판에도 거짓말이 된다
            // (제목 · 부제는 코어 한 곳 — 맥 판 그림과 같은 글 · 12-07 결정 H2).
            return .waiting(title: HillDuelNoticeText.waitingTitle(otherDevice: otherDevice),
                            subtitle: HillDuelNoticeText.waitingSubtitle(otherDevice: otherDevice))
        case .countdown:
            let n = Int((shot.countdown ?? 0).rounded(.up))
            return .countdown(n > 0 ? "\(n)" : HillDuelNoticeText.go)
        case .playing:
            var pills: [Pill] = []
            if let seconds = shot.respawnSeconds {
                pills.append(Pill(title: HillDuelNoticeText.respawnIn(seconds), subtitle: HillDuelNoticeText.crashPause, tone: .ghost))
            } else if shot.waitingForResult {
                pills.append(Pill(title: waitingLine(shot), subtitle: HillDuelNoticeText.judging, tone: .plain))
            }
            // 유령이 1초 넘게 멎었거나(방송 끊김) 보고가 연달아 실패했다 — '연결 확인 중'(유령은 흐리게 그린다).
            if (shot.hasGhost && shot.ghostStale && !shot.waitingForResult) || connectionTrouble {
                pills.append(Pill(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning))
            }
            return pills.isEmpty ? .none : .pills(pills)
        case .finished, .lobby:
            return .none
        }
    }

    /// 판정 기다림 알약의 큰 줄 — 코어 한 곳(`HillDuelNoticeText.endLine(_:)` — 맥 판 그림과 같은 글). 다시 켠 자리에서 멈춘 판
    /// (`stoppedByRelaunch`)이면 커피 글 대신 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(12-07 결정 G2), 3분이 지나 판정을 기다리는 사이
    /// 다시 켠 앱(`relaunchedAfterTimeUp`)이면 3분 끝 글(12-07 결정 H4).
    static func waitingLine(_ shot: HillDuelSnapshot) -> String { HillDuelNoticeText.endLine(shot) }
}

// MARK: - 판 무대(그림 + 글자 겹)

/// 판 그림 칸. 그리기만 한다 — 엔진 · 유령 · 한 장은 호출부가 같은 시각으로 읽어 넘긴다(화면은 TimelineView · 시험은 고정 시각).
struct GamesHillDuelStage: View {
    /// 3-2-1 숫자 · 기다림 카드의 높이(판 그림 높이의 비율). 출발선의 차는 그림 높이의 절반 아래에 선다.
    static let overlayRise: CGFloat = 0.30

    let game: HillGame
    let shot: HillDuelSnapshot
    let ghost: HillDuelGhost.Pose?
    let opponentName: String
    let overlay: GamesHillDuelOverlay

    var body: some View {
        let snapshot = game
        let goal = shot.goal
        let pose = ghost
        let name = opponentName
        let stale = shot.ghostStale
        let status = shot.opponentStatus
        let shown = shot.myDistance
        let mascot = GamesHillMascot.image
        ZStack {
            Canvas(rendersAsynchronously: false) { context, size in
                // 큰 거리 숫자 = 진행 카드 · 결과 카드와 같은 내 거리(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종 — 12-07 결정).
                GamesHillDuelDrawing.draw(&context, size: size, game: snapshot, goal: goal, ghost: pose, ghostName: name,
                                          ghostStale: stale, ghostStatus: status, mascot: mascot, shownDistance: shown)
            }
            overlayLayer
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GamesHillDuelPalette.boardLine, lineWidth: 1))
        // 판 안 글자는 판 배율을 따른다(혼자 판 캔버스와 같은 상한).
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    @ViewBuilder
    private var overlayLayer: some View {
        switch overlay {
        case .none:
            EmptyView()
        case .waiting(let title, let subtitle):
            // 3-2-1 숫자와 같은 높이(위 30%)에 세운다 — 가운데면 출발선의 차와 아잉이 얼굴을 덮는다(폰 렌더 02 · 12-07).
            GeometryReader { geo in
                VStack(spacing: 6) {
                    Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    if let subtitle {
                        Text(subtitle).font(.callout).foregroundStyle(GamesHillDuelPalette.boardSecondary)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.58)))
                .padding(.horizontal, 16)
                .position(x: geo.size.width / 2, y: geo.size.height * Self.overlayRise)
            }
        case .countdown(let text):
            // 출발선의 차 위로 올린다(가운데면 숫자가 아잉이 얼굴을 덮는다 — 맥 12-06 렌더 03 과 같은 고침).
            GeometryReader { geo in
                Text(text)
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 6)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .position(x: geo.size.width / 2, y: geo.size.height * Self.overlayRise)
            }
        case .pills(let pills):
            VStack(spacing: 8) {
                Spacer()
                ForEach(Array(pills.enumerated()), id: \.offset) { _, pill in
                    VStack(spacing: 2) {
                        Text(pill.title).font(.system(size: 13, weight: .heavy)).foregroundStyle(color(pill.tone))
                        if let sub = pill.subtitle {
                            Text(sub).font(.system(size: 10.5)).foregroundStyle(Color.white.opacity(0.8))
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                }
            }
            .padding(.bottom, 14)
        }
    }

    private func color(_ tone: GamesHillDuelOverlay.Tone) -> Color {
        switch tone {
        case .ghost: GamesHillDuelPalette.ghost.color(1)
        case .plain: .white
        case .warning: GamesHillDuelPalette.warning.color(1)
        }
    }
}

// MARK: - 위 진행 카드

/// 판 위 진행 카드 — 남은 시간 · (판돈 칩) · 차이 칩 한 줄 + 0~결승 막대 두 줄(나 · 상대, 점은 캐릭터 얼굴) + 체크 깃발 + 거리 둘.
/// 판돈 칩은 판 화면의 머리 자리(맥은 창 머리 오른쪽 칩 — '판돈 5 · 이기면 +5'). 판돈 0 이면 없다.
/// 자리가 모자라면 판돈 칩 글자만 조금 준다 — 시계 · 차이 칩은 제 폭을 지킨다(SE 폭 · 판돈 10 · '999 m 뒤'에서도 안 잘린다).
struct GamesHillDuelProgressCard: View {
    let shot: HillDuelSnapshot
    let opponentName: String
    let myCharacter: String?
    let opponentCharacter: String?
    var stake: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(GamesHillDuelText.remainingCaption)
                    .font(.system(size: 11))
                    .foregroundStyle(GamesHillDuelPalette.boardSecondary)
                Text(GamesHillDuelText.clock(shot.remainingSeconds, finished: shot.screen == .finished))
                    .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .fixedSize()
                Spacer(minLength: 6)
                if let chip = GamesHillDuelText.stakeChip(stake) {
                    Text(chip)
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(GamesHillDuelPalette.stakeChip)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 9).frame(height: 20)
                        .background(Capsule().fill(GamesHillDuelPalette.stakeChip.opacity(0.14)))
                }
                Text(HillDuelNoticeText.gap(shot.gap))
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(GamesHillDuelPalette.ghost.color(1))
                    .padding(.horizontal, 9).frame(height: 20)
                    .background(Capsule().fill(GamesHillDuelPalette.ghost.color(0.14)))
                    .lineLimit(1)
                    .fixedSize()
            }
            row(name: HillDuelNoticeText.me, meters: shot.myDistance, color: GamesHillDuelPalette.myBar.color(1),
                face: myCharacter)
            row(name: opponentName, meters: shot.opponentDistance, color: GamesHillDuelPalette.ghost.color(1),
                face: opponentCharacter)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GamesHillDuelPalette.board)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GamesHillDuelPalette.boardLine, lineWidth: 1)))
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
    }

    static func fraction(_ meters: Int, goal: Int) -> CGFloat {
        CGFloat(min(max(meters, 0), goal)) / CGFloat(max(goal, 1))
    }

    private func row(name: String, meters: Int, color: Color, face: String?) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(width: 48, alignment: .leading)
            GeometryReader { geo in
                let width = max(0, geo.size.width - 14)
                let f = Self.fraction(meters, goal: shot.goal)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08)).frame(width: width, height: 6)
                    Capsule().fill(color).frame(width: max(6, width * f), height: 6)
                    GamesHillDuelCharacterFace(characterID: face, size: 18, ring: color)
                        .offset(x: max(0, width * f - 9))
                    GamesHillDuelFinishFlag()
                        .frame(width: 8, height: 18)
                        .offset(x: width + 4)
                }
                .frame(width: geo.size.width, height: 18, alignment: .leading)
            }
            .frame(height: 18)
            Text(HillDuelNoticeText.meters(meters))
                .font(.system(size: 11, weight: .heavy).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .frame(width: 58, alignment: .trailing)
        }
    }
}

/// 결승 체크 깃발(세로 띠).
struct GamesHillDuelFinishFlag: View {
    var body: some View {
        Canvas { c, size in
            let cell = size.width / 2
            let rows = Int(size.height / cell)
            for row in 0..<rows {
                for col in 0..<2 where (row + col) % 2 == 0 {
                    c.fill(Path(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell)), with: .color(.white))
                }
            }
            c.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.6)), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}

/// 판 무대의 얼굴 = **캐릭터**(얼굴 규칙 12-06 — 사진이 아니다). 모르는 id · 빈 값이면 아잉이(`AingCharacterArt.resolvedID`).
struct GamesHillDuelCharacterFace: View {
    let characterID: String?
    let size: CGFloat
    let ring: Color

    var body: some View {
        ZStack {
            Circle().fill(ring.opacity(0.25))
            if let image = AingCharacterArt.portraitImage(id: AingCharacterArt.resolvedID(characterID), expression: .neutral) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit().padding(size * 0.08)
            }
            Circle().stroke(ring, lineWidth: max(1, size * 0.07))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 결과 카드

/// 결과 카드(판 무대 위 · 어두운 판). 제목 · 끝난 까닭 · 두 거리 · 루비 · [로비로].
/// `density` — 판 그림이 줄면(작은 폰 · 큰 글자 · 끝난 판 밑 받은 신청) 결과 겹(`GamesHillDuelResultLayer`)이 판 그림 안에 맞는 것을 고른다:
/// 다(`full`) → 까닭을 작게 두 줄까지(`compact`) → 까닭 없이 촘촘히(`tight`). 제목 · 두 거리 · 루비 · [로비로]는 늘 있다.
struct GamesHillDuelResultCard: View {
    enum Density: CaseIterable { case full, compact, tight }

    let outcome: HillDuelOutcome?
    let endReason: HillDuelEndReason?
    let myDistance: Int
    let opponentDistance: Int
    let opponentName: String
    let rubyDelta: Int?
    var density: Density = .full
    /// 다시 켠 자리에서 멈춘 내 판(한 장의 같은 이름 칸) — 커피 까닭이 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(G2).
    var stoppedByRelaunch = false
    let onBack: () -> Void

    var body: some View {
        let won: Bool? = outcome == .win ? true : (outcome == .loss ? false : nil)
        VStack(spacing: density == .full ? 10 : (density == .compact ? 8 : 6)) {
            Text(Self.title(outcome))
                .font(.system(size: density == .tight ? 24 : 30, weight: .heavy, design: .rounded))
                .foregroundStyle(outcome == .win ? GamesHillDuelPalette.ghost.color(1) : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if density != .tight, let endReason {
                Text(HillDuelNoticeText.reasonText(endReason, won: won, stoppedByRelaunch: stoppedByRelaunch))
                    .font(density == .full ? .callout : .footnote)
                    .foregroundStyle(GamesHillDuelPalette.boardSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(density == .full ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: density == .tight ? 16 : 22) {
                meters(HillDuelNoticeText.me, myDistance, color: GamesHillDuelPalette.myBar.color(1))
                meters(opponentName, opponentDistance, color: GamesHillDuelPalette.ghost.color(1))
            }
            if let rubyDelta, rubyDelta != 0 {
                Text(HillDuelNoticeText.rubyDelta(rubyDelta))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(rubyDelta > 0 ? GamesHillDuelPalette.running.color(1) : GamesHillDuelPalette.warning.color(1))
            }
            Button(action: onBack) {
                Text(HillDuelNoticeText.backToLobby)
                    .font(.system(.callout, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 40)
                    .background(Capsule().fill(GamesHillDuelPalette.myBar.color(1)))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, density == .full ? 2 : 0)
        }
        .padding(.horizontal, density == .full ? 28 : 18)
        .padding(.vertical, density == .full ? 20 : (density == .compact ? 14 : 10))
        // 불투명 — 뒤 판 그림의 큰 거리 글자가 결과 제목 뒤로 비치지 않게(맥 12-06 렌더 07 고침).
        .background(RoundedRectangle(cornerRadius: 18).fill(GamesHillDuelPalette.boardCard)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(GamesHillDuelPalette.boardLine, lineWidth: 1)))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    static func title(_ outcome: HillDuelOutcome?) -> String {
        switch outcome {
        case .win: HillDuelNoticeText.won
        case .loss: HillDuelNoticeText.lost
        case .draw, nil: HillDuelNoticeText.drew
        }
    }

    private func meters(_ who: String, _ value: Int, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(who).font(.caption).foregroundStyle(color).lineLimit(1)
            Text(HillDuelNoticeText.meters(value)).font(.system(size: density == .tight ? 15 : 17, weight: .heavy).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

/// 끝난 판 겹 — 판 그림을 어둡게 덮고 결과 카드를 가운데 세운다. 판 그림의 **겹(overlay)**이라 판 그림 크기를 정하지 않는다(12-07 검토 F2 —
/// ZStack 형제일 때 판 그림이 '줄지 않는 칸'으로 잡혀 SE 받은 신청 아래 63pt 가 비었다). 대신 판 그림이 결과 카드보다 낮아질 수 있어
/// (작은 폰 · iOS 큰 글자 · 받은 신청) 판 그림 안에 **맞는 카드**를 고른다(ViewThatFits — 다 → 까닭 작게 → 까닭 없이). 맞는 것이
/// 없으면 마지막(가장 촘촘한) 것. 고르지 않으면 카드가 판 그림 위아래로 넘쳐 진행 카드 · 넘어진 횟수 줄을 덮었다(12-07 검토 — 520pt).
struct GamesHillDuelResultLayer: View {
    let model: GamesHillDuelMatchModel
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .allowsHitTesting(false)
            ViewThatFits(in: .vertical) {
                ForEach(GamesHillDuelResultCard.Density.allCases, id: \.self) { density in
                    card(density)
                }
            }
            .padding(.horizontal, 12)
        }
    }

    func card(_ density: GamesHillDuelResultCard.Density) -> GamesHillDuelResultCard {
        GamesHillDuelResultCard(outcome: model.outcome, endReason: model.endReason, myDistance: model.shot.myDistance,
                                opponentDistance: model.shot.opponentDistance, opponentName: model.opponentName,
                                rubyDelta: model.rubyDelta, density: density, stoppedByRelaunch: model.shot.stoppedByRelaunch,
                                onBack: onBack)
    }
}

// MARK: - 판 화면 몸통(진행 카드 + 무대 + 넘어진 횟수 + 페달 줄)

/// 판 화면 한 장에 필요한 값(스토어를 읽지 않는다 — 화면은 TimelineView 안에서 · 시험은 고정 시각에서 만든다).
struct GamesHillDuelMatchModel {
    var game: HillGame
    var shot: HillDuelSnapshot
    var ghost: HillDuelGhost.Pose?
    var opponentName: String
    var myCharacter: String?
    var opponentCharacter: String?
    var otherDevice: Bool
    var connectionTrouble: Bool
    var gasHeld: Bool
    var brakeHeld: Bool
    var acceptsPedals: Bool
    var outcome: HillDuelOutcome?
    var endReason: HillDuelEndReason?
    var rubyDelta: Int?
    /// 판돈(머리 칩 — 0 이면 칩 없음).
    var stake: Int = 0

    var overlay: GamesHillDuelOverlay {
        GamesHillDuelOverlay.resolve(shot: shot, otherDevice: otherDevice, connectionTrouble: connectionTrouble)
    }

    /// 페달이 듣는가(밝게 그린다) — 3-2-1 · 달리는 중. 준비 기다림(`acceptsPedals` 거짓)과 **판정 기다림**(내 결승 · 커피 끝 · 3분 뒤 —
    /// 엔진이 끝나 누름을 안 받는다)은 흐리게. 안드로이드 `HillDuelPedals(enabled = acceptsPedals && !shot.waitingForResult)` 와 같은 뜻
    /// (12-07 검토: 폰은 `acceptsPedals` 만 봐서 커피 끝 뒤 최대 2분 넘게 판정을 기다리는 동안 안 듣는 페달이 밝게 서 있었다).
    var pedalsLive: Bool { acceptsPedals && !shot.waitingForResult }

    /// 판 아래 줄의 상대 상태 칩(달리는 중이면 nil — 차이는 진행 카드 칩이 말한다).
    var opponentStatusLine: String? { GamesHillDuelText.opponentStatusLine(shot.opponentStatus) }

    /// 지금 시각의 판 한 장(폰 판 화면 · 렌더 시험이 같은 길로 만든다). 그리기 전에 엔진 · 유령을 `now` 로 민다
    /// (관찰 대상이 아닌 장부만 바뀐다 — 그리기 중 불러도 된다).
    @MainActor
    static func make(_ duel: HillDuelStore, now: TimeInterval, myCharacter: String?) -> GamesHillDuelMatchModel {
        duel.catchUpEngine(at: now)
        duel.advanceGhost(at: now)
        let shot = duel.snapshot(at: now)
        let match = duel.match
        let game = duel.game ?? HillGame(seed: match?.seed ?? 1, mode: .duelStandard, course: HillCourse.current)
        return GamesHillDuelMatchModel(
            game: game, shot: shot, ghost: duel.ghost.pose(),
            opponentName: match?.opponentName ?? HillDuelNoticeText.someone,
            myCharacter: myCharacter, opponentCharacter: match?.opponentCharacter,
            otherDevice: match?.otherDevice ?? false, connectionTrouble: duel.connectionTrouble,
            gasHeld: duel.gasHeld, brakeHeld: duel.brakeHeld, acceptsPedals: duel.acceptsPedals,
            outcome: match?.outcome, endReason: match?.endReason, rubyDelta: match?.rubyDelta, stake: match?.stake ?? 0)
    }
}

/// 판 화면 몸통. 폭이 판 그림 높이를 정한다(혼자 판과 같은 비율 — 폭 × 302/292).
struct GamesHillDuelMatchBody: View {
    let model: GamesHillDuelMatchModel
    let width: CGFloat
    let onPedal: (GamesHillPedal, Bool) -> Void
    let onRelease: () -> Void
    let onBack: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let height = width * MiniGameCanvas.logicalHeight / MiniGameCanvas.logicalWidth
        let finished = model.shot.screen == .finished
        VStack(spacing: 10) {
            GamesHillDuelProgressCard(shot: model.shot, opponentName: model.opponentName, myCharacter: model.myCharacter,
                                      opponentCharacter: model.opponentCharacter, stake: model.stake)
            // 판 그림만 늘고 준다: 넉넉하면 폭 × 302/292, 높이가 모자라면(작은 폰 · 아래 줄이 길어짐) 비율을 지키며 줄어 가운데 선다 —
            // 진행 카드 · 넘어진 횟수 · 페달 줄은 제 키를 지킨다(SE 375×667 에서 페달 줄 · 경고가 화면 밖으로 밀리던 자리).
            GamesHillDuelStage(game: model.game, shot: model.shot, ghost: model.ghost, opponentName: model.opponentName,
                               overlay: model.overlay)
                // 결과 카드는 **겹(overlay)** — 판 그림 크기를 정하지 않는다(12-07 검토 F2). ZStack 형제였을 때는 열(VStack)이 판 그림의
                // 가장 작은 키를 0 높이로 물으면 결과 카드가 0 폭에 꺾인 키(383pt)를 내어 판 그림이 '줄지 않는 칸'(최소 = 최대 355pt)으로
                // 잡혔다. 그래서 남은 자리를 다 받지 못하고 제 몫만 받아 결과 카드 키(257pt)까지 줄었고, 받지 못한 53pt 는 끝난 판 밑 받은
                // 신청 카드 아래 빈 자리(사이 10pt 더해 63pt)로 남았다(SE). 겹이면 판 그림은 캔버스 혼자 크기를 정해 남은 자리를 다 받는다.
                // 카드는 판 그림 안에 맞는 것을 고른다(`GamesHillDuelResultLayer` — 판 그림이 카드보다 낮아지면 위아래로 넘치던 자리).
                .overlay {
                    if finished { GamesHillDuelResultLayer(model: model, onBack: onBack) }
                }
                .aspectRatio(MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight, contentMode: .fit)
                .frame(maxWidth: width, idealHeight: height, maxHeight: height)
            HStack(spacing: 8) {
                Text(GamesHillDuelText.crashes(me: model.shot.myCrashes, opponent: model.shot.opponentCrashes,
                                               opponentName: model.opponentName))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // 상대가 달리는 중이 아니면(넘어짐 · 커피 끝 · 결승) 그 상태 — 맥은 오른쪽 상대 카드의 상태 줄이 말한다. 유령이 화면 밖이어도
                // '상대 커피 끝'(남은 시간 동안 더 가면 이긴다)을 알게. 어두운 판 칩이라 두 모드 모두 유령 색 글자가 읽힌다.
                if !finished, let status = model.opponentStatusLine {
                    Text(status)
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(GamesHillDuelPalette.ghost.color(1))
                        .lineLimit(1)
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(Capsule().fill(GamesHillDuelPalette.board))
                        .fixedSize()
                }
            }
            // 칩이 서고 사라져도 줄 키가 같다(칩 22pt) — 상대가 넘어질 때마다 페달 줄이 들썩이지 않게.
            .frame(minHeight: 22)
            if !model.otherDevice, !finished {
                GamesHillPedalRow(gasHeld: model.gasHeld, brakeHeld: model.brakeHeld, onPedal: onPedal, onRelease: onRelease)
                    // 듣지 않는 페달은 흐리게(준비 기다림 · 판정 기다림 — `pedalsLive`). 출발 전 3-2-1 은 듣는다 — 페달 값만 쥐고 출발은 start_at 이 낸다.
                    .opacity(model.pedalsLive ? 1 : 0.45)
            }
        }
        .frame(width: width)
    }
}

// MARK: - 판 화면 한 열(몸통 + 끝난 판 밑 받은 신청 + 경고)

/// 폰 판 화면 한 열 — 판 화면(`GamesHillDuelMatchScreen`)과 렌더 시험이 **같은 배치**를 쓴다.
/// 몸통이 남는 높이를 먼저 갖는다(`layoutPriority`) — 아래 받은 신청 · 경고는 제 키를 지키고, 모자라면 몸통 안 판 그림이 줄어든다.
/// `extra` = 끝난 판 밑에 세우는 받은 신청(다시 하기 — 폰은 사진 카드, 판 화면만 넣는다). 탭 막대가 숨은 판 화면이라 넣지 않으면
/// 결과를 보는 동안 온 다시 하기 신청이 로비로 나가기 전엔 어디에도 안 보인다(60초면 만료).
struct GamesHillDuelMatchColumn<Extra: View>: View {
    let model: GamesHillDuelMatchModel
    let width: CGFloat
    let onPedal: (GamesHillPedal, Bool) -> Void
    let onRelease: () -> Void
    let onBack: () -> Void
    @ViewBuilder var extra: Extra

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let live = model.shot.screen != .finished && !model.otherDevice
        VStack(spacing: 10) {
            GamesHillDuelMatchBody(model: model, width: width, onPedal: onPedal, onRelease: onRelease, onBack: onBack)
                .layoutPriority(1)
            extra
            if live {
                Text(GamesHillDuelText.leaveWarning)
                    .font(.caption)
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .frame(width: width)
    }
}

// MARK: - 신청 카드(받은 · 보낸) — 사진은 호출부가 넣는다

/// 폰 버튼 꼴(`AingButtonStyle` 과 같은 수치 — 캡슐 · 높이 40/30 · 누름 44). 이 파일의 신청 카드가 iOS 층 부품을 못 읽어서 둔 거울이다.
struct GamesHillDuelButtonStyle: ButtonStyle {
    enum Kind { case filled, gray }
    let kind: Kind
    var size: AingButtonMetrics.Size = .md
    var fillsWidth = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let p = MobileThemePalette.self
        let foreground = !isEnabled ? p.label2 : (kind == .filled ? p.onAccentFill : p.label)
        let fill = !isEnabled ? p.fill2 : (kind == .filled ? p.accentFill : p.fill)
        configuration.label
            .font(size == .sm ? .system(.subheadline, weight: .semibold) : .system(.callout, weight: .semibold))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .foregroundStyle(GamesHillDuelPalette.color(foreground, scheme))
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, 4)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: size.height)
            .background(Capsule().fill(GamesHillDuelPalette.color(fill, scheme)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .frame(minHeight: AingButtonMetrics.targetHeight(for: size))
            .contentShape(Rectangle())
    }
}

/// 받은 신청 한 장(사진 · 이름 · 판돈 · 남은 시간 · [거절] [수락]). 옛 앱이 만든 신청(길 판 번호가 다르면)은 수락 자리에 '앱 업데이트 필요'.
struct GamesHillDuelInviteCard<Avatar: View>: View {
    let row: HillDuelInviteRow
    let serverNowMs: Double
    let canAccept: Bool
    let isWorking: Bool
    let avatar: Avatar
    let onAccept: () -> Void
    let onDecline: () -> Void
    /// 〔GGL §4-3 · v2〕 수락이 `game_blocked`(같은 그룹 사람끼리)로 거절된 신청 — 까닭 한 줄(자물쇠)을 보이고 [수락]을 빼 [거절]만 남긴다
    /// (`HillDuelStore.inviteBlockReason`). nil 이면 지금과 같다.
    var blockReason: String? = nil

    @Environment(\.colorScheme) private var scheme

    /// 제목 '구름빵님의 신청' · 둘째 줄 '판돈 5루비 · 이기면 +5 · 42초 남음'(판돈 없는 신청은 '판돈 없이 · 42초 남음' — 다른 대결 게임과
    /// 같은 꼴). 코어 한 곳이라 맥 로비 카드와 같은 글(12-07 결정 H1 · H5 — 이 카드의 글이 세 기기 기준).
    var title: String { HillDuelNoticeText.incomingTitle(row.from?.displayName) }
    var detail: String { HillDuelNoticeText.inviteDetail(stake: row.stake, expiresAtMs: row.expiresAtMs, serverNowMs: serverNowMs) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                avatar
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(.callout, weight: .semibold))
                        .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label, scheme))
                        .lineLimit(1)
                    Text(detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
            if let blockReason {
                Label(blockReason, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button(HillDuelNoticeText.decline, action: onDecline)
                    .buttonStyle(GamesHillDuelButtonStyle(kind: .gray, fillsWidth: true))
                    .disabled(isWorking)
                if blockReason != nil {
                    // 〔GGL §4-3〕 [거절]만 — 서버가 수락을 거절한다(신청은 만료로 사라진다).
                } else if row.matchesThisApp {
                    Button(HillDuelNoticeText.accept, action: onAccept)
                        .buttonStyle(GamesHillDuelButtonStyle(kind: .filled, fillsWidth: true))
                        .disabled(!canAccept)
                } else {
                    Text(HillDuelNoticeText.outdated)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.pending, scheme))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(GamesHillDuelPalette.color(MobileThemePalette.surface, scheme)))
    }
}

/// 보낸 신청 한 줄(사진 · "OO님의 대답을 기다려요" · 판돈 · 남은 시간 · [취소]). 둘째 줄 '판돈 3루비 · 이기면 +3 · 51초 남음'(판돈 없으면
/// '판돈 없이 · 51초 남음')은 받은 신청 카드와 같은 코어 한 줄(`HillDuelNoticeText.inviteDetail`) — 맥 · 안드로이드 보낸 신청 줄도 이 글(12-07 결정 H7).
struct GamesHillDuelOutgoingRow<Avatar: View>: View {
    let row: HillDuelInviteRow
    let serverNowMs: Double
    let isWorking: Bool
    let avatar: Avatar
    let onCancel: () -> Void

    @Environment(\.colorScheme) private var scheme

    var title: String { HillDuelNoticeText.waitingFor(HillDuelNoticeText.displayName(row.to?.displayName)) }
    var detail: String { HillDuelNoticeText.inviteDetail(stake: row.stake, expiresAtMs: row.expiresAtMs, serverNowMs: serverNowMs) }

    var body: some View {
        HStack(spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(.callout, weight: .semibold))
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label, scheme))
                    .lineLimit(1)
                Text(detail)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button(HillDuelNoticeText.cancel, action: onCancel)
                .buttonStyle(GamesHillDuelButtonStyle(kind: .gray, size: .sm))
                .disabled(isWorking)
                .fixedSize()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(GamesHillDuelPalette.color(MobileThemePalette.surface, scheme)))
    }
}

// MARK: - 신청할 사람 한 줄

/// 로비 '신청할 사람' 한 줄의 몸통(사진 · 이름 · 상태 · 단추). 사진 · 이름 · 단추는 호출부가 넣는다(폰은 `PersonAvatar` · `PersonName` ·
/// `AingButton` — iOS 층 부품이라 이 파일이 못 읽는다). 줄 간격은 `GroupRow` 와 같은 12.
/// 〔GGL §6-1〕 이 게임을 못 하는 사람은 줄째 흐리게(`GamesHillDuelText.userOpacity`) · 상태 글 '이 게임 못 함'(`userStatus` 맨 앞) ·
/// 단추는 호출부가 `canBeChallenged` 로 끈다. 스토어가 이미 맨 뒤로 보냈다(`HillDuelStore.visibleUsers`).
struct GamesHillDuelUserLine<Avatar: View, Name: View, Action: View>: View {
    let user: HillDuelUserRow
    let avatar: Avatar
    let name: Name
    let action: Action

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 1) {
                name
                Text(GamesHillDuelText.userStatus(user))
                    .font(.footnote)
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            action
        }
        .opacity(GamesHillDuelText.userOpacity(user))
    }
}

// MARK: - 게임 탭 반 폭 타일 이름

/// 미니게임 타일 이름 — 한 줄에 들어가면 `title`, 아니면 짧은 이름(`shortTitle` — 맥 사이드바 격자와 같은 글자). 반 폭 타일에서
/// "아잉 언덕 드라이브"가 두 줄로 꺾이던 자리(390pt 폰 · 기본 글자)다. 앞 넷은 두 이름이 같아 바뀌는 것이 없다.
struct GamesMiniGameTileTitle: View {
    let kind: MiniGameKind
    let font: Font
    let color: Color

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(kind.title).lineLimit(1)
            Text(kind.shortTitle)
        }
        .font(font)
        .foregroundStyle(color)
    }
}
