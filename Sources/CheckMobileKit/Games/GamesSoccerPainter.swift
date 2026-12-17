import CheckCore
import CoreGraphics
import Foundation
import SwiftUI

// MARK: - 아잉 박치기 축구 — 폰 판 그리기(논리 판 292×302 · 맥 `Sources/check/BumpSoccerPainter.swift` 를 옮긴 것)
//
// 맥 그리기와 **같은 순서 · 같은 수치**다: 하늘 → 골대 → 그림자 → 아잉 둘 → 공 꼬리 → 공 → **골대 앞 기둥 · 크로스바 끝 캡**(12-07 K5 —
// 골문 앞 아잉 몸이 기둥 뒤로 들어가 보이게) → 효과 → 골! → 머리 띠 → 나 ▼ · 시작 · 연장 · 3-2-1 → 결과 카드.
// 폰이 맥과 다른 곳은 그림 자료형 하나다: 맥은 `NSImage`, 폰은 `CGImage`(`Image(decorative:scale:)` — 두 플랫폼 모두 그린다).
//
// ── 플랫폼 ────────────────────────────────────────────────────────────────────────────────
// `#if os(iOS)` 가 **없다** — macOS `swift test` 가 이 그리기를 `ImageRenderer` 로 굽고 픽셀을 잰다(`V1024SoccerRenderTests`).
// 스토어 · 라우터 · 폰 부품을 읽지 않는다 — 장면 값(`GamesSoccerScene`)만 받는다.
// ⚠️ Canvas 안에서 blur · addFilter · drawLayer 를 쓰지 않는다(맥과 같은 규약) · 짧은 글자에 그라데이션 없음 · 불투명도를 이징으로 깎지 않는다.
// 1:1 화면도 같은 그리기를 쓴다(오른쪽 자리면 x → 292 − x 는 보간 **뒤에** — 코어 `BumpSoccerDuelPicture` 가 이미 뒤집어 온다).

/// 판 위 색(시안 그대로 — 맥 `BumpSoccerInk` 와 같은 값).
package enum GamesSoccerInk {
    static let me = Color(red: 0xBA / 255, green: 0xA3 / 255, blue: 0xFF / 255)
    static let opponent = Color(red: 0xFF / 255, green: 0xC9 / 255, blue: 0x78 / 255)
    static let ink = Color(red: 0x3B / 255, green: 0x2A / 255, blue: 0x7A / 255)
    static let popFill = Color(red: 0xFF / 255, green: 0xF8 / 255, blue: 0xEA / 255)
    static let popStroke = Color(red: 0x7B / 255, green: 0x5B / 255, blue: 0xEA / 255)
    static let popLip = Color(red: 0x4B / 255, green: 0x33 / 255, blue: 0xB5 / 255)
    static let navy = Color(red: 0x1E / 255, green: 0x21 / 255, blue: 0x42 / 255)
    static let dim = Color(red: 0x19 / 255, green: 0x1A / 255, blue: 0x33 / 255)
    static let golden = Color(red: 0xD9 / 255, green: 0x7A / 255, blue: 0x1E / 255)
    static let win = Color(red: 0x59 / 255, green: 0xE0 / 255, blue: 0xA1 / 255)
    static let loss = Color(red: 0xFF / 255, green: 0x73 / 255, blue: 0x75 / 255)
    static let draw = Color(red: 0x94 / 255, green: 0xAD / 255, blue: 0xCC / 255)
    static let pending = Color(red: 1.0, green: 0.72, blue: 0.33)
}

