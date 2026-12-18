import AppKit
import SwiftUI
import CheckCore

// MARK: - 아잉 언덕 드라이브 (2026-12-06) — 잎 뷰
//
// 미니게임 다섯째. 규칙·물리는 `HillGame`(코어 · 정수 Q24 · 1/120초 걸음)에 있고, 이 파일에는 **틀**만 있다 — 프레임 루프 ·
// 입력 · 그림(SwiftUI `Canvas` 한 장 — 3D 아님) · 시작/결과 카드. 허브(미니게임 창)는 `MiniGameHost` 와 `MiniGameInput` 만
// 건네고 이 뷰는 그 둘 말고는 아무것도 읽지 않는다(플래피 · 타이밍 바 · 테트리스 · 길건너와 **같은 계약** — MiniGame.swift 머리 주석).
//
// 정본: `.claude/minigames-1206/hill/SPEC-v0.1.md`(§2 규칙 · §4 그림 · §5.2 카메라) · 시안 `mock/mac.png`(대표 #d_BUsrA9tavC4Q
// "시안과 추천대로"). 시안의 '새' 딱지는 넣지 않는다(이 갈래 과제 원문).
//
// ── 프레임 루프 ──────────────────────────────────────────────────────────────────────────
// 다른 게임과 같은 `TimelineView(.animation(paused:))` 하나다 — 진행 중(running · 끝 연출 over)일 때만 돌고, 시작 전 · 결과 ·
// 허브의 정지 뒤엔 멈춘다(유휴 0%). 시간은 **정수 단위로만** 엔진에 들어간다: 프레임 사이 나노초 → `HillGame.units(nanoseconds:)`
// (1/120,000초 단위) → `advance(units:)` 가 쌓아 1,000 단위마다 한 걸음(설계서 §3.1 — 세 기기가 같은 걸음을 밟는다).
// 그림은 직전 걸음 자세와 지금 자세를 `interpolationPermille` 로 섞는다(주사율이 120 의 약수가 아니어도 차가 떨지 않게).
// 프레임 상한은 `MiniGameFrameRate` 한 곳에서만 나온다(리터럴 상한을 적지 마라 — game-frame-rate-judder).
//
// ── 입력 ─────────────────────────────────────────────────────────────────────────────────
// 가속(→·D) · 브레이크(←·A)는 **누르고 있기**다(`input.gasHeld/brakeHeld` — 허브의 키 모니터 · `MiniGameKeyLatch`). 시작 전이면
// 누르는 순간 출발하고(엔진 `setControls`), 그 직전에 오늘 코스(서울 날짜 씨앗)로 갈아 끼운다(§2.6). 클릭 · 스페이스는
// `action()`(시작 · [다시]). 놓는 쪽은 **얼어 있어도** 엔진에 옮긴다 — 정지 중 뗀 손가락이 재개 뒤에 밟힌 채 남지 않게.
//
// ⚠️ 여기에 SwiftUI 반복 애니메이션 · 흐림 필터 · 층 그리기를 넣지 마라(플래피 v0.2.48 의 교훈 — 창을 닫아도 컴포지터가 돈다,
// 60Hz 에서 캔버스 전체를 흐리면 통합 GPU 에서 프레임이 깨진다). 부드러운 빛은 전부 방사 그라디언트다.

struct HillGameView: View {
    let host: MiniGameHost
    let input: MiniGameInput

    @State private var game: HillGame
    @State private var lastTick: Date?
    /// 마지막으로 꺼낸 사건 번호. 엔진의 번호는 [다시]에도 이어 가므로(`HillGame.restart`) **되돌리지 않는다**.
    @State private var lastSeq: Int
    /// "커피 가득!" 팝(줍는 걸음 · 일련번호). `HillHUD.coffeePopTicks` 동안 보인다.
    @State private var coffeePop: HillCoffeePop?
    /// 이 판을 시작할 때의 최고 — 결과 카드의 "새 기록!" 판정은 이 값과 잰다. 끝난 판이 올라가면 허브의 최고가 그 점수로
    /// 바뀌므로(`raiseMiniGameBest`) 결과 카드가 그 값과 재면 언제나 "최고 N" 이 된다.
    @State private var bestAtStart: Int

    init(host: MiniGameHost, input: MiniGameInput, initialGame: HillGame? = nil, coffeePop: HillCoffeePop? = nil) {
        self.host = host
        self.input = input
        // 시작 전 화면에도 오늘 코스를 깐다. 출발하는 순간 다시 한 번 오늘 날짜로 맞춘다(창을 자정 전에 열어 둔 경우).
        let start = initialGame ?? HillGame(seed: HillCourse.seed(for: Date()), course: HillCourse.current)
        _game = State(initialValue: start)
        _lastSeq = State(initialValue: start.eventCount)
        _coffeePop = State(initialValue: coffeePop)
        _bestAtStart = State(initialValue: host.bestScore)
    }

    var body: some View {
        // 프레임 상한은 **화면 주사율에서 온다**(`MiniGameFrameRate` — 리터럴 상한 금지, 소스 계약이 막는다).
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: host.refreshHz),
                                paused: !game.isPlaying || host.isPaused)) { context in
            canvas
                .onChange(of: context.date) { _, now in tick(now) }
        }
        .onChange(of: input.actionCount) { _, _ in act { $0.action() } }
        .onChange(of: input.gasHeld) { _, _ in applyPedals() }
        .onChange(of: input.brakeHeld) { _, _ in applyPedals() }
        // 재개 순간 눌림을 다시 맞춘다(정지 동안 허브가 둘 다 놓았다 — 그 값이 엔진에 있어야 한다).
        .onChange(of: host.isPaused) { _, paused in if !paused { applyPedals() } }
        .onChange(of: host.interruptToken) { _, _ in
            game.interrupt()
            drainEvents()
        }
        .onChange(of: game.isPlaying) { _, playing in
            if playing {
                bestAtStart = host.bestScore
                // 지난 판의 팝을 버린다 — 걸음 수는 판마다 0 부터라, 남겨 두면 새 판의 같은 걸음에서 "커피 가득!" 이 다시 뜬다.
                coffeePop = nil
            }
            host.onPlayingChanged(playing)
        }
        // 진행 중 점수(= 간 거리)를 허브의 장부에 알린다 — 칩 전환 · 창 닫기처럼 이 뷰가 토큰을 못 보고 사라지는 접기에서도
        // 정지 카드가 약속한 "지금까지 간 거리가 점수로 기록돼요" 가 지켜지게(`WorkTimerStore.settleMiniGameLiveRound`).
        .onChange(of: game.score) { _, score in host.onScoreChanged(score) }
        .onChange(of: game.phase) { old, new in
            // 결과 확정은 판마다 한 번 — running/over → result 전이가 그 순간이다(interrupt 포함).
            if new == .result, old != .result { host.onFinished(game.score) }
        }
    }

    /// 입력 하나. 정지 중엔 허브가 입력을 안 올리지만(스크림) 한 번 더 막는다 — 얼어 있는 판이 움직이면 정지가 아니다.
    private func act(_ change: (inout HillGame) -> Void) {
        guard !host.isPaused else { return }
        let wasPlaying = game.isPlaying
        // 출발하는 순간의 서울 날짜가 그 판의 코스다(§2.6). 시작 전에만 듣는다(엔진 `setCourseSeed`) — 판 중 · 결과에선 아무 일도 없다.
        if game.phase == .ready { game.setCourseSeed(HillCourse.seed(for: Date())) }
        change(&game)
        // 새 판 첫 프레임은 정지해 있던 동안의 시간을 물려받지 않는다.
        if !wasPlaying, game.isPlaying { lastTick = nil }
        drainEvents()
    }

    /// 허브의 페달 눌림을 엔진에 옮긴다. **놓는 쪽은 얼어 있어도 옮긴다** — 정지 · 창 키 잃음에서 허브가 둘 다 놓는데(출구 ⑦·⑩)
    /// 여기서 `isPaused` 로 통째로 막으면 엔진은 밟힌 채 얼고, 재개하는 순간 손을 뗀 차가 혼자 달린다.
    private func applyPedals() {
        if host.isPaused {
            let gas = game.gasHeld && input.gasHeld
            let brake = game.brakeHeld && input.brakeHeld
            if gas != game.gasHeld || brake != game.brakeHeld { game.setControls(gas: gas, brake: brake) }
            return
        }
        let gas = input.gasHeld
        let brake = input.brakeHeld
        act { $0.setControls(gas: gas, brake: brake) }
    }

    private func tick(_ now: Date) {
        // 프로브는 가드 **앞**이다 — 재는 것이 "프레임 루프가 돌았는가"다(플래피와 같은 규약).
        MiniGameFrameProbe.note()
        guard game.isPlaying, !host.isPaused else { lastTick = nil; return }
        defer { lastTick = now }
        guard let last = lastTick else { return }
        let nanoseconds = Int64((now.timeIntervalSince(last) * 1_000_000_000).rounded())
        game.advance(units: HillGame.units(nanoseconds: nanoseconds))
        drainEvents()
    }

    /// 엔진 사건을 꺼내 화면 효과로 옮긴다(커피 팝). "앗!" · 끝 말풍선은 사건이 아니라 상태(`phase` · `endReason`)에서 바로 그린다 —
    /// 사건은 놓쳐도(정지 중 · 다른 판) 상태는 안 놓친다.
    private func drainEvents() {
        let fresh = game.events(after: lastSeq)
        guard let newest = fresh.last else { return }
        for event in fresh {
            if case .coffee = event.kind {
                coffeePop = HillCoffeePop(serial: event.seq, tick: event.tick)
            } else if let line = HillStuntText.pop(event.kind) {
                let tint: HillRGB
                if case .flip = event.kind { tint = HillDrawing.fuel } else { tint = HillRGB(hex: 0xFFFFFF) }
                coffeePop = HillCoffeePop(serial: event.seq, tick: event.tick, text: line, tint: tint)
            }
        }
        lastSeq = newest.seq
    }

    // MARK: 그림

    private var canvas: some View {
        // 아잉이 옆모습은 **아잉 고정**이다(사용자 지시 2026-09-13 — 미니게임은 착용 캐릭터를 쓰지 않는다). 옆모습을 못 구우면
        // (메탈 없는 헤드리스 등) 정면 PNG 로 내려가고 게임은 계속된다 — 두 줄 다 `characterID:` 를 명시한다(FlappyMascot 주석).
        let source = MiniGameMascot.sideProfile()
            ?? CheckMascotAssets.image(for: .neutral, characterID: CharacterCatalog.builtInAingID)
        let mascot = source.map { Image(nsImage: $0).interpolation(.high) }
        let snapshot = game
        let best = host.bestScore
        let reduceMotion = host.reduceMotion
        return ZStack {
            Canvas(rendersAsynchronously: false) { context, size in
                HillDrawing.draw(&context, size: size, game: snapshot, bestScore: best, reduceMotion: reduceMotion, mascot: mascot)
            }
            HillOverlay(game: game, bestAtStart: bestAtStart, coffeePop: coffeePop, reduceMotion: host.reduceMotion)
        }
        // 모서리만 창 모양대로 잘라 낸다(플래피 · 길건너와 같은 10pt).
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// "커피 가득!" 팝 하나(사건 번호 · 그 걸음).
struct HillCoffeePop: Equatable {
    let serial: Int
    let tick: Int
    /// 뜨는 말 · 색. 커피 줍기 "커피 가득!"(노랑) · 묘기 코스 "한 바퀴! 커피 +20%"(초록) · "더 빨리!"(흰색).
    var text: String = "커피 가득!"
    var tint: HillRGB = HillRGB(hex: 0xFFE8A8)
}

// MARK: - 색

/// sRGB 세 값(0…1). 무대 사이 30 m 섞기를 **색 값으로** 하려고 둔다 — 두 장을 겹쳐 그리면 반투명 층이 겹쳐 능선이 비친다.
struct HillRGB: Equatable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(hex: UInt32) {
        self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    /// SwiftUI 색 → sRGB 세 값(무대 색은 전부 `Color(red:green:blue:)` 라 sRGB 다).
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent))
    }

    func mixed(_ other: HillRGB, _ t: Double) -> HillRGB {
        HillRGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
    func color(_ opacity: Double) -> Color { Color(.sRGB, red: r, green: g, blue: b, opacity: opacity) }
}

/// 언덕 판 한 장의 색 — 하늘 무대(`MiniGameStage` 다섯)에서 온다. 땅도 무대를 따른다: 흙 = `structureDeep`, 흙 윗결 =
/// `structureDeepLit`, 풀 띠 = `structure`, 풀 빛 = `structureEdge` — 한낮이면 설계서 §4 의 `#1C4A30` · `#45B87A` · `#8AF0BF`
/// 그대로이고, 밤이면 시안 `mac.png` 의 푸른 땅이다.
struct HillPalette: Equatable, Sendable {
    var skyTop: HillRGB
    var skyBottom: HillRGB
    var far: HillRGB
    var near: HillRGB
    var dirt: HillRGB
    var dirtLit: HillRGB
    var grass: HillRGB
    var grassLight: HillRGB
    var glow: HillRGB
    var stars: Double
    /// 무대 번호(섞는 중이면 소수 — 해 · 달 · 구름의 불투명도를 가른다).
    var stageIndex: Double

    init(stage: MiniGameStage) {
        skyTop = HillRGB(stage.skyTop)
        skyBottom = HillRGB(stage.skyBottom)
        far = HillRGB(stage.far)
        near = HillRGB(stage.near)
        dirt = HillRGB(stage.structureDeep)
        dirtLit = HillRGB(stage.structureDeepLit)
        grass = HillRGB(stage.structure)
        grassLight = HillRGB(stage.structureEdge)
        glow = HillRGB(stage.glow)
        stars = Double(stage.starCount)
        stageIndex = Double(stage.id)
    }

    func mixed(_ o: HillPalette, _ t: Double) -> HillPalette {
        var m = self
        m.skyTop = skyTop.mixed(o.skyTop, t)
        m.skyBottom = skyBottom.mixed(o.skyBottom, t)
        m.far = far.mixed(o.far, t)
        m.near = near.mixed(o.near, t)
        m.dirt = dirt.mixed(o.dirt, t)
        m.dirtLit = dirtLit.mixed(o.dirtLit, t)
        m.grass = grass.mixed(o.grass, t)
        m.grassLight = grassLight.mixed(o.grassLight, t)
        m.glow = glow.mixed(o.glow, t)
        m.stars = stars + (o.stars - stars) * t
        m.stageIndex = stageIndex + (o.stageIndex - stageIndex) * t
        return m
    }

    /// 다섯 무대의 색(한 번만 푼다 — 프레임마다 NSColor 를 만들지 않게).
    static let stages: [HillPalette] = MiniGameStage.all.map(HillPalette.init(stage:))

    /// 거리 m 의 하늘: `HillGame.skyThresholdMeters`(0 · 250 · 800 · 1,600 · 2,800) 에서 다음 무대로 넘어가며
    /// `skyBlendMeters`(30 m) 동안 섞는다(§2.7 — 250 m 에서 섞기 시작해 280 m 에 한낮이 다 된다).
    static func forDistance(_ meters: Double) -> HillPalette {
        let thresholds = HillGame.skyThresholdMeters
        let blend = Double(HillGame.skyBlendMeters)
        var index = 0
        for (i, threshold) in thresholds.enumerated() where meters >= Double(threshold) { index = i }
        index = min(index, stages.count - 1)
        let into = meters - Double(thresholds[index])
        if index > 0, into < blend {
            return stages[index - 1].mixed(stages[index], max(0, into) / blend)
        }
        return stages[index]
    }
}

// MARK: - 카메라 · 보간된 자세

/// 그리기 한 장 — 직전 걸음 자세와 지금 자세를 `interpolationPermille` 로 섞은 값(m · 라디안, y 위)과 논리 px 투영(§5.2).
struct HillFrame: Equatable {
    let cx: CGFloat
    let cy: CGFloat
    /// 차체 각(라디안, 반시계 +).
    let angle: CGFloat
    let rearX: CGFloat
    let rearY: CGFloat
    let frontX: CGFloat
    let frontY: CGFloat
    /// 바퀴 그림 돌기(라디안, 반시계 +).
    let rearSpin: CGFloat
    let frontSpin: CGFloat
    /// 젤리 눌림(비율).
    let wob: CGFloat
    let camX: CGFloat
    let camY: CGFloat
    /// px/m = 30 × zoom.
    let ppm: CGFloat

    static let q = Double(HillFixed.one)