/// 판 한 장의 그릴 거리(엔진 밖 · 실수). 연습 구동 · 1:1 그림 재료에서 뽑고, 시험은 직접 만든다.
package struct GamesSoccerScene: Equatable {
    package struct Goal: Equatable {
        /// 넣은 자리(0 = 나 · 1 = 상대 — 화면 기준).
        package var scorer: Int
        package var own: Bool
        /// 골 뒤 지난 걸음.
        package var since: Int64
    }

    package struct Result: Equatable {
        package var outcome: BumpSoccerOutcome
        package var mine: Int64
        package var theirs: Int64
        package var reason: String
        /// 아래 줄(연습 '연습이라 루비 · 기록이 없어요' · 1:1 루비 줄).
        package var footnote: String
        /// 머리 글을 바꿔 쓸 때(1:1 무효 '무효'). nil 이면 결과 글('이겼어요' …).
        package var headline: String?
        /// 점수 밑 상대 이름표(1:1 '상대'). nil 이면 연습 '컴퓨터'.
        package var theirsCaption: String?
        /// 점수 줄을 숨긴다(준비 안 함 · 느린 연결 — 판이 열리지 않았다 · RULES §2.13). 숨긴 카드는 그 줄만큼 낮다(12-08).
        package var hidesScore = false
        /// 점수를 모른다(1:1 — 판 세션 없이 받은 결과에 서버 점수가 없음 · 코어 `scoreUnknown`) — 두 숫자 자리에 '—'(12-08 · 맥과 같다).
        package var scoreUnknown = false
    }

    package var backdrop: BumpSoccerBackdrop
    package var pose: BumpSoccerPose
    /// 공 속도(pt/초, 화면 기준) — 꼬리 방향.
    package var ballVX: Double = 0
    package var ballVY: Double = 0
    package var leftKicking = false
    package var rightKicking = false
    package var leftAirborne = false
    package var rightAirborne = false
    package var tick: Int64 = 0
    package var phase: BumpSoccerPhase = .live
    package var phaseLeft: Int64 = 0
    package var introTicks: Int64 = BumpSoccerRules.practice.introTicks
    package var goal: Goal?
    /// '연장!' 뒤 지난 걸음(연장 문 동안만).
    package var goldenSince: Int64?
    package var effects: [BumpSoccerEffect] = []
    package var myGoals: Int64 = 0
    package var theirGoals: Int64 = 0
    /// 점수판 숫자 대신 '—'(12-07 K5 — 내 최종 보고가 서버에 있는데 앱을 다시 켜 판 상태가 없다: 0:0 · 1:00 은 틀린 말이다).
    package var scoreUnknown = false
    package var clockText = "1:00"
    package var clockIsGolden = false
    package var chipText = ""
    /// 시작 연출 아래 띠 글('살구 아잉 · 보통' · '○○님과 1:1').
    package var introCaption = ""
    package var showsMeMarker = false
    package var countdownDigit: Int?
    package var result: Result?

    package init(backdrop: BumpSoccerBackdrop, pose: BumpSoccerPose) {
        self.backdrop = backdrop
        self.pose = pose
    }

    /// 연습 구동 → 그릴 거리(맥 `BumpSoccerScene(run:)` 과 같은 값).
    package init(run: BumpSoccerPracticeRun) {
        let game = run.game
        self.init(backdrop: .practice(run.level), pose: run.pose)
        let perSecond = Double(BumpSoccerConst.tickHz) / Double(BumpSoccerConst.unit)
        ballVX = Double(game.ball.vx) * perSecond
        ballVY = Double(game.ball.vy) * perSecond
        leftKicking = game.bodyL.kickT > 0
        rightKicking = game.bodyR.kickT > 0
        leftAirborne = !game.bodyL.grounded
        rightAirborne = !game.bodyR.grounded
        tick = game.tickNo
        phase = game.phase
        phaseLeft = game.phaseLeft
        introTicks = game.rules.introTicks
        if let since = game.ticksSinceGoal, game.lastGoalSide >= 0 {
            goal = Goal(scorer: Int(game.lastGoalSide), own: game.lastGoalOwn, since: since)
        }
        if game.phase == .goldenFreeze, let start = run.goldenTick { goldenSince = game.tickNo - start }
        effects = run.liveEffects
        myGoals = run.myGoals
        theirGoals = run.theirGoals
        clockIsGolden = game.golden
        clockText = Self.clock(seconds: game.secondsLeft, golden: game.golden)
        chipText = BumpSoccerNoticeText.practiceChip(run.level)
        introCaption = BumpSoccerPracticeText.introCaption(run.level)
        showsMeMarker = run.showsMeMarker
        countdownDigit = run.countdownDigit
        if run.isFinished, let outcome = run.outcome {
            result = Result(outcome: outcome, mine: run.myGoals, theirs: run.theirGoals,
                            // 숫자('60초' · '5골')는 이 판 엔진 규칙에서(12-07 K5 — 맥 `BumpSoccerScene(run:)` 과 같은 인자).
                            reason: BumpSoccerNoticeText.endReason(game.finish.map { BumpSoccerEndReason($0) }, outcome: outcome,
                                                                   rules: game.rules),
                            footnote: BumpSoccerPracticeText.resultFootnote)
        }
    }

    /// 1:1 그림 재료(코어 — 이미 화면 방향) → 그릴 거리. 칩 '1:1' · 시작 연출 띠 '○○님과 1:1'.
    package init(duel picture: BumpSoccerDuelPicture, opponentName: String) {
        self.init(backdrop: picture.backdrop, pose: picture.pose)
        ballVX = picture.ballVX
        ballVY = picture.ballVY
        leftKicking = picture.leftKicking
        rightKicking = picture.rightKicking
        leftAirborne = picture.leftAirborne
        rightAirborne = picture.rightAirborne
        tick = picture.tick
        phase = picture.phase
        phaseLeft = picture.phaseLeft
        introTicks = picture.introTicks
        goal = picture.goal.map { Goal(scorer: $0.scorer, own: $0.own, since: $0.since) }
        goldenSince = picture.goldenSince
        effects = picture.effects
        myGoals = picture.myGoals
        theirGoals = picture.theirGoals
        clockIsGolden = picture.golden
        clockText = Self.clock(seconds: picture.secondsLeft, golden: picture.golden)
        chipText = BumpSoccerNoticeText.duelChip
        introCaption = BumpSoccerDuelText.introCaption(opponentName)
        showsMeMarker = picture.showsMeMarker
        countdownDigit = picture.countdownDigit
    }

    /// '0:38' · 연장이면 '연장 0:24'.
    package static func clock(seconds: Int64, golden: Bool) -> String {
        let s = max(seconds, 0)
        let text = "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
        return golden ? "연장 " + text : text
    }

    /// 킥오프 자리(판이 서기 전 · 판 없이 끝난 판의 배경).
    package static var kickoffPose: BumpSoccerPose { BumpSoccerPose(BumpSoccerGame(rules: .practice)) }
}

/// 판 한 장을 그릴 그림 한 벌(받은 그림 — `GamesSoccerArt`). 없는 칸은 벡터로 그린다.
package struct GamesSoccerSprites {
    package var sky: CGImage?
    package var ball: CGImage?
    package var board: CGImage?
    package var goal: CGImage?
    package var kick: CGImage?
    package var pong: CGImage?
    package var dizzy: CGImage?
    package var goalBurst: CGImage?

    package init(sky: CGImage? = nil, ball: CGImage? = nil, board: CGImage? = nil, goal: CGImage? = nil, kick: CGImage? = nil,
                 pong: CGImage? = nil, dizzy: CGImage? = nil, goalBurst: CGImage? = nil) {
        self.sky = sky
        self.ball = ball
        self.board = board
        self.goal = goal
        self.kick = kick
        self.pong = pong
        self.dizzy = dizzy
        self.goalBurst = goalBurst
    }

    package static let vector = GamesSoccerSprites()

    /// 받은 그림이 몇 장인가(진단 · 시험).
    package var loadedCount: Int { [sky, ball, board, goal, kick, pong, dizzy, goalBurst].filter { $0 != nil }.count }
}

/// 판 위 아잉 두 장 — 나(연보라 옆모습, 오른쪽을 봄) · 상대(살구로 다시 칠한 같은 그림, 그릴 때 좌우 뒤집음) + 결과 카드 이모티콘.
package struct GamesSoccerPlayers {
    package var me: CGImage?
    package var opponent: CGImage?
    package var stickers: [BumpSoccerOutcome: CGImage] = [:]

    package init(me: CGImage? = nil, opponent: CGImage? = nil, stickers: [BumpSoccerOutcome: CGImage] = [:]) {
        self.me = me
        self.opponent = opponent
        self.stickers = stickers
    }

    package static let vector = GamesSoccerPlayers()
}