    init(game: HillGame) {
        let p0 = game.previousPose
        let p1 = game.pose
        let f = Double(min(max(game.interpolationPermille, 0), 1_000)) / 1_000
        func m(_ a: Int64, _ b: Int64) -> CGFloat { CGFloat((Double(a) + (Double(b) - Double(a)) * f) / Self.q) }
        func turn(_ a: Int64, _ b: Int64) -> CGFloat {
            CGFloat((Double(a) + Double(HillGame.Pose.angleDelta(from: a, to: b)) * f) / Double(HillFixed.turn) * 2 * .pi)
        }
        cx = m(p0.cx, p1.cx)
        cy = m(p0.cy, p1.cy)
        angle = turn(p0.a, p1.a)
        rearX = m(p0.rearX, p1.rearX)
        rearY = m(p0.rearY, p1.rearY)
        frontX = m(p0.frontX, p1.frontX)
        frontY = m(p0.frontY, p1.frontY)
        rearSpin = turn(p0.rearSpin, p1.rearSpin)
        frontSpin = turn(p0.frontSpin, p1.frontSpin)
        wob = m(p0.wob, p1.wob)
        camX = m(p0.camX, p1.camX)
        camY = m(p0.camY, p1.camY)
        ppm = CGFloat(HillGame.pixelsPerMeterAtZoomOne) * m(p0.zoom, p1.zoom)
    }

    /// 세계 x(m) → 논리 px.
    func sx(_ x: CGFloat) -> CGFloat { CGFloat(HillGame.screenAnchorX) + (x - camX) * ppm }
    /// 세계 y(m, 위 +) → 논리 px(아래 +).
    func sy(_ y: CGFloat) -> CGFloat { CGFloat(HillGame.screenAnchorY) - (y - camY) * ppm }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: sx(x), y: sy(y)) }

    /// 차체 로컬(m, y 위) → 세계(m).
    func world(local lx: CGFloat, _ ly: CGFloat) -> (x: CGFloat, y: CGFloat) {
        (cx + lx * cos(angle) - ly * sin(angle), cy + lx * sin(angle) + ly * cos(angle))
    }
}

// MARK: - 그림(Canvas 한 장)

/// 판 그림. 순서: 하늘 → 먼 능선 둘 → 땅 → 표지(말뚝 · 큰 깃발 · 내 최고) → 커피 컵 → 차(그림자 · 축 · 바퀴 · 아잉이 · 차체) →
/// 끝 말풍선 → 위 화면(커피 막대 · 거리 · 단계 칩 · 다음 커피). 전부 **논리 292×302** 에서 그리고 캔버스 크기로 비율 유지 확대한다.
enum HillDrawing {
    static let logicalWidth: CGFloat = MiniGameCanvas.logicalWidth
    static let logicalHeight: CGFloat = MiniGameCanvas.logicalHeight

    // 색(설계서 §4 · 시안 `mac.png`).
    static let bodyTop = HillRGB(hex: 0xE4DAFF)
    static let bodyBottom = HillRGB(hex: 0xB49EFF)
    /// 차체 대표색(설계서 §4 `#C9B8FF`) — 카드 강조색으로도 쓴다.
    static let body = HillRGB(hex: 0xC9B8FF)
    static let bodyLine = HillRGB(hex: 0x7D6BCF)
    static let axle = HillRGB(hex: 0x8F7BE0)
    static let light = HillRGB(hex: 0xFFE8A8)
    static let tire = HillRGB(hex: 0x2B2E3D)
    static let fuel = HillRGB(hex: 0x8AF0BF)
    static let fuelWarning = HillRGB(hex: 0xFF7375)
    static let plate = HillRGB(hex: 0x070912)
    static let myBestFlag = HillRGB(hex: 0x54ABFF)
    static let bigFlag = HillRGB(hex: 0xFFB854)
    static let cupBand = HillRGB(hex: 0xA8683C)

    /// 말뚝 간격 · 큰 깃발 간격(m, §2.7).
    static let postEveryMeters = 50
    static let flagEveryMeters = 500
    /// 바퀴 반지름(m).
    static let wheelRadius = CGFloat(Double(HillCar.wheelRadius) / Double(HillFixed.one))
    /// 축이 차체에 붙는 자리(차체 로컬 m).
    static let anchorX = CGFloat(Double(HillCar.frontAnchorX) / Double(HillFixed.one))
    static let anchorY = CGFloat(Double(HillCar.anchorY) / Double(HillFixed.one))

    static func draw(_ context: inout GraphicsContext, size: CGSize, game: HillGame, bestScore: Int,
                     reduceMotion: Bool, mascot: Image?) {
        let palette = HillPalette.forDistance(Double(game.score))
        // 레터박스 여백(±0.05pt)까지 하늘로 덮는다 — 판이 액자 속 그림처럼 보이지 않게.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.skyTop.color))
        let t = MiniGameProjection(container: size, logicalSize: MiniGameCanvas.logicalSize)
        var c = context
        c.translateBy(x: t.origin.x, y: t.origin.y)
        c.scaleBy(x: t.scale, y: t.scale)

        let frame = HillFrame(game: game)
        drawSky(&c, palette: palette, frame: frame)
        drawGround(&c, palette: palette, frame: frame, game: game)
        drawMarkers(&c, frame: frame, game: game, bestScore: bestScore)
        drawCoffeeCups(&c, frame: frame, game: game)
        drawCar(&c, frame: frame, game: game, mascot: mascot)
        drawEndBubble(&c, frame: frame, game: game)
        drawHUD(&c, palette: palette, game: game, reduceMotion: reduceMotion)
    }

    // MARK: 하늘

    static func drawSky(_ c: inout GraphicsContext, palette: HillPalette, frame: HillFrame) {
        let w = logicalWidth, h = logicalHeight
        c.fill(Path(CGRect(x: -2, y: -2, width: w + 4, height: h + 4)),
               with: .linearGradient(Gradient(stops: [.init(color: palette.skyTop.color, location: 0),
                                                      .init(color: palette.skyBottom.color, location: 0.78)]),
                                     startPoint: CGPoint(x: w / 2, y: 0), endPoint: CGPoint(x: w / 2, y: h)))
        // 별 — 자리는 고정(프레임마다 같은 자리 — 매번 뽑으면 하늘이 끓는다). 섞는 중이면 개수도 섞인다.
        let starCount = Int(palette.stars.rounded())
        if starCount > 0 {
            var rng = MiniGameRandom(seed: 0x4811_5EED)
            for _ in 0..<starCount {
                let x = 4 + CGFloat(rng.unit()) * (w - 8)
                let y = 4 + CGFloat(rng.unit()) * 146
                let r = CGFloat([0.6, 0.7, 0.9, 1.1, 1.3][Int(rng.unit() * 5) % 5])
                let opacity = 0.35 + rng.unit() * 0.6
                c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(opacity)))
            }
        }
        // 해(한낮 · 노을) · 달(밤 · 오로라) — 무대 번호가 섞이는 동안 불투명도로 넘어간다. 해는 한낮 왼쪽 위에서 노을 오른쪽
        // 지평선(먼 능선 뒤)으로 내려가고, 달은 왼쪽에 뜬다 — 노을 → 밤 섞기 동안 둘이 같은 자리에 겹치지 않게.
        let sunWeight = max(0, 1 - abs(palette.stageIndex - 1)) + max(0, 1 - abs(palette.stageIndex - 2)) * 0.8
        if sunWeight > 0.01 {
            let set = CGFloat(min(max(palette.stageIndex - 1, 0), 1))
            let center = CGPoint(x: 78 + (212 - 78) * set, y: 70 + (138 - 70) * set)
            halo(&c, center: center, radius: 15 * 2.4, color: palette.glow, opacity: 0.38 * sunWeight)
            c.fill(Path(ellipseIn: CGRect(x: center.x - 15, y: center.y - 15, width: 30, height: 30)),
                   with: .color(palette.glow.color(0.95 * sunWeight)))
        }
        let moonWeight = min(1, max(0, palette.stageIndex - 2))
        if moonWeight > 0.01 {
            let center = CGPoint(x: 62, y: 92)
            let r: CGFloat = 13
            halo(&c, center: center, radius: r * 2.6, color: palette.glow, opacity: 0.38 * moonWeight)
            // 초승달은 **빼기 모양**으로 그린다 — 하늘색 원을 덮어 깎으면 하늘이 그라디언트라 덮은 원이 비친다.
            let cut = CGPoint(x: center.x + r * 0.42, y: center.y - r * 0.18)
            let moon = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                .subtracting(Path(ellipseIn: CGRect(x: cut.x - r * 0.92, y: cut.y - r * 0.92, width: r * 1.84, height: r * 1.84)))
            c.fill(moon, with: .color(Color(.sRGB, red: 0.918, green: 0.949, blue: 1, opacity: moonWeight)))
        }
        // 구름 몇 점(한낮).
        let cloudWeight = max(0, 1 - abs(palette.stageIndex - 1))
        if cloudWeight > 0.01 {
            let drift = frame.camX * 1.2
            for (cx, cy, k) in [(CGFloat(52), CGFloat(118), CGFloat(1.0)), (218, 132, 0.8), (150, 96, 0.6)] {
                let x = (cx - drift).truncatingRemainder(dividingBy: w + 60)
                let px = x < -30 ? x + w + 60 : x
                for (dx, dy, rx, ry) in [(CGFloat(0), CGFloat(0), 22 * k, 7 * k), (-8 * k, -5 * k, 10 * k, 7 * k), (7 * k, -7 * k, 12 * k, 9 * k)] {
                    c.fill(Path(ellipseIn: CGRect(x: px + dx - rx, y: cy + dy - ry, width: rx * 2, height: ry * 2)),
                           with: .color(.white.opacity(0.16 * cloudWeight)))
                }
            }
        }
        // 먼 능선 · 가까운 능선(장식 — 시차 0.2 · 0.4, 설계서 §4). 땅 높이와 무관한 화면 고정 띠다.
        ridge(&c, color: palette.far.color, base: 168, shift: frame.camX * 30 * 0.2, far: true)
        ridge(&c, color: palette.near.color, base: 205, shift: frame.camX * 30 * 0.4, far: false)
        c.fill(Path(CGRect(x: 0, y: 150, width: w, height: 70)),
               with: .linearGradient(Gradient(stops: [.init(color: palette.glow.color(0), location: 0),
                                                      .init(color: palette.glow.color(0.07), location: 0.6),
                                                      .init(color: palette.glow.color(0), location: 1)]),
                                     startPoint: CGPoint(x: 0, y: 150), endPoint: CGPoint(x: 0, y: 220)))
    }

    private static func halo(_ c: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: HillRGB, opacity: Double) {
        c.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
               with: .radialGradient(Gradient(colors: [color.color(opacity), color.color(0)]),
                                     center: center, startRadius: 0, endRadius: radius))
    }

    private static func ridge(_ c: inout GraphicsContext, color: Color, base: CGFloat, shift: CGFloat, far: Bool) {
        var path = Path()
        let w = logicalWidth
        path.move(to: CGPoint(x: -10, y: logicalHeight))
        var x: CGFloat = -10
        while x <= w + 10 {
            let s = Double(x + shift)
            let y: Double
            if far {
                y = Double(base) - 26 * sin(s * 0.021 + 1.3) - 14 * sin(s * 0.057 + 0.4) - 6 * sin(s * 0.13)
            } else {
                y = Double(base) - 14 * sin(s * 0.03 + 2.1) - 7 * sin(s * 0.075 + 1)
            }
            path.addLine(to: CGPoint(x: x, y: CGFloat(y)))
            x += 5
        }
        path.addLine(to: CGPoint(x: w + 10, y: logicalHeight))
        path.closeSubpath()
        c.fill(path, with: .color(color))
    }

    // MARK: 땅

    /// 보이는 땅 마디(0.5 m 간격 — 엔진 `HillTerrain.node` 와 같은 자리라 그림이 물리와 한 점도 안 어긋난다).
    static func groundPoints(frame: HillFrame, terrain: HillTerrain) -> (firstNode: Int64, points: [CGPoint]) {
        let node = Double(HillTerrain.node) / HillFrame.q
        let half = Double((logicalWidth / 2 + 24) / frame.ppm)
        let x0 = (Double(frame.camX) - half) / node
        let x1 = (Double(frame.camX) + half) / node
        var points: [CGPoint] = []
        let firstNode = Int64(x0.rounded(.down))
        var i = firstNode
        let last = Int64(x1.rounded(.up))
        while i <= last {
            let raw = i * HillTerrain.node
            let y = Double(terrain.ground(at: raw)) / HillFrame.q
            points.append(frame.point(CGFloat(Double(raw) / HillFrame.q), CGFloat(y)))
            i += 1
        }
        return (firstNode, points)
    }

    static func drawGround(_ c: inout GraphicsContext, palette: HillPalette, frame: HillFrame, game: HillGame) {
        let (firstIndex, points) = groundPoints(frame: frame, terrain: game.terrain)
        // 묘기 코스(12-18): 고리 뒤 → 골짜기 · 다리 밑 어둠 → 끊긴 땅 줄들 → 물 · 가속 판 · 다리. 고전 코스는 한 줄 그대로.
        let view = HillStuntProjection(ppm: frame.ppm, height: logicalHeight, sx: { frame.sx($0) }, sy: { frame.sy($0) })
        let ink = HillStuntInk(dirt: palette.dirt.color, dirtLit: palette.dirtLit.color, grass: palette.grass.color,
                               grassLight: palette.grassLight.color, glow: palette.glow.color)
        HillStuntDrawing.drawBack(&c, game: game, view: view, width: logicalWidth, ink: ink)
        HillStuntDrawing.drawVoids(&c, game: game, firstNode: firstIndex, count: points.count, view: view, ink: ink)
        let surface = HillStuntDrawing.flattenRamps(firstNode: firstIndex, points: points, game: game, view: view)
        for run in HillStuntDrawing.runs(firstNode: firstIndex, points: surface, course: game.terrain.stunt) where run.points.count >= 2 {
            drawGroundRun(&c, palette: palette, firstIndex: run.firstNode, points: run.points)
        }
        HillStuntDrawing.drawFront(&c, game: game, view: view, width: logicalWidth, ink: ink)
    }

    /// 끊긴 데 없는 땅 한 줄(흙 · 결 · 자갈 · 풀 — 설계서 §4).
    static func drawGroundRun(_ c: inout GraphicsContext, palette: HillPalette, firstIndex: Int64, points: [CGPoint]) {
        guard let first = points.first, let last = points.last else { return }
        var surface = Path()
        surface.addLines(points)
        var fill = surface
        fill.addLine(to: CGPoint(x: last.x, y: logicalHeight + 30))
        fill.addLine(to: CGPoint(x: first.x, y: logicalHeight + 30))
        fill.closeSubpath()
        let top = points.map(\.y).min() ?? 0
        let span = max(1, logicalHeight + 30 - top)
        c.fill(fill, with: .linearGradient(
            Gradient(stops: [.init(color: palette.dirtLit.color, location: 0),
                             .init(color: palette.dirt.color, location: min(1, 0.22 * 200 / span)),
                             .init(color: palette.dirt.color, location: 1)]),
            startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: logicalHeight + 30)))
        // 흙 결 두 줄(표면을 따라 내려간 옅은 줄).
        for (offset, opacity, width) in [(CGFloat(15), 0.45, CGFloat(2.0)), (31, 0.28, 1.5)] {
            c.stroke(surface.offsetBy(dx: 0, dy: offset), with: .color(palette.dirtLit.color(opacity)),
                     style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        // 자갈 — 세계 마디에 묶어 땅과 같이 흐른다(화면 자리에 묶으면 차가 달릴 때 흙이 끓는다).
        for (k, p) in points.enumerated() where k % 2 == 0 {
            let index = firstIndex + Int64(k)
            let h = HillFixed.mix64(UInt64(bitPattern: index) ^ 0xC0FF_EE00)
            let dy = 8 + CGFloat(h & 0xFF) / 255 * 52
            let r = 1.0 + CGFloat((h >> 8) & 0xFF) / 255 * 1.2
            let dx = (CGFloat((h >> 16) & 0xFF) / 255 - 0.5) * 12
            let opacity = 0.35 + Double((h >> 24) & 0xFF) / 255 * 0.35
            c.fill(Path(ellipseIn: CGRect(x: p.x + dx - r * 1.3, y: p.y + dy - r, width: r * 2.6, height: r * 2)),
                   with: .color(palette.dirtLit.color(opacity)))
        }
        // 풀 띠 5px + 빛 1.4px(35%) — 설계서 §4.
        c.stroke(surface, with: .color(palette.grass.color), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
        c.stroke(surface.offsetBy(dx: 0, dy: -2.2), with: .color(palette.grassLight.color(0.35)),
                 style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
        // 풀 몇 포기(세계 마디에 묶는다).
        for (k, p) in points.enumerated() where (firstIndex + Int64(k)) % 4 == 0 {
            var tuft = Path()
            tuft.move(to: CGPoint(x: p.x - 2, y: p.y - 1)); tuft.addLine(to: CGPoint(x: p.x - 3.2, y: p.y - 5))
            tuft.move(to: CGPoint(x: p.x, y: p.y - 1.5)); tuft.addLine(to: CGPoint(x: p.x + 0.3, y: p.y - 6.5))
            tuft.move(to: CGPoint(x: p.x + 2, y: p.y - 1)); tuft.addLine(to: CGPoint(x: p.x + 3.6, y: p.y - 4.6))
            c.stroke(tuft, with: .color(palette.grass.color), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }

    // MARK: 표지

    /// 거리 m 의 땅 위 자리(논리 px).
    static func groundPoint(meters: Int, frame: HillFrame, game: HillGame) -> CGPoint {
        let raw = game.car.originX + Int64(meters) * HillFixed.one
        let y = Double(game.terrain.ground(at: raw)) / HillFrame.q
        return frame.point(CGFloat(Double(raw) / HillFrame.q), CGFloat(y))
    }

    /// 말뚝 · 깃발 글자("550 m").
    static func meterLabel(_ meters: Int) -> String { MiniGameKind.hill.scoreText(meters) }

    static func drawMarkers(_ c: inout GraphicsContext, frame: HillFrame, game: HillGame, bestScore: Int) {
        let origin = Double(game.car.originX) / HillFrame.q
        let half = Double((logicalWidth / 2 + 60) / frame.ppm)
        let from = Int(((Double(frame.camX) - half - origin) / Double(postEveryMeters)).rounded(.up))
        let to = Int(((Double(frame.camX) + half - origin) / Double(postEveryMeters)).rounded(.down))
        let lo = max(1, from)
        if lo <= to {
            for k in lo...to {
                let meters = k * postEveryMeters
                guard meters <= HillGame.maxScore else { break }
                let p = groundPoint(meters: meters, frame: frame, game: game)
                if meters % flagEveryMeters == 0 {
                    flag(&c, at: p, label: meterLabel(meters), color: bigFlag, ink: HillRGB(hex: 0x3A2410))
                } else {
                    post(&c, at: p, label: meterLabel(meters))
                }
            }
        }
        // 내 최고 깃발(로컬 최고 거리 — §2.7). 0 이면 아직 없다.
        if bestScore > 0 {
            let p = groundPoint(meters: bestScore, frame: frame, game: game)
            if p.x > -40, p.x < logicalWidth + 40 {
                flag(&c, at: p, label: "내 최고", color: myBestFlag, ink: HillRGB(1, 1, 1))
            }
        }
    }

    private static func post(_ c: inout GraphicsContext, at p: CGPoint, label: String) {
        var pole = Path()
        pole.move(to: CGPoint(x: p.x, y: p.y + 1))
        pole.addLine(to: CGPoint(x: p.x, y: p.y - 19))
        c.stroke(pole, with: .color(Color(.sRGB, red: 0.91, green: 0.86, blue: 0.75, opacity: 1)),
                 style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        let text = c.resolve(Text(label).font(.system(size: 7.5, weight: .heavy))
            .foregroundStyle(Color(.sRGB, red: 0.36, green: 0.23, blue: 0.12, opacity: 1)))
        let size = text.measure(in: CGSize(width: 200, height: 40))
        let rect = CGRect(x: p.x - (size.width + 9) / 2, y: p.y - 32, width: size.width + 9, height: 13)
        let shape = Path(roundedRect: rect, cornerRadius: 4)
        c.fill(shape, with: .color(Color(.sRGB, red: 1, green: 0.97, blue: 0.88, opacity: 1)))
        c.stroke(shape, with: .color(Color(.sRGB, red: 0.91, green: 0.78, blue: 0.47, opacity: 1)), lineWidth: 0.8)
        c.draw(text, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }

    private static func flag(_ c: inout GraphicsContext, at p: CGPoint, label: String, color: HillRGB, ink: HillRGB) {
        let h: CGFloat = 46
        var pole = Path()
        pole.move(to: CGPoint(x: p.x, y: p.y + 1))
        pole.addLine(to: CGPoint(x: p.x, y: p.y - h))
        c.stroke(pole, with: .color(Color(.sRGB, red: 0.96, green: 0.95, blue: 0.98, opacity: 1)),
                 style: StrokeStyle(lineWidth: 2, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: p.x - 2.2, y: p.y - h - 3.7, width: 4.4, height: 4.4)), with: .color(color.color))
        let text = c.resolve(Text(label).font(.system(size: 8.5, weight: .heavy)).foregroundStyle(ink.color))
        let w = text.measure(in: CGSize(width: 200, height: 40)).width + 12
        var pennant = Path()
        pennant.move(to: CGPoint(x: p.x + 1, y: p.y - h + 1))
        pennant.addLine(to: CGPoint(x: p.x + 1 + w, y: p.y - h + 1))
        pennant.addLine(to: CGPoint(x: p.x + 1 + w - 5, y: p.y - h + 9))
        pennant.addLine(to: CGPoint(x: p.x + 1 + w, y: p.y - h + 17))
        pennant.addLine(to: CGPoint(x: p.x + 1, y: p.y - h + 17))
        pennant.closeSubpath()
        c.fill(pennant, with: .color(color.color))
        c.draw(text, at: CGPoint(x: p.x + 6, y: p.y - h + 9), anchor: .leading)
    }

    // MARK: 커피 컵

    static func drawCoffeeCups(_ c: inout GraphicsContext, frame: HillFrame, game: HillGame) {
        let meters = HillGame.coffeeMeters
        guard game.nextCoffee < meters.count else { return }
        for index in game.nextCoffee..<meters.count {
            let world = game.coffeeWorld(index: index)
            let x = CGFloat(Double(world.x) / HillFrame.q)
            let sx = frame.sx(x)
            if sx > logicalWidth + 40 { break }
            guard sx > -40 else { continue }
            // 컵은 땅에 앉는다(줍는 판정 높이 `coffeeWorld.y` = 땅 + 0.55 m 는 컵 꼭대기 쯤이다).
            let groundY = CGFloat(Double(game.terrain.ground(at: world.x)) / HillFrame.q)
            cup(&c, bottom: CGPoint(x: sx, y: frame.sy(groundY) + 0.5), pixelsPerMeter: frame.ppm)
        }
    }

    /// 커피 컵 — 흰 종이컵 + 갈색 띠 + 연보라 뚜껑 + 김 두 줄(높이 0.58 m, 동전 모양 금지 — §4).
    static func cup(_ c: inout GraphicsContext, bottom p: CGPoint, pixelsPerMeter s: CGFloat) {
        let h = 0.58 * s, wt = 0.44 * s, wb = 0.32 * s
        let top = p.y - h
        halo(&c, center: CGPoint(x: p.x, y: p.y - h * 0.55), radius: h * 1.05, color: light, opacity: 0.55)
        var paper = Path()
        paper.move(to: CGPoint(x: p.x - wt / 2, y: top + h * 0.18))
        paper.addLine(to: CGPoint(x: p.x + wt / 2, y: top + h * 0.18))
        paper.addLine(to: CGPoint(x: p.x + wb / 2, y: p.y))
        paper.addLine(to: CGPoint(x: p.x - wb / 2, y: p.y))
        paper.closeSubpath()
        c.fill(paper, with: .color(.white))
        c.stroke(paper, with: .color(Color(.sRGB, red: 0.79, green: 0.77, blue: 0.85, opacity: 1)), lineWidth: 0.6)
        func half(_ y: CGFloat) -> CGFloat { wt / 2 + (wb / 2 - wt / 2) * ((y - (top + h * 0.18)) / (h * 0.82)) }
        let y1 = top + h * 0.42, y2 = top + h * 0.70
        var band = Path()
        band.move(to: CGPoint(x: p.x - half(y1), y: y1))
        band.addLine(to: CGPoint(x: p.x + half(y1), y: y1))
        band.addLine(to: CGPoint(x: p.x + half(y2), y: y2))
        band.addLine(to: CGPoint(x: p.x - half(y2), y: y2))
        band.closeSubpath()
        c.fill(band, with: .color(cupBand.color))
        let dot = h * 0.07
        c.fill(Path(ellipseIn: CGRect(x: p.x - dot, y: (y1 + y2) / 2 - dot, width: dot * 2, height: dot * 2)), with: .color(light.color(0.9)))
        let lid = Path(roundedRect: CGRect(x: p.x - wt / 2 - h * 0.05, y: top + h * 0.07, width: wt + h * 0.10, height: h * 0.13),
                       cornerRadius: h * 0.06)
        c.fill(lid, with: .color(Self.body.color))
        c.stroke(lid, with: .color(bodyLine.color), lineWidth: 0.6)
        let knob = Path(roundedRect: CGRect(x: p.x - wt * 0.28, y: top, width: wt * 0.56, height: h * 0.09), cornerRadius: h * 0.04)
        c.fill(knob, with: .color(Self.body.color))
        c.stroke(knob, with: .color(bodyLine.color), lineWidth: 0.6)
        for dx in [-0.08 * s, 0.08 * s] {
            var steam = Path()
            let x = p.x + dx, y = top - h * 0.08
            steam.move(to: CGPoint(x: x, y: y))
            steam.addQuadCurve(to: CGPoint(x: x, y: y - h * 0.32), control: CGPoint(x: x - h * 0.12, y: y - h * 0.16))
            steam.addQuadCurve(to: CGPoint(x: x, y: y - h * 0.64), control: CGPoint(x: x + h * 0.12, y: y - h * 0.48))
            c.stroke(steam, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: max(1, h * 0.07), lineCap: .round))
        }
    }

    // MARK: 차

    /// 차체 윤곽(차체 로컬 m, y 위). 시안 `gen.py` 의 `bpath` 그대로 — 앞(+x)이 둥근 젤리 장난감 차.
    static let bodyOutline: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -1.06, y: -0.34))
        p.addLine(to: CGPoint(x: 0.96, y: -0.34))
        p.addQuadCurve(to: CGPoint(x: 1.34, y: -0.04), control: CGPoint(x: 1.34, y: -0.34))
        p.addQuadCurve(to: CGPoint(x: 1.08, y: 0.26), control: CGPoint(x: 1.33, y: 0.22))
        p.addLine(to: CGPoint(x: 0.52, y: 0.28))
        p.addQuadCurve(to: CGPoint(x: 0.37, y: 0.23), control: CGPoint(x: 0.41, y: 0.29))
        p.addQuadCurve(to: CGPoint(x: -0.42, y: 0.17), control: CGPoint(x: 0.05, y: 0.15))
        p.addQuadCurve(to: CGPoint(x: -0.90, y: 0.33), control: CGPoint(x: -0.80, y: 0.19))
        p.addQuadCurve(to: CGPoint(x: -1.13, y: 0.50), control: CGPoint(x: -0.97, y: 0.50))
        p.addQuadCurve(to: CGPoint(x: -1.34, y: 0.24), control: CGPoint(x: -1.34, y: 0.50))
        p.addLine(to: CGPoint(x: -1.34, y: -0.10))
        p.addQuadCurve(to: CGPoint(x: -1.06, y: -0.34), control: CGPoint(x: -1.34, y: -0.34))
        p.closeSubpath()
        return p
    }()

    /// 아잉이 그림 상자(차체 로컬 m, y 위 — 설계서 §4: x −0.95~0.35, y 0.03~1.33).
    static let mascotBox = CGRect(x: -0.95, y: 0.03, width: 1.30, height: 1.30)
    /// 젤리 출렁의 기준점(발밑 — 차체 로컬 m).
    static let squashAnchor = CGPoint(x: -0.30, y: 0.13)

    static func drawCar(_ c: inout GraphicsContext, frame: HillFrame, game: HillGame, mascot: Image?) {
        let ppm = frame.ppm
        // 땅 그림자(차 밑 타원 — 비탈을 따라 눕는다).
        let gx = frame.cx
        let rawX = Int64(Double(gx) * HillFrame.q)
        let g0 = Double(game.terrain.ground(at: rawX - HillFixed.one / 2)) / HillFrame.q
        let g1 = Double(game.terrain.ground(at: rawX + HillFixed.one / 2)) / HillFrame.q
        let gm = Double(game.terrain.ground(at: rawX)) / HillFrame.q
        let slope = atan2(g1 - g0, 1.0)
        var shadow = c
        shadow.translateBy(x: frame.sx(gx), y: frame.sy(CGFloat(gm)) + 0.5)
        shadow.rotate(by: .radians(-slope))
        shadow.fill(Path(ellipseIn: CGRect(x: -1.15 * ppm, y: -0.11 * ppm, width: 2.3 * ppm, height: 0.22 * ppm)),
                    with: .color(.black.opacity(0.22)))

        // 축(보라) — 차체에 붙는 자리 → 바퀴 중심.
        let wheels = [(frame.rearX, frame.rearY, frame.rearSpin, -anchorX), (frame.frontX, frame.frontY, frame.frontSpin, anchorX)]
        for (wx, wy, _, ax) in wheels {
            let a = frame.world(local: ax, anchorY)
            var axlePath = Path()
            axlePath.move(to: frame.point(a.x, a.y))
            axlePath.addLine(to: frame.point(wx, wy))
            c.stroke(axlePath, with: .color(Self.axle.color), style: StrokeStyle(lineWidth: max(1.2, 0.09 * ppm), lineCap: .round))
        }
        // 바퀴(세계 좌표 그대로) — 검은 타이어 + 홈 8 + 노란 휠캡 + 보라 축머리.
        for (wx, wy, spin, _) in wheels {
            let center = frame.point(wx, wy)
            let r = wheelRadius * ppm
            let disc = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            c.fill(disc, with: .color(tire.color))
            c.stroke(disc, with: .color(Color(.sRGB, red: 0.07, green: 0.075, blue: 0.10, opacity: 1)), lineWidth: 1)
            var ticks = Path()
            for k in 0..<8 {
                // 화면은 y 가 아래라 세계의 반시계 돌기가 시계로 보인다 — 부호를 뒤집는다.
                let a = -spin + CGFloat(k) * .pi / 4
                ticks.move(to: CGPoint(x: center.x + cos(a) * r * 0.80, y: center.y + sin(a) * r * 0.80))
                ticks.addLine(to: CGPoint(x: center.x + cos(a) * r * 0.96, y: center.y + sin(a) * r * 0.96))
            }
            c.stroke(ticks, with: .color(Color(.sRGB, red: 0.27, green: 0.29, blue: 0.38, opacity: 1)),
                     style: StrokeStyle(lineWidth: max(1, r * 0.12), lineCap: .round))
            let hub = Path(ellipseIn: CGRect(x: center.x - r * 0.52, y: center.y - r * 0.52, width: r * 1.04, height: r * 1.04))
            c.fill(hub, with: .color(light.color))
            c.stroke(hub, with: .color(Color(.sRGB, red: 0.89, green: 0.76, blue: 0.49, opacity: 1)), lineWidth: 0.8)
            c.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.18, y: center.y - r * 0.18, width: r * 0.36, height: r * 0.36)),
                   with: .color(bodyLine.color))
        }

        // 차체 묶음: 로컬 m, y 위. 화면은 y 가 아래라 회전은 −각, 세로는 −배율이다.
        var b = c
        b.translateBy(x: frame.sx(frame.cx), y: frame.sy(frame.cy))
        b.rotate(by: .radians(-Double(frame.angle)))
        b.scaleBy(x: ppm, y: -ppm)

        // 뒤 깃발(초록 삼각) — 장식.
        var pole = Path()
        pole.move(to: CGPoint(x: -1.20, y: 0.46))
        pole.addLine(to: CGPoint(x: -1.34, y: 1.00))
        b.stroke(pole, with: .color(bodyLine.color), style: StrokeStyle(lineWidth: 0.045, lineCap: .round))
        var pennant = Path()
        pennant.move(to: CGPoint(x: -1.33, y: 0.98))
        pennant.addLine(to: CGPoint(x: -1.00, y: 0.91))
        pennant.addLine(to: CGPoint(x: -1.30, y: 0.78))
        pennant.closeSubpath()
        b.fill(pennant, with: .color(fuel.color))
        b.stroke(pennant, with: .color(Color(.sRGB, red: 0.18, green: 0.66, blue: 0.44, opacity: 1)), lineWidth: 0.02)

        // 아잉이 — 차체 **뒤에 먼저** 그린다(차 테두리가 아랫몸을 가려 '앉은' 모습). 젤리 출렁은 발밑 기준
        // scaleY = 1 − wob · scaleX = 1 + 0.6·wob(설계서 §3.9). 넘어지면 차에 붙은 채 같이 돈다(§4).
        if let mascot {
            var a = b
            a.translateBy(x: squashAnchor.x, y: squashAnchor.y)
            a.scaleBy(x: 1 + 0.6 * frame.wob, y: 1 - frame.wob)
            a.translateBy(x: -squashAnchor.x, y: -squashAnchor.y)
            // 그림은 y 가 아래인 좌표로 그려야 똑바로 선다.
            a.scaleBy(x: 1, y: -1)
            a.draw(mascot, in: CGRect(x: mascotBox.minX, y: -mascotBox.maxY, width: mascotBox.width, height: mascotBox.height))
        }

        // 앞 유리(아잉이 코앞, 투명).
        var glass = Path()
        glass.move(to: CGPoint(x: 0.33, y: 0.22))
        glass.addQuadCurve(to: CGPoint(x: 0.21, y: 0.60), control: CGPoint(x: 0.30, y: 0.44))
        glass.addLine(to: CGPoint(x: 0.31, y: 0.63))
        glass.addQuadCurve(to: CGPoint(x: 0.47, y: 0.27), control: CGPoint(x: 0.43, y: 0.45))
        glass.closeSubpath()
        b.fill(glass, with: .color(Color(.sRGB, red: 0.90, green: 0.96, blue: 1, opacity: 0.38)))
        b.stroke(glass, with: .color(.white.opacity(0.75)), lineWidth: 0.025)

        // 몸통.
        b.fill(bodyOutline, with: .linearGradient(Gradient(colors: [bodyTop.color, bodyBottom.color]),
                                                  startPoint: CGPoint(x: 0, y: 0.50), endPoint: CGPoint(x: 0, y: -0.34)))
        b.stroke(bodyOutline, with: .color(bodyLine.color), style: StrokeStyle(lineWidth: 0.055, lineJoin: .round))
        // 아래 그늘 띠 · 흰 하이라이트(설계서 §4 "흰 하이라이트 한 줄" + 옆 결 둘).
        line(&b, from: CGPoint(x: -1.18, y: -0.21), to: CGPoint(x: 1.12, y: -0.21), color: bodyLine.color(0.22), width: 0.09)
        var shine = Path()
        shine.move(to: CGPoint(x: 0.56, y: 0.19))
        shine.addLine(to: CGPoint(x: 1.02, y: 0.17))
        shine.addQuadCurve(to: CGPoint(x: 1.25, y: 0.02), control: CGPoint(x: 1.21, y: 0.14))
        b.stroke(shine, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.065, lineCap: .round))
        var back = Path()
        back.move(to: CGPoint(x: -1.26, y: 0.16))
        back.addQuadCurve(to: CGPoint(x: -1.14, y: 0.42), control: CGPoint(x: -1.26, y: 0.38))
        b.stroke(back, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 0.055, lineCap: .round))
        var side = Path()
        side.move(to: CGPoint(x: -0.98, y: -0.05))
        side.addQuadCurve(to: CGPoint(x: 0.30, y: -0.04), control: CGPoint(x: -0.40, y: -0.02))
        b.stroke(side, with: .color(.white.opacity(0.40)), style: StrokeStyle(lineWidth: 0.05, lineCap: .round))
        // 앞 노란 등 · 뒷 분홍 등.
        b.fill(Path(ellipseIn: CGRect(x: 1.24 - 0.14, y: -0.02 - 0.14, width: 0.28, height: 0.28)), with: .color(light.color(0.35)))
        let lamp = Path(ellipseIn: CGRect(x: 1.24 - 0.08, y: -0.02 - 0.08, width: 0.16, height: 0.16))
        b.fill(lamp, with: .color(Color(.sRGB, red: 1, green: 0.96, blue: 0.78, opacity: 1)))
        b.stroke(lamp, with: .color(bodyLine.color), lineWidth: 0.025)
        b.fill(Path(roundedRect: CGRect(x: -1.37, y: -0.02, width: 0.07, height: 0.15), cornerRadius: 0.03),
               with: .color(Color(.sRGB, red: 1, green: 0.62, blue: 0.71, opacity: 1)))
        // 옆면 커피콩 딱지.
        var bean = b
        bean.translateBy(x: -0.36, y: 0.03)
        bean.rotate(by: .degrees(-20))
        let beanShape = Path(ellipseIn: CGRect(x: -0.13, y: -0.09, width: 0.26, height: 0.18))
        bean.fill(beanShape, with: .color(Color(.sRGB, red: 0.54, green: 0.35, blue: 0.21, opacity: 1)))
        bean.stroke(beanShape, with: .color(.white.opacity(0.7)), lineWidth: 0.02)
        var crease = Path()
        crease.move(to: CGPoint(x: -0.10, y: 0.01))
        crease.addQuadCurve(to: CGPoint(x: 0.10, y: 0.01), control: CGPoint(x: 0, y: -0.03))
        bean.stroke(crease, with: .color(Color(.sRGB, red: 0.79, green: 0.60, blue: 0.43, opacity: 1)),
                    style: StrokeStyle(lineWidth: 0.025, lineCap: .round))
    }

    private static func line(_ c: inout GraphicsContext, from a: CGPoint, to b: CGPoint, color: Color, width: CGFloat) {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    // MARK: 끝 말풍선

    /// 끝 연출(over) 동안 차 위에 뜨는 말. 뒤집힘 "앗!" · 커피 떨어짐 · 코스 끝(설계서 §2.3).
    static func endBubbleText(_ game: HillGame) -> String? {
        HillStuntText.endBubble(game)
    }

    static func drawEndBubble(_ c: inout GraphicsContext, frame: HillFrame, game: HillGame) {
        guard let message = endBubbleText(game) else { return }
        let isShout = HillStuntText.isShout(game)
        let text = c.resolve(Text(message).font(.system(size: isShout ? 15 : 11, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(.sRGB, red: 0.17, green: 0.18, blue: 0.24, opacity: 1)))
        let size = text.measure(in: CGSize(width: 260, height: 40))
        let w = size.width + 16, h = size.height + 8
        let anchor = CGPoint(x: frame.sx(frame.cx), y: frame.sy(frame.cy) - 1.5 * frame.ppm)
        let x = min(max(anchor.x + 10 - w / 2, 6), logicalWidth - w - 6)
        let y = min(max(anchor.y - h - 10, 50), logicalHeight - h - 6)
        let rect = CGRect(x: x, y: y, width: w, height: h)
        var tail = Path()
        let tx = min(max(anchor.x, rect.minX + 10), rect.maxX - 10)
        tail.move(to: CGPoint(x: tx - 5, y: rect.maxY - 1))
        tail.addLine(to: CGPoint(x: tx, y: rect.maxY + 7))
        tail.addLine(to: CGPoint(x: tx + 5, y: rect.maxY - 1))
        tail.closeSubpath()
        let bubble = Path(roundedRect: rect, cornerRadius: h / 2)
        c.fill(bubble.offsetBy(dx: 0, dy: 1.5), with: .color(.black.opacity(0.25)))
        c.fill(bubble, with: .color(.white.opacity(0.96)))
        c.fill(tail, with: .color(.white.opacity(0.96)))
        c.draw(text, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }

    // MARK: 위 화면

    /// 단계 칩 이름(코스 단계 — 하늘 무대 이름과 다르다, §2.7).
    static func stageName(_ stage: HillGame.Stage) -> String {
        switch stage {
        case .flat: "평지"
        case .hills: "언덕"
        case .steep: "가파른 언덕"
        }
    }

    /// 커피 막대 경고 깜박임(2 Hz — 걸음 60개마다 한 번 꺼졌다 켜진다). 걸음으로 재서 정지 중엔 같이 멈춘다.
    static func fuelBlinkVisible(tick: Int, reduceMotion: Bool) -> Bool {
        reduceMotion || (tick / 30) % 2 == 0
    }

    /// 다음 커피 알약 글자("169 m").
    static func nextCoffeeText(_ meters: Int) -> String { MiniGameKind.hill.scoreText(meters) }

    /// 다음 커피 알약을 그리는가 — 달리는 중 · 끝 연출에만(2026-12-06 검토). 시작 카드는 알약 자리(논리 y 100~120 오른쪽)의
    /// 왼쪽 절반을 반투명으로 덮어 "150 m" 가 "1 0 m" 처럼 잘려 비쳤고(렌더 start.png · window.png), 결과 카드 위에선 뜻이 없다.
    static func showsNextCoffee(_ phase: HillGame.Phase) -> Bool {
        switch phase {
        case .running, .over: true
        case .ready, .result: false
        }
    }

    /// 위 화면(커피 막대 · 거리 · 단계 칩 · 다음 커피). `meters` = 오른쪽 위 큰 거리 숫자 — 없으면(혼자 판) 엔진 거리,
    /// 1:1 판은 진행 막대 · 결과 카드와 같은 '내 거리'(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종 — `HillDuelDrawing`).
    static func drawHUD(_ c: inout GraphicsContext, palette: HillPalette, game: HillGame, reduceMotion: Bool, meters: Int? = nil) {
        // 커피 막대 판(118×24).
        let plate = Path(roundedRect: CGRect(x: 10, y: 10, width: 118, height: 24), cornerRadius: 12)
        c.fill(plate, with: .color(Self.plate.color(0.72)))
        c.stroke(plate, with: .color(.white.opacity(0.12)), lineWidth: 1)
        cupIcon(&c, center: 23, bottom: 28.5, k: 1)
        let track = Path(roundedRect: CGRect(x: 36, y: 18, width: 80, height: 8), cornerRadius: 4)
        c.fill(track, with: .color(.white.opacity(0.14)))
        let fraction = CGFloat(min(max(game.fuelPermille, 0), 1_000)) / 1_000
        if fraction > 0 {
            let warn = game.isFuelLow
            let visible = !warn || fuelBlinkVisible(tick: game.tick, reduceMotion: reduceMotion)
            let color = warn ? fuelWarning : fuel
            let width = max(8, 80 * fraction)
            c.fill(Path(roundedRect: CGRect(x: 36, y: 18, width: width, height: 8), cornerRadius: 4),
                   with: .color(color.color(visible ? 1 : 0.30)))
            if width > 6 {
                c.fill(Path(roundedRect: CGRect(x: 38, y: 19.2, width: width - 6, height: 2), cornerRadius: 1),
                       with: .color(.white.opacity(visible ? 0.35 : 0.10)))
            }
        }
        // 거리(오른쪽 위) — 숫자 25 · 'm' 14, 굵게. 어두운 그림자 한 겹이 밝은 하늘 · 구름 위에서도 글자를 세운다.
        let number = MiniGameKind.groupedThousands(meters ?? game.score)
        let distance = Text(number).font(.system(size: 25, weight: .heavy, design: .rounded))
            + Text(" m").font(.system(size: 14, weight: .heavy, design: .rounded))
        let shadowText = c.resolve(distance.foregroundStyle(Color(.sRGB, red: 0.02, green: 0.03, blue: 0.05, opacity: 0.45)))
        c.draw(shadowText, at: CGPoint(x: 282, y: 26.2), anchor: .trailing)
        c.draw(c.resolve(distance.foregroundStyle(.white)), at: CGPoint(x: 282, y: 25), anchor: .trailing)
        // 단계 칩(평지 · 언덕 · 가파른 언덕).
        let chipText = c.resolve(Text(stageName(game.stage)).font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.glow.color))
        let chipW = chipText.measure(in: CGSize(width: 200, height: 30)).width + 12
        let chip = Path(roundedRect: CGRect(x: 282 - chipW, y: 41, width: chipW, height: 16), cornerRadius: 8)
        c.fill(chip, with: .color(palette.glow.color(0.16)))
        c.stroke(chip, with: .color(palette.glow.color(0.45)), lineWidth: 1)
        c.draw(chipText, at: CGPoint(x: 282 - chipW / 2, y: 49), anchor: .center)
        // 다음 커피(오른쪽 가운데 · 논리 y 100~120 — 거리 묶음과 떨어뜨림, §4).
        if let next = game.metersToNextCoffee, showsNextCoffee(game.phase) {
            let label = c.resolve(Text(nextCoffeeText(next)).font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white))
            let w = 22 + label.measure(in: CGSize(width: 200, height: 30)).width + 17
            let x0 = 282 - w
            let pill = Path(roundedRect: CGRect(x: x0, y: 100, width: w, height: 20), cornerRadius: 10)
            c.fill(pill, with: .color(Self.plate.color(0.50)))
            c.stroke(pill, with: .color(.white.opacity(0.12)), lineWidth: 1)
            cupIcon(&c, center: x0 + 11, bottom: 115, k: 0.78)
            c.draw(label, at: CGPoint(x: x0 + 21, y: 110), anchor: .leading)
            var chevron = Path()
            chevron.move(to: CGPoint(x: x0 + w - 10, y: 106.5))
            chevron.addLine(to: CGPoint(x: x0 + w - 7, y: 110))
            chevron.addLine(to: CGPoint(x: x0 + w - 10, y: 113.5))
            c.stroke(chevron, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
    }

    /// 위 화면 컵 아이콘(가운데 x · 바닥 y).
    private static func cupIcon(_ c: inout GraphicsContext, center x: CGFloat, bottom y: CGFloat, k: CGFloat) {
        var cupBody = Path()
        cupBody.move(to: CGPoint(x: x - 4.2 * k, y: y - 9.5 * k))
        cupBody.addLine(to: CGPoint(x: x + 4.2 * k, y: y - 9.5 * k))
        cupBody.addLine(to: CGPoint(x: x + 3.1 * k, y: y))
        cupBody.addLine(to: CGPoint(x: x - 3.1 * k, y: y))
        cupBody.closeSubpath()
        c.fill(cupBody, with: .color(.white))
        c.fill(Path(CGRect(x: x - 3.9 * k, y: y - 6.4 * k, width: 7.8 * k, height: 3.0 * k)), with: .color(cupBand.color))
        c.fill(Path(roundedRect: CGRect(x: x - 4.9 * k, y: y - 11.4 * k, width: 9.8 * k, height: 2.4 * k), cornerRadius: 1.1 * k),
               with: .color(body.color))
    }
}

// MARK: - 글자 겹(커피 팝 · 시작/결과 카드)

/// Canvas 위에 얹는 SwiftUI 겹 — "커피 가득!" 팝과 공용 카드(`MiniGameOverlayCard`).
struct HillOverlay: View {
    let game: HillGame
    let bestAtStart: Int
    let coffeePop: HillCoffeePop?
    let reduceMotion: Bool

    /// 팝이 보이는 걸음 수(0.8초 — 설계서 §2.4).
    static let coffeePopTicks = 96
    static let coffeePopText = "커피 가득!"
    /// 카드 강조색 — 차체 연보라(설계서 §4 `#C9B8FF`).
    static let tint = HillDrawing.body.color
    /// 시작 카드 행동 문구. 페달 · 클릭 · 스페이스가 다 출발이다(엔진 `setControls` · `action`).
    static let startAction = "가속(→ · D)을 누르면 출발"
    /// 결과 카드 행동 문구. 페달은 결과 화면에서 무시한다(엔진 `setControls` 의 result 갈래) — 다시는 클릭 · 스페이스뿐이다.
    static let retryAction = "클릭 · 스페이스로 다시"

    /// "오늘의 코스 · 12월 6일"(서울 날짜 — 코스 씨앗과 같은 달력, §2.6).
    static func courseCaption(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: HillCourse.timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 9 * 3_600)!
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "오늘의 코스 · \(parts.month ?? 1)월 \(parts.day ?? 1)일"
    }

    /// 결과 카드 부제 — "새 기록!" 또는 "최고 2,410 m"(§2.1).
    static func resultSubtitle(score: Int, best: Int) -> String {
        score > best ? "새 기록!" : "최고 " + MiniGameKind.hill.scoreText(best)
    }

    var body: some View {
        ZStack {
            if let coffeePop, game.tick - coffeePop.tick < Self.coffeePopTicks, game.tick >= coffeePop.tick {
                GeometryReader { geo in
                    let t = MiniGameProjection(container: geo.size, logicalSize: MiniGameCanvas.logicalSize)
                    let frame = HillFrame(game: game)
                    MiniGameScorePop(text: coffeePop.text, tint: coffeePop.tint.color, reduceMotion: reduceMotion)
                        .id(coffeePop.serial)
                        .position(t.point(min(max(frame.sx(frame.cx) + 6, 50), MiniGameCanvas.logicalWidth - 50),
                                          max(frame.sy(frame.cy) - 56, 40)))
                }
                .allowsHitTesting(false)
            }
            overlayCard
        }
    }

    @ViewBuilder
    private var overlayCard: some View {
        switch game.phase {
        case .ready:
            MiniGameOverlayCard(
                title: MiniGameKind.hill.title,
                subtitle: Self.courseCaption(for: Date()) + "\n" + (HillStuntText.startLine(game.course) ?? MiniGameKind.hill.howToPlay),
                action: Self.startAction,
                icon: MiniGameKind.hill.icon,
                tint: Self.tint
            )
        case .result:
            MiniGameOverlayCard(
                title: MiniGameKind.hill.scoreText(game.score),
                titleIsScore: true,
                subtitle: Self.resultSubtitle(score: game.score, best: bestAtStart),
                subtitleIsHighlighted: game.score > bestAtStart,
                action: Self.retryAction,
                icon: MiniGameKind.hill.icon,
                tint: Self.tint
            )
        case .running, .over:
            EmptyView()
        }
    }
}