package enum GamesSoccerPainter {
    package static let logicalSize = CGSize(width: 292, height: 302)
    static let groundY: CGFloat = 272
    static let aingBox: CGFloat = 44
    static let ballDiameter: CGFloat = 17
    static let goalPlace = (x: CGFloat(-6.8), top: CGFloat(195.7), height: CGFloat(79.3))
    static let boardWidth: CGFloat = 124
    static let boardScreen: (top: CGFloat, bottom: CGFloat) = (0.154, 0.848)
    /// 골대 그림에서 '앞 기둥 · 크로스바 끝 캡'이 든 띠(왼쪽 골대 좌표 — 오른쪽은 뒤집는다). 몸 앞에 한 번 더 그린다(12-07 K5).
    static let frontPostStrip = CGRect(x: 20.4, y: 194.5, width: 7.2, height: 81)

    /// 논리 판 → 캔버스(짧은 축 배율 · 가운데).
    package static func transform(in size: CGSize) -> CGAffineTransform {
        let s = min(size.width / logicalSize.width, size.height / logicalSize.height)
        let dx = (size.width - logicalSize.width * s) / 2
        let dy = (size.height - logicalSize.height * s) / 2
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: s, y: s)
    }

    static func screenY(_ engineY: Double) -> CGFloat { groundY - CGFloat(engineY) }

    static func image(_ cg: CGImage) -> Image { Image(decorative: cg, scale: 1).interpolation(.high) }

    package static func paint(_ scene: GamesSoccerScene, sprites: GamesSoccerSprites, players: GamesSoccerPlayers,
                              in context: GraphicsContext, size: CGSize) {
        var ctx = context
        ctx.concatenate(transform(in: size))
        ctx.clip(to: Path(CGRect(origin: .zero, size: logicalSize)))
        sky(scene.backdrop, sprites.sky, &ctx)
        goals(sprites.goal, scene, &ctx)
        shadows(scene, &ctx)
        drawPlayers(scene, players, &ctx)
        ballTrail(scene, &ctx)
        ball(scene, sprites.ball, &ctx)
        frontPosts(sprites.goal, &ctx)
        effects(scene, sprites, &ctx)
        goalShow(scene, sprites, &ctx)
        header(scene, sprites.board, &ctx)
        overlays(scene, &ctx)
        if let result = scene.result { resultCard(result, sprites.goalBurst, players, &ctx) }
    }

    // MARK: 하늘

    static func skyColors(_ backdrop: BumpSoccerBackdrop) -> (top: Color, bottom: Color, band: Color, grass: Color) {
        switch backdrop {
        case .morning:
            return (Color(red: 0.42, green: 0.74, blue: 0.86), Color(red: 0.80, green: 0.93, blue: 0.88),
                    Color(red: 0.98, green: 0.92, blue: 0.78), Color(red: 0.36, green: 0.66, blue: 0.30))
        case .dusk:
            return (Color(red: 0.17, green: 0.19, blue: 0.45), Color(red: 0.39, green: 0.35, blue: 0.70),
                    Color(red: 0.93, green: 0.62, blue: 0.66), Color(red: 0.27, green: 0.55, blue: 0.24))
        case .night:
            return (Color(red: 0.04, green: 0.06, blue: 0.17), Color(red: 0.14, green: 0.18, blue: 0.38),
                    Color(red: 0.36, green: 0.42, blue: 0.70), Color(red: 0.16, green: 0.38, blue: 0.20))
        }
    }

    private static func sky(_ backdrop: BumpSoccerBackdrop, _ picture: CGImage?, _ ctx: inout GraphicsContext) {
        let full = CGRect(origin: .zero, size: logicalSize)
        if let picture {
            ctx.draw(image(picture), in: full)
            return
        }
        // 벡터 폴백 — 하늘 · 지평 띠 · 별 · 먼 건물 · 난간 · 잔디(그림을 못 받은 판도 같은 자리에 같은 뜻으로 선다).
        let c = skyColors(backdrop)
        ctx.fill(Path(full), with: .linearGradient(Gradient(colors: [c.top, c.bottom]),
                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: 236)))
        ctx.fill(Path(CGRect(x: 0, y: 196, width: 292, height: 18)), with: .color(c.band.opacity(0.55)))
        if backdrop != .morning {
            for (i, star) in [(18, 48), (72, 40), (131, 62), (203, 44), (262, 70), (44, 96), (238, 112)].enumerated() {
                let r: CGFloat = i % 2 == 0 ? 1.1 : 0.8
                ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(star.0) - r, y: CGFloat(star.1) - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(backdrop == .night ? 0.8 : 0.45)))
            }
        }
        var city = Path()
        for (x, w, h) in [(0, 30, 52), (34, 22, 34), (60, 40, 46), (106, 26, 30), (136, 44, 40), (184, 24, 28),
                          (212, 38, 50), (254, 38, 42)] as [(CGFloat, CGFloat, CGFloat)] {
            city.addRoundedRect(in: CGRect(x: x, y: 230 - h, width: w, height: h + 6), cornerSize: CGSize(width: 3, height: 3))
        }
        ctx.fill(city, with: .color(Color(red: 0.30, green: 0.33, blue: 0.62).opacity(backdrop == .morning ? 0.35 : 0.85)))
        ctx.fill(Path(CGRect(x: 0, y: 226, width: 292, height: 4)), with: .color(Color(red: 0.55, green: 0.60, blue: 0.85)))
        ctx.fill(Path(CGRect(x: 0, y: 230, width: 292, height: 72)), with: .color(c.grass))
        for i in stride(from: 0, to: 12, by: 2) {
            ctx.fill(Path(CGRect(x: CGFloat(i) * 292 / 12, y: 236, width: 292 / 12, height: 66)), with: .color(.white.opacity(0.05)))
        }
        ctx.fill(Path(CGRect(x: 0, y: 271, width: 292, height: 1.5)), with: .color(.white.opacity(0.18)))
    }

    // MARK: 골대

    static func goalRect() -> CGRect {
        let h = goalPlace.height
        let w = h / (240.0 / 102.0)
        return CGRect(x: goalPlace.x, y: goalPlace.top, width: w, height: h)
    }

    private static func mirrored(_ ctx: GraphicsContext, side: Int) -> GraphicsContext {
        var c = ctx
        if side == 1 { c.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 292, ty: 0)) }
        return c
    }

    private static func goals(_ picture: CGImage?, _ scene: GamesSoccerScene, _ ctx: inout GraphicsContext) {
        for side in 0...1 {
            var c = mirrored(ctx, side: side)
            // 그물 뒤 깊이 그늘 · 잔디에 닿는 그림자.
            var back = Path()
            back.move(to: CGPoint(x: 3, y: 201)); back.addLine(to: CGPoint(x: 23, y: 201))
            back.addLine(to: CGPoint(x: 23, y: 274)); back.addLine(to: CGPoint(x: -6, y: 274)); back.closeSubpath()
            c.fill(back, with: .linearGradient(Gradient(colors: [Color(red: 0.23, green: 0.18, blue: 0.43).opacity(0.30),
                                                                 Color(red: 0.23, green: 0.18, blue: 0.43).opacity(0.06)]),
                                               startPoint: CGPoint(x: -6, y: 0), endPoint: CGPoint(x: 23, y: 0)))
            c.fill(Path(ellipseIn: CGRect(x: 12 - 21, y: 275.5 - 3.2, width: 42, height: 6.4)), with: .color(.black.opacity(0.18)))
            if let picture {
                c.draw(image(picture), in: goalRect())
            } else {
                vectorGoal(&c)
            }
        }
        // 골 입구 번쩍(골 연출 첫 0.4초).
        if let goal = scene.goal, goal.since < 48 {
            let x: CGFloat = goal.scorer == 0 ? 268 : 24
            ctx.fill(Path(ellipseIn: CGRect(x: x - 16, y: 196, width: 32, height: 80)),
                     with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.96, blue: 0.84).opacity(0.9),
                                                            Color(red: 1, green: 0.91, blue: 0.66).opacity(0)]),
                                           center: CGPoint(x: x, y: 236), startRadius: 0, endRadius: 40))
        }
    }

    private static func vectorGoal(_ c: inout GraphicsContext) {
        c.fill(Path(CGRect(x: 0, y: 202, width: 24, height: 70)), with: .color(.black.opacity(0.20)))
        var net = Path()
        for k in -14..<20 {
            let x0 = CGFloat(k * 6)
            net.move(to: CGPoint(x: x0, y: 202)); net.addLine(to: CGPoint(x: x0 + 70, y: 272))
            net.move(to: CGPoint(x: x0 + 70, y: 202)); net.addLine(to: CGPoint(x: x0, y: 272))
        }
        var clipped = c
        clipped.clip(to: Path(CGRect(x: 0, y: 202, width: 24, height: 70)))
        clipped.stroke(net, with: .color(.white.opacity(0.20)), lineWidth: 0.7)
        vectorFrontPost(&c)
        c.fill(Path(roundedRect: CGRect(x: -4, y: 196, width: 31, height: 6), cornerRadius: 3),
               with: .color(Color(red: 0.91, green: 0.89, blue: 1)))
    }

    private static func vectorFrontPost(_ c: inout GraphicsContext) {
        var post = Path()
        post.move(to: CGPoint(x: 24, y: 205)); post.addLine(to: CGPoint(x: 24, y: 272))
        c.stroke(post, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
    }

    /// 앞 기둥 · 크로스바 끝 캡을 몸 · 공 **앞에** 한 번 더(12-07 K5). 그림이면 골대 그림을 앞 띠만 오려 다시 그리고, 벡터면 기둥 · 캡만.
    private static func frontPosts(_ picture: CGImage?, _ ctx: inout GraphicsContext) {
        for side in 0...1 {
            var c = mirrored(ctx, side: side)
            c.clip(to: Path(frontPostStrip))
            if let picture {
                c.draw(image(picture), in: goalRect())
            } else {
                vectorFrontPost(&c)
                c.fill(Path(roundedRect: CGRect(x: -4, y: 196, width: 31, height: 6), cornerRadius: 3),
                       with: .color(Color(red: 0.91, green: 0.89, blue: 1)))
            }
        }
    }

    // MARK: 그림자

    private static func shadows(_ scene: GamesSoccerScene, _ ctx: inout GraphicsContext) {
        let p = scene.pose
        let r = Double(BumpSoccerConst.bodyR) / Double(BumpSoccerConst.unit)
        shadow(x: p.leftX, height: p.leftY - r, width: 15, &ctx)
        shadow(x: p.rightX, height: p.rightY - r, width: 15, &ctx)
        shadow(x: p.ballX, height: p.ballY - 8, width: 8, &ctx)
    }

    private static func shadow(x: Double, height: Double, width: CGFloat, _ ctx: inout GraphicsContext) {
        let k = CGFloat(max(0.35, 1 - height / 120))
        let rx = width * 1.15 * k, ry = 3.6 * k
        ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(x) - rx, y: 274 - ry, width: rx * 2, height: ry * 2)),
                 with: .color(Color(red: 0.12, green: 0.23, blue: 0.13).opacity(Double(0.5 * k))))
    }

    // MARK: 선수

    /// 몸 하나의 늘임(가로, 세로) — 골 먹음 납작 → 뽀잉 · 점프 늘임. 바닥 기준(맥과 같은 식).
    static func squash(side: Int, scene: GamesSoccerScene, airborne: Bool) -> (sx: CGFloat, sy: CGFloat) {
        if let goal = scene.goal, goal.scorer != side {
            let t = Double(goal.since)
            if t < 24 { return (1.30 - 0.10 * (1 - t / 24), 0.62 + 0.14 * (1 - t / 24)) }
            if t < 54 {
                let k = (t - 24) / 30
                let sy = k < 0.5 ? 0.62 + (1.12 - 0.62) * (k / 0.5) : 1.12 - 0.12 * ((k - 0.5) / 0.5)
                return (1 + (1 - sy) * 0.6, sy)
            }
            return (1, 1)
        }
        return airborne ? (0.96, 1.05) : (1, 1)
    }

    private static func drawPlayers(_ scene: GamesSoccerScene, _ players: GamesSoccerPlayers, _ ctx: inout GraphicsContext) {
        let p = scene.pose
        body(side: 1, x: p.rightX, y: p.rightY, kicking: scene.rightKicking, airborne: scene.rightAirborne,
             picture: players.opponent, tint: GamesSoccerInk.opponent, scene: scene, &ctx)
        body(side: 0, x: p.leftX, y: p.leftY, kicking: scene.leftKicking, airborne: scene.leftAirborne,
             picture: players.me, tint: GamesSoccerInk.me, scene: scene, &ctx)
    }

    private static func body(side: Int, x: Double, y: Double, kicking: Bool, airborne: Bool, picture: CGImage?, tint: Color,
                             scene: GamesSoccerScene, _ ctx: inout GraphicsContext) {
        let cx = CGFloat(x), cy = screenY(y)
        let box = aingBox
        var c = ctx
        c.translateBy(x: cx, y: cy)
        // 넣은 쪽은 통통 두 번(골 연출 동안).
        if let goal = scene.goal, goal.scorer == side, goal.since < 72 {
            let hop = abs(sin(Double(goal.since) / 36 * .pi * 2)) * 5
            c.translateBy(x: 0, y: -CGFloat(hop))
        }
        let s = squash(side: side, scene: scene, airborne: airborne)
        let bottom = box / 2 - 2
        c.translateBy(x: 0, y: bottom)
        c.scaleBy(x: s.sx, y: s.sy)
        c.translateBy(x: 0, y: -bottom)
        if kicking {
            // 차는 쪽으로 14° 기울임(바닥 근처를 축으로).
            let pivot = box / 2 - 3
            c.translateBy(x: 0, y: pivot)
            c.rotate(by: .degrees(side == 0 ? 14 : -14))
            c.translateBy(x: 0, y: -pivot)
        }
        if side == 1 { c.scaleBy(x: -1, y: 1) }
        let rect = CGRect(x: -box / 2, y: -box / 2, width: box, height: box)
        if let picture {
            c.draw(image(picture), in: rect)
        } else {
            vectorAing(tint: tint, &c)
        }
    }

    /// 그림 없는 아잉(타원 몸 · 눈 둘 · 볼터치 — 오른쪽을 봄).
    private static func vectorAing(tint: Color, _ c: inout GraphicsContext) {
        c.fill(Path(ellipseIn: CGRect(x: -17, y: -16, width: 34, height: 34)), with: .color(tint))
        c.fill(Path(ellipseIn: CGRect(x: -17, y: -16, width: 34, height: 14)), with: .color(.white.opacity(0.18)))
        for ex in [3.0, 11.0] {
            c.fill(Path(ellipseIn: CGRect(x: ex - 2.4, y: -4, width: 4.8, height: 6)), with: .color(Color(red: 0.15, green: 0.12, blue: 0.25)))
            c.fill(Path(ellipseIn: CGRect(x: ex - 1, y: -3.2, width: 1.8, height: 1.8)), with: .color(.white))
        }
        c.fill(Path(ellipseIn: CGRect(x: 10, y: 4, width: 6, height: 3)), with: .color(Color(red: 1, green: 0.55, blue: 0.65).opacity(0.7)))
    }

    // MARK: 공

    private static func ballTrail(_ scene: GamesSoccerScene, _ ctx: inout GraphicsContext) {
        let speed = (scene.ballVX * scene.ballVX + scene.ballVY * scene.ballVY).squareRoot()
        guard speed > 300, scene.phase == .live else { return }
        let ux = scene.ballVX / speed, uy = -scene.ballVY / speed
        let bx = CGFloat(scene.pose.ballX), by = screenY(scene.pose.ballY)
        for (dist, r, o) in [(23.0, 4.2, 0.26), (16.0, 5.2, 0.42), (8.5, 6.4, 0.6)] {
            let x = bx - CGFloat(ux * dist), y = by - CGFloat(uy * dist)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(o)))
        }
    }

    private static func ball(_ scene: GamesSoccerScene, _ picture: CGImage?, _ ctx: inout GraphicsContext) {
        let d = ballDiameter
        let bx = CGFloat(scene.pose.ballX), by = screenY(scene.pose.ballY)
        var c = ctx
        c.translateBy(x: bx, y: by)
        var spin = c
        // 무늬만 돈다(굴러간 거리 → 각도) · 빛은 늘 왼쪽 위.
        spin.rotate(by: .degrees(scene.pose.ballX / (Double.pi * Double(d)) * 360))
        let rect = CGRect(x: -d / 2, y: -d / 2, width: d, height: d)
        if let picture {
            spin.draw(image(picture), in: rect)
        } else {
            vectorBall(&spin, d: d)
        }
        c.fill(Path(ellipseIn: rect.insetBy(dx: 0.4, dy: 0.4)),
               with: .radialGradient(Gradient(stops: [.init(color: .white.opacity(0.42), location: 0),
                                                     .init(color: .white.opacity(0), location: 0.35),
                                                     .init(color: Color(red: 0.17, green: 0.14, blue: 0.36).opacity(0), location: 0.78),
                                                     .init(color: Color(red: 0.17, green: 0.14, blue: 0.36).opacity(0.30), location: 1)]),
                                     center: CGPoint(x: -d * 0.16, y: -d * 0.22), startRadius: 0, endRadius: d * 0.75))
    }

    static func vectorBall(_ c: inout GraphicsContext, d: CGFloat) {
        let r = d / 2
        c.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: d, height: d)), with: .color(Color(red: 0.97, green: 0.96, blue: 1)))
        var pent = Path()
        for k in 0..<5 {
            let a = (-90.0 + 72.0 * Double(k)) * .pi / 180
            let pt = CGPoint(x: CGFloat(cos(a)) * r * 0.38, y: CGFloat(sin(a)) * r * 0.38)
            if k == 0 { pent.move(to: pt) } else { pent.addLine(to: pt) }
        }
        pent.closeSubpath()
        c.fill(pent, with: .color(Color(red: 0.29, green: 0.31, blue: 0.42)))
        c.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: d, height: d)), with: .color(Color(red: 0.29, green: 0.31, blue: 0.42).opacity(0.6)),
                 lineWidth: 0.8)
    }

    // MARK: 효과(차기 번쩍 · 머리 받기 고리 · 밀치기 별)

    private static func effects(_ scene: GamesSoccerScene, _ sprites: GamesSoccerSprites, _ ctx: inout GraphicsContext) {
        for fx in scene.effects {
            let x = CGFloat(fx.x), y = screenY(fx.y)
            switch fx.kind {
            case .kick:
                place(sprites.kick, aspect: 119.0 / 128.0, width: 24, at: CGPoint(x: x, y: y), rotation: 0, &ctx) { c, rect in
                    var burst = Path()
                    for k in 0..<8 {
                        let a = Double(k) * .pi / 4
                        burst.move(to: CGPoint(x: rect.midX + CGFloat(cos(a)) * 4, y: rect.midY + CGFloat(sin(a)) * 4))
                        burst.addLine(to: CGPoint(x: rect.midX + CGFloat(cos(a)) * 10, y: rect.midY + CGFloat(sin(a)) * 10))
                    }
                    c.stroke(burst, with: .color(Color(red: 1, green: 0.9, blue: 0.4)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            case .pong:
                // 고리는 공이 나간 쪽으로 기울인다(화면 y 는 아래로 + — 각도 부호를 뒤집는다).
                let ring = CGPoint(x: 0.665, y: 0.497)
                place(sprites.pong, aspect: 88.0 / 128.0, width: 28, at: CGPoint(x: x, y: y), rotation: -fx.degrees,
                      anchor: ring, &ctx) { c, rect in
                    let center = CGPoint(x: rect.minX + rect.width * ring.x, y: rect.minY + rect.height * ring.y)
                    c.stroke(Path(ellipseIn: CGRect(x: center.x - 8.5, y: center.y - 8.5, width: 17, height: 17)),
                             with: .color(.white.opacity(0.85)), lineWidth: 1.6)
                    c.stroke(Path(ellipseIn: CGRect(x: center.x - 13, y: center.y - 13, width: 26, height: 26)),
                             with: .color(Color(red: 1, green: 0.95, blue: 0.7).opacity(0.5)), lineWidth: 1)
                }
            case .knock:
                place(sprites.dizzy, aspect: 82.0 / 128.0, width: 30, at: CGPoint(x: x, y: y - 8), rotation: 0, &ctx) { c, rect in
                    starTriplet(in: rect, &c)
                }
            }
        }
    }

    private static func starTriplet(in rect: CGRect, _ c: inout GraphicsContext) {
        for (i, dx) in [-9.0, 0.0, 9.0].enumerated() {
            let center = CGPoint(x: rect.midX + CGFloat(dx), y: rect.midY + (i == 1 ? -3 : 1))
            c.draw(Text("✦").font(.system(size: 8, weight: .bold)).foregroundColor(Color(red: 1, green: 0.86, blue: 0.35)),
                   at: center, anchor: .center)
        }
    }

    /// 그림 하나를 (x, y) 에 놓는다(가운데 또는 `anchor` 비율 점). 그림이 없으면 `fallback` 이 같은 사각형에 그린다.
    private static func place(_ picture: CGImage?, aspect: Double, width: CGFloat, at point: CGPoint, rotation: Double,
                              anchor: CGPoint = CGPoint(x: 0.5, y: 0.5), _ ctx: inout GraphicsContext,
                              fallback: (inout GraphicsContext, CGRect) -> Void) {
        let h = width * CGFloat(aspect)
        var c = ctx
        c.translateBy(x: point.x, y: point.y)
        if rotation != 0 { c.rotate(by: .degrees(rotation)) }
        let rect = CGRect(x: -width * anchor.x, y: -h * anchor.y, width: width, height: h)
        if let picture {
            c.draw(image(picture), in: rect)
        } else {
            fallback(&c, rect)
        }
    }

    // MARK: 골! · 연장! · 시작!

    private static func goalShow(_ scene: GamesSoccerScene, _ sprites: GamesSoccerSprites, _ ctx: inout GraphicsContext) {
        guard let goal = scene.goal, scene.result == nil else { return }
        // 먹은 쪽 머리 위 별 · '뽀잉!'(납작에서 튀어 오르는 순간부터).
        let conceded = 1 - goal.scorer
        let cx = CGFloat(conceded == 0 ? scene.pose.leftX : scene.pose.rightX)
        let cy = screenY(conceded == 0 ? scene.pose.leftY : scene.pose.rightY)
        if goal.since < 60 {
            place(sprites.dizzy, aspect: 82.0 / 128.0, width: 30, at: CGPoint(x: cx, y: cy - 20), rotation: 0, &ctx) { c, rect in
                starTriplet(in: rect, &c)
            }
        }
        if goal.since >= 24 && goal.since < 80 {
            pop(BumpSoccerPracticeText.boing, size: 12.5, at: CGPoint(x: cx - 4, y: cy - 36), &ctx)
        }
        // 가운데 폭죽 + '골!'(자책골이면 '자책골!'). 처음 10걸음은 크기만 자란다(불투명도는 그대로).
        let grow = min(1, 0.7 + 0.3 * Double(goal.since) / 10)
        let w = 132 * CGFloat(grow)
        place(sprites.goalBurst, aspect: 1, width: w, at: CGPoint(x: 146, y: 142), rotation: 0, &ctx) { c, rect in
            let colors = [GamesSoccerInk.me, GamesSoccerInk.opponent, Color(red: 1, green: 0.88, blue: 0.45), GamesSoccerInk.popFill]
            for k in 0..<16 {
                let a = Double(k) / 16 * 2 * .pi
                let r = rect.width * 0.40
                let p = CGPoint(x: rect.midX + CGFloat(cos(a)) * r, y: rect.midY + CGFloat(sin(a)) * r)
                let d: CGFloat = k % 2 == 0 ? 7 : 5
                c.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(colors[k % 4]))
            }
        }
        let text = goal.own ? BumpSoccerPracticeText.ownGoal : BumpSoccerPracticeText.goal
        pop(text, size: goal.own ? 24 : 30 * CGFloat(grow), at: CGPoint(x: 146, y: 142 + 4), &ctx)
    }

    /// 판 위 글자 효과 하나의 말투: 둥근 굵은 글꼴 · 크림 채움 · 굵은 연보라 테 · 아래 입술(단색 — 짧은 글자 그라데이션 금지).
    static func pop(_ text: String, size: CGFloat, at point: CGPoint, _ ctx: inout GraphicsContext) {
        let font = Font.system(size: size, weight: .heavy, design: .rounded)
        let lip = ctx.resolve(Text(text).font(font).foregroundColor(GamesSoccerInk.popLip))
        let rim = ctx.resolve(Text(text).font(font).foregroundColor(GamesSoccerInk.popStroke))
        let face = ctx.resolve(Text(text).font(font).foregroundColor(GamesSoccerInk.popFill))
        let sw = max(1.6, size * 0.085)
        let lipY = size * 0.07
        for k in 0..<8 {
            let a = Double(k) * .pi / 4
            ctx.draw(lip, at: CGPoint(x: point.x + CGFloat(cos(a)) * sw, y: point.y + lipY + CGFloat(sin(a)) * sw), anchor: .center)
        }
        for k in 0..<8 {
            let a = Double(k) * .pi / 4
            ctx.draw(rim, at: CGPoint(x: point.x + CGFloat(cos(a)) * sw, y: point.y + CGFloat(sin(a)) * sw), anchor: .center)
        }
        ctx.draw(face, at: point, anchor: .center)
    }

    // MARK: 머리 띠(점수판 · 알약 · 시계)

    private static func header(_ scene: GamesSoccerScene, _ board: CGImage?, _ ctx: inout GraphicsContext) {
        let bw = boardWidth
        let bh = bw * 117 / 420
        let bx = 146 - bw / 2, by: CGFloat = 2
        let boardRect = CGRect(x: bx, y: by, width: bw, height: bh)
        if let board {
            ctx.draw(image(board), in: boardRect)
        } else {
            ctx.fill(Path(roundedRect: boardRect, cornerRadius: 10), with: .color(Color(red: 0.98, green: 0.96, blue: 1)))
            ctx.stroke(Path(roundedRect: boardRect, cornerRadius: 10), with: .color(GamesSoccerInk.me), lineWidth: 1.4)
            ctx.fill(Path(roundedRect: boardRect.insetBy(dx: 6, dy: 5), cornerRadius: 7), with: .color(Color(red: 0.08, green: 0.08, blue: 0.16)))
        }
        let cy = by + bh * (boardScreen.top + boardScreen.bottom) / 2
        for (dx, color) in [(-33.0, GamesSoccerInk.me), (33.0, GamesSoccerInk.opponent)] {
            let r: CGFloat = 4.4
            let rect = CGRect(x: 146 + CGFloat(dx) - r, y: cy - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(color))
            ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.6)), lineWidth: 0.8)
        }
        let num = Font.system(size: 18, weight: .heavy, design: .rounded)
        let mine = scene.scoreUnknown ? "—" : "\(scene.myGoals)"
        let theirs = scene.scoreUnknown ? "—" : "\(scene.theirGoals)"
        ctx.draw(Text(mine).font(num).foregroundColor(.white), at: CGPoint(x: 146 - 11, y: cy), anchor: .center)
        ctx.draw(Text(":").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(0.55)),
                 at: CGPoint(x: 146, y: cy - 1), anchor: .center)
        ctx.draw(Text(theirs).font(num).foregroundColor(.white), at: CGPoint(x: 146 + 11, y: cy), anchor: .center)
        if !scene.chipText.isEmpty {
            chip(scene.chipText, x: 6, width: chipWidth(scene.chipText, size: 10), fontSize: 10, ink: GamesSoccerInk.ink, &ctx)
        }
        let clock = scene.scoreUnknown ? "—" : scene.clockText
        let cw: CGFloat = scene.clockIsGolden && !scene.scoreUnknown ? 62 : 40
        chip(clock, x: 286 - cw, width: cw, fontSize: 11.5,
             ink: scene.clockIsGolden && !scene.scoreUnknown ? GamesSoccerInk.golden : GamesSoccerInk.ink, monospaced: true, &ctx)
    }

    static func chipWidth(_ text: String, size: CGFloat) -> CGFloat {
        // 한글 한 자 ≈ 글자 크기 · 그 밖 ≈ 0.55배 + 양옆 여백 14(시안 '연습 · 보통' = 66).
        let width = text.unicodeScalars.reduce(CGFloat(0)) { acc, s in
            acc + (s.value >= 0xAC00 && s.value <= 0xD7A3 ? size : size * 0.55)
        }
        return (width + 14).rounded()
    }

    /// 장난감 칩(크림 · 연보라 테 · 아래 입술). 머리 띠 높이 18.
    private static func chip(_ text: String, x: CGFloat, width: CGFloat, fontSize: CGFloat, ink: Color, monospaced: Bool = false,
                             _ ctx: inout GraphicsContext) {
        let rect = CGRect(x: x, y: 8, width: width, height: 18)
        let shape = Path(roundedRect: rect, cornerRadius: 9)
        ctx.fill(Path(roundedRect: rect.offsetBy(dx: 0, dy: 1.6), cornerRadius: 9),
                 with: .color(Color(red: 0.56, green: 0.47, blue: 0.88).opacity(0.55)))
        ctx.fill(shape, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.93, green: 0.90, blue: 1)]),
                                              startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
        ctx.stroke(shape, with: .color(Color(red: 0.80, green: 0.74, blue: 1)), lineWidth: 0.8)
        ctx.fill(Path(roundedRect: CGRect(x: rect.minX + 7, y: rect.minY + 1.6, width: rect.width - 14, height: 4), cornerRadius: 2),
                 with: .color(.white.opacity(0.8)))
        var font = Font.system(size: fontSize, weight: .heavy, design: .rounded)
        if monospaced { font = font.monospacedDigit() }
        ctx.draw(Text(text).font(font).foregroundColor(ink), at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }

    // MARK: 나 ▼ · 시작 연출 · 연장 · 3-2-1

    private static func overlays(_ scene: GamesSoccerScene, _ ctx: inout GraphicsContext) {
        if scene.showsMeMarker, scene.result == nil {
            let x = CGFloat(scene.pose.leftX)
            let top = screenY(scene.pose.leftY) - aingBox / 2 - 4
            ctx.draw(Text(BumpSoccerPracticeText.meShort).font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundColor(GamesSoccerInk.me),
                     at: CGPoint(x: x, y: top - 13), anchor: .center)
            var tri = Path()
            tri.move(to: CGPoint(x: x - 4.5, y: top - 6)); tri.addLine(to: CGPoint(x: x + 4.5, y: top - 6))
            tri.addLine(to: CGPoint(x: x, y: top)); tri.closeSubpath()
            ctx.fill(tri, with: .color(GamesSoccerInk.me))
        }
        if scene.phase == .intro, scene.result == nil {
            let elapsed = scene.introTicks - scene.phaseLeft
            if scene.phaseLeft <= 60 {
                pop(BumpSoccerPracticeText.start, size: 26, at: CGPoint(x: 146, y: 140), &ctx)
            } else if !scene.introCaption.isEmpty, elapsed >= 0 {
                ctx.draw(Text(scene.introCaption).font(.system(size: 10.5, weight: .bold)).foregroundColor(.white.opacity(0.9)),
                         at: CGPoint(x: 146, y: 290), anchor: .center)
            }
        }
        if scene.goldenSince != nil, scene.result == nil {
            pop(BumpSoccerPracticeText.golden, size: 26, at: CGPoint(x: 146, y: 140), &ctx)
        }
        if let digit = scene.countdownDigit, scene.result == nil {
            ctx.fill(Path(CGRect(origin: .zero, size: logicalSize)), with: .color(GamesSoccerInk.dim.opacity(0.45)))
            pop("\(digit)", size: 72, at: CGPoint(x: 146, y: 150), &ctx)
        }
    }

    // MARK: 결과 카드(시안 result_card — 점수가 주인공)

    private static func resultCard(_ result: GamesSoccerScene.Result, _ burst: CGImage?, _ players: GamesSoccerPlayers,
                                   _ ctx: inout GraphicsContext) {
        ctx.fill(Path(CGRect(origin: .zero, size: logicalSize)), with: .color(GamesSoccerInk.dim.opacity(0.62)))
        // 점수 줄을 숨기는 카드(1:1 준비 안 함 · 느린 연결)는 그 줄(점수 · 이름표 60pt)만큼 낮다 — 숨긴 자리가 빈칸으로 남지 않게
        // (12-08 · 맥 d1404e8c 와 같다 · 높이 112 는 세 기기 같은 값). 자리 차례(머리 글 → 사유 → 줄 → 아랫줄) · 글은 같고, 스티커만 작게(40) 머리 글 줄 오른쪽에
        // 선다(사유 두 줄 칸과 겹치지 않게). 카드 가운데는 그대로.
        let compact = result.hidesScore
        let x: CGFloat = 22, w: CGFloat = 248, h: CGFloat = compact ? resultCompactHeight : resultHeight
        let top: CGFloat = resultCenterY - h / 2
        if result.outcome == .win, result.headline == nil, let burst {
            var crown = ctx
            crown.clip(to: Path(CGRect(x: 0, y: 38, width: 292, height: top + 7 - 38)))
            let bw: CGFloat = 216
            crown.draw(image(burst), in: CGRect(x: 146 - bw / 2, y: top + 10 - bw / 2, width: bw, height: bw))
        }
        let outer = CGRect(x: x, y: top, width: w, height: h)
        ctx.fill(Path(roundedRect: outer.offsetBy(dx: 0, dy: 4), cornerRadius: 16), with: .color(Color(red: 0.04, green: 0.05, blue: 0.12).opacity(0.35)))
        ctx.fill(Path(roundedRect: outer, cornerRadius: 16),
                 with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.99, blue: 0.97), Color(red: 0.96, green: 0.94, blue: 1),
                                                         Color(red: 0.89, green: 0.85, blue: 1)]),
                                       startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + h)))
        ctx.stroke(Path(roundedRect: outer, cornerRadius: 16), with: .color(GamesSoccerInk.me), lineWidth: 1.2)
        ctx.fill(Path(roundedRect: outer.insetBy(dx: 5, dy: 5), cornerRadius: 12), with: .color(GamesSoccerInk.navy))
        let tint: Color = switch result.outcome {
        case .win: GamesSoccerInk.win
        case .loss: GamesSoccerInk.loss
        case .draw: GamesSoccerInk.draw
        }
        ctx.draw(Text(result.headline ?? BumpSoccerNoticeText.headline(result.outcome)).font(.system(size: 21, weight: .heavy))
                    .foregroundColor(result.headline == nil ? tint : GamesSoccerInk.draw),
                 at: CGPoint(x: x + 20, y: top + 35), anchor: .leading)
        if !result.reason.isEmpty {
            // 끝 사유는 길 수 있다(끊김 · 무효 — '판이 무효가 되어 판돈을 돌려받았어요'). 카드 안쪽 폭(이모티콘 왼쪽)에서 두 줄까지 접는다.
            let reason = ctx.resolve(Text(result.reason).font(.system(size: 11.5, weight: .semibold)).foregroundColor(.white.opacity(0.72)))
            let box = reason.measure(in: CGSize(width: w - 40, height: 40))
            ctx.draw(reason, in: CGRect(x: x + 20, y: top + 52, width: w - 40, height: max(16, min(box.height, 32))))
        }
        if !result.hidesScore {
            let nx = x + 44
            let big = Font.system(size: 40, weight: .heavy, design: .rounded)
            let mineText = result.scoreUnknown ? BumpSoccerDuelText.unknownScore : "\(result.mine)"
            let theirsText = result.scoreUnknown ? BumpSoccerDuelText.unknownScore : "\(result.theirs)"
            ctx.draw(Text(mineText).font(big).foregroundColor(GamesSoccerInk.me), at: CGPoint(x: nx, y: top + 104), anchor: .center)
            ctx.draw(Text(":").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(0.45)),
                     at: CGPoint(x: nx + 34, y: top + 102), anchor: .center)
            ctx.draw(Text(theirsText).font(big).foregroundColor(GamesSoccerInk.opponent), at: CGPoint(x: nx + 68, y: top + 104),
                     anchor: .center)
            let small = Font.system(size: 10.5, weight: .bold)
            ctx.draw(Text(BumpSoccerPracticeText.meShort).font(small).foregroundColor(.white.opacity(0.6)),
                     at: CGPoint(x: nx, y: top + 130), anchor: .center)
            ctx.draw(Text(result.theirsCaption ?? BumpSoccerPracticeText.opponentShort).font(small).foregroundColor(.white.opacity(0.6)),
                     at: CGPoint(x: nx + 68, y: top + 130), anchor: .center)
        }
        let stickerRect = compact ? CGRect(x: x + w - 60, y: top + 11, width: 40, height: 40)
                                  : CGRect(x: x + w - 84, y: top + 62, width: 60, height: 60)
        if let sticker = players.stickers[result.outcome], result.headline == nil {
            ctx.draw(image(sticker), in: stickerRect)
        }
        let rule = top + h - 30
        ctx.fill(Path(CGRect(x: x + 16, y: rule, width: w - 32, height: 1)), with: .color(.white.opacity(0.10)))
        ctx.draw(Text(result.footnote).font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.75)),
                 at: CGPoint(x: x + 20, y: rule + 15), anchor: .leading)
    }

    /// 결과 카드 높이 · 점수 줄 숨긴 카드 높이(점수 줄 60 뺌 — 세 기기 같은 112 · 맥 `BumpSoccerPainter` · 안드로이드 값, 12-08 게임 추가 ②)
    /// · 카드 가운데 y(두 카드 같다 — 시험이 잰다).
    package static let resultHeight: CGFloat = 172
    package static let resultCompactHeight: CGFloat = 112
    package static let resultCenterY: CGFloat = 76 + 172 / 2
}
