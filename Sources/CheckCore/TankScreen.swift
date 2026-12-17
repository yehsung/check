import Foundation

// MARK: - 아잉 탱크 — 화면 한 장의 놀이 상태(입력 → 구동기 → 허브 알림 · 맥 잎 뷰가 얇은 껍데기로 쓴다)
//
// 설계서 v0.1 §6(시작 · 판 깸 · 결과) · §7.1(맥 조작) · v0.2 §0(큰 판). 잎 뷰(SwiftUI)의 @State 는 헤드리스에서 못 두드리므로
// 규칙은 전부 이 값 타입에 둔다 — 시험이 '키 · 마우스 → 엔진 → 허브가 받는 알림'을 그대로 잰다(엔진 ↔ 화면 왕복).
//
// 지키는 것:
//  · 판을 켜는 길은 `start(stage:)` 하나(클릭 · 스페이스가 시작 카드 · 결과 카드에서만 여기로 온다).
//  · 얼어 있으면(허브 일시정지) 시간도 입력도 흐르지 않는다 — 이동 비트는 0 으로 놓고, 클릭 · 지뢰는 버린다.
//  · 결과는 판마다 한 번(`finished`), 진행 여부는 바뀔 때만(`playing`), 점수는 깬 판이 늘 때만(`score`).
//  · 이어하기 자리는 6 · 11 · 16번째 판에 **새로** 들어서는 그 틱에만 알린다(엔진 `.checkpoint` 사건).

/// 화면이 허브(스토어)에 알릴 일.
package enum TankScreenNote: Equatable, Sendable {
    /// 판이 돌기 시작함(true) · 멈춤(false). 허브는 true 에서 서버 토큰을 받는다.
    case playing(Bool)
    /// 진행 중 점수(깬 판이 늘 때) — 허브의 진행 중 판 장부.
    case score(Int)
    /// 판이 끝났다(결과 확정 — 판마다 한 번).
    case finished(Int)
    /// 이어하기 자리가 열렸다(6 · 11 · 16).
    case checkpoint(Int)
}

package struct TankScreen: Equatable, Sendable {
    package private(set) var game: TankGame
    /// 이 놀이를 시작할 때의 최고(결과 부제 '신기록!' 판정 — 끝난 판이 최고를 올리면 지금 최고와 재면 늘 '최고 …' 가 된다).
    package private(set) var bestAtStart = 0
    /// 마지막으로 가리킨 판 위 점(u). 탱크가 움직여도 포탑이 이 점을 계속 겨눈다(커서가 판 밖으로 나가면 마지막 점 유지).
    package private(set) var aimX: Int?
    package private(set) var aimY: Int?
    /// 폰 겨눔 막대가 든 **방향 번호**(점이 아니라 방향 — 탱크가 움직여도 그 쪽을 본다 · 설계서 §7.2). 맥 마우스(점)와 둘 중 하나만 산다.
    package private(set) var stickAim: Int?
    /// 탱크마다 마지막으로 움직인 쪽(라디안, 0 = 오른쪽, 시계 방향 — 화면 y 아래). 차체 그림이 이 쪽을 본다.
    package private(set) var hullAngles: [Int: Double] = [:]
    /// 결과를 이미 알렸나(판마다 한 번).
    package private(set) var reportedFinish = false
    /// 마지막으로 알린 점수.
    package private(set) var reportedScore = 0
    /// 이번 프레임에 그릴 효과(`TankGame.frameFx`)를 화면 시간과 함께 쌓아 둔 것(그림이 0.4초 동안 사라지며 그린다).
    package private(set) var effects: [Effect] = []
    /// 화면 시각(초 — 놀이 중 흐른 시간만). 효과 나이 계산용.
    package private(set) var clock: Double = 0

    package struct Effect: Equatable, Sendable {
        package var kind: TankFx.Kind
        package var x: Int
        package var y: Int
        package var born: Double
    }

    /// 효과가 사는 시간(초). 펑은 조금 더 길다.
    package static func effectLife(_ kind: TankFx.Kind) -> Double { kind == .boom ? 0.55 : 0.4 }

    /// 시작 카드 한 장(`stage` = 카드가 보여 줄 시작 판 — 이어하기 자리).
    package init(readyAt stage: Int = 1) {
        game = TankGame(seed: 0, startStage: TankStartChoice.checkpoint(stored: stage))
    }

    /// 시험 · 렌더 — 이미 돌고 있는 엔진 한 장으로 연다.
    package init(engine: TankEngine, bestAtStart: Int = 0) {
        game = TankGame(engine: engine)
        self.bestAtStart = bestAtStart
        reportedScore = engine.score
        reportedFinish = engine.phase == .result
        seedHullAngles()
    }

    package var engine: TankEngine { game.engine }
    package var phase: TankPhase { game.engine.phase }
    /// 판이 도는 중(소개 · 놀이 · 판 깸 · 맞음 · 끝 연출 포함). 허브의 `isPlaying` 이 이 값이다.
    package var isRunning: Bool { phase != .ready && phase != .result }
    package var hud: TankHUD { TankHUD(engine: game.engine) }

    // MARK: 시작

    /// 새 놀이. 시작 카드 · 결과 카드에서만 뜻이 있다(돌고 있으면 아무것도 안 한다).
    package mutating func start(stage: Int, seed: UInt64, best: Int) -> [TankScreenNote] {
        guard !isRunning else { return [] }
        game = TankGame(seed: seed, startStage: stage)
        game.start()
        bestAtStart = best
        reportedFinish = false
        reportedScore = 0
        effects = []
        hullAngles = [:]
        stickAim = nil
        seedHullAngles()
        return [.playing(true)]
    }

    /// 시작 카드를 다른 시작 판으로 다시 깐다(이어하기 자리가 바뀌었을 때 — 결과 카드는 그대로 둔다).
    package mutating func showReady(at stage: Int) {
        guard phase == .ready else { return }
        let s = TankStartChoice.checkpoint(stored: stage)
        guard game.engine.startStage != s else { return }
        game = TankGame(seed: 0, startStage: s)
    }

    // MARK: 입력

    /// 마우스가 판 위 한 점(u)을 가리킴. 도는 판이고 얼지 않았을 때만 겨눔을 바꾼다(정지 · 결과 중 마우스로 다시 그리지 않게).
    package mutating func hover(x: Int, y: Int, frozen: Bool) {
        guard isRunning, !frozen else { return }
        if aimX == x && aimY == y { return }
        aimX = x
        aimY = y
    }

    /// 클릭(마우스 다운) — 도는 판이면 그 점으로 겨눈 뒤 발사, 시작 · 결과 카드면 시작(`hit` = 든 단추).
    package mutating func click(x: Int, y: Int, hit: TankStartChoice.Button?, checkpoint: Int, frozen: Bool,
                                seed: UInt64, best: Int, blocked: Bool) -> [TankScreenNote] {
        if isRunning {
            guard !frozen else { return [] }
            aimX = x
            aimY = y
            applyAim()
            game.pressFire()
            return []
        }
        guard !frozen, !blocked else { return [] }
        return start(stage: TankStartChoice.startStage(hit: hit, checkpoint: checkpoint), seed: seed, best: best)
    }

    /// 키보드 입력(허브의 `MiniGameInput`). `mineDelta` = 그 사이 늘어난 스페이스 수.
    /// 도는 판이면 지뢰, 시작 · 결과 카드면 시작(기본 = 이어하기 자리).
    package mutating func keys(moveBits: Int, mineDelta: Int, checkpoint: Int, frozen: Bool,
                               seed: UInt64, best: Int, blocked: Bool) -> [TankScreenNote] {
        let bits = frozen || !isRunning ? 0 : moveBits & 15
        if game.moveBits != bits { game.moveBits = bits }
        guard mineDelta > 0, !frozen else { return [] }
        if isRunning {
            for _ in 0..<min(mineDelta, 4) { game.pressMine() }
            return []
        }
        guard !blocked else { return [] }
        return start(stage: TankStartChoice.startStage(hit: nil, checkpoint: checkpoint), seed: seed, best: best)
    }

    /// 폰 겨눔 막대 — 방향 번호(0~255)를 든다(nil = 놓음 · 포탑은 마지막 방향 그대로). 도는 판이고 얼지 않았을 때만.
    package mutating func aimStick(_ k: Int?, frozen: Bool) {
        guard isRunning, !frozen else { return }
        guard let k else { return }
        stickAim = ((k % 256) + 256) % 256
        aimX = nil
        aimY = nil
        applyAim()
    }

    /// 폰 겨눔 막대를 뗌(또는 톡) = 발사 한 번. 지금 든 방향(없으면 지금 포탑)으로 나간다. 도는 판이고 얼지 않았을 때만.
    package mutating func fireStick(frozen: Bool) {
        guard isRunning, !frozen else { return }
        applyAim()
        game.pressFire()
    }

    /// 정지 · 창 나감 · 판 접기 — 누르고 있던 이동과 남은 누름을 버린다.
    package mutating func releaseAll() {
        game.releaseAll()
    }

    // MARK: 시간

    /// 프레임 하나. 얼어 있거나 판이 안 돌면 아무것도 안 한다.
    package mutating func frame(dt: Double, frozen: Bool) -> [TankScreenNote] {
        guard isRunning, !frozen else { return [] }
        applyAim()
        let d = dt.isFinite ? min(max(dt, 0), TankGame.maxFrameSeconds) : 0
        clock += d
        game.step(dt: d)
        noteHulls()
        if !game.frameFx.isEmpty {
            effects += game.frameFx.map { Effect(kind: $0.kind, x: $0.x, y: $0.y, born: clock) }
        }
        effects.removeAll { clock - $0.born > Self.effectLife($0.kind) }
        return collectNotes()
    }

    /// 허브의 끝내기(창 닫힘 · 게임 바꿈 · [그만두기] · 정지 상한 · 로그아웃) — 그때까지 깬 판으로 결과.
    package mutating func interrupt() -> [TankScreenNote] {
        guard isRunning else { return [] }
        game.interrupt()
        game.releaseAll()
        return collectNotes()
    }

    // MARK: 속

    private mutating func applyAim() {
        if let k = stickAim {
            if game.aim != k { game.aim = k }
            return
        }
        guard let ax = aimX, let ay = aimY, !game.engine.tanks.isEmpty else { return }
        let me = game.engine.tanks[0]
        let k = TankMath.index(ax - me.x, ay - me.y, previous: me.aim)
        if game.aim != k { game.aim = k }
    }

    private mutating func collectNotes() -> [TankScreenNote] {
        var notes: [TankScreenNote] = []
        if game.frameEvents.contains(.checkpoint) {
            notes.append(.checkpoint(game.engine.stage))
        }
        let score = game.engine.score
        if score != reportedScore {
            reportedScore = score
            notes.append(.score(score))
        }
        if game.engine.phase == .result, !reportedFinish {
            reportedFinish = true
            aimX = nil
            aimY = nil
            stickAim = nil
            notes.append(.finished(score))
            notes.append(.playing(false))
        }
        return notes
    }

    /// 처음 각: 나는 위, 적은 나를 겨누는 쪽의 **가까운 축**(엔진이 깔 때 포탑을 나 쪽으로 둔다 — 차체는 4방향으로 서 있다가
    /// 움직이면 그 쪽을 본다. 대각선으로 비스듬히 서 있으면 판이 어수선해 보인다).
    private mutating func seedHullAngles() {
        for (slot, t) in game.engine.tanks.enumerated() {
            hullAngles[slot] = slot == 0 ? -Double.pi / 2 : Self.axisAngle(ofAim: t.aim)
        }
    }

    private mutating func noteHulls() {
        let now = game.engine.tanks
        let before = game.previous.tanks
        // 판을 새로 깔았으면(다음 판 · 맞고 다시) 처음 각으로.
        if game.previous.stage != game.engine.stage || game.previous.attempt != game.engine.attempt || before.count > now.count {
            hullAngles = [:]
            seedHullAngles()
            return
        }
        for slot in now.indices {
            guard slot < before.count else {
                hullAngles[slot] = Self.angle(ofAim: now[slot].aim)
                continue
            }
            let dx = now[slot].x - before[slot].x
            let dy = now[slot].y - before[slot].y
            guard dx != 0 || dy != 0 else { continue }
            hullAngles[slot] = Self.angle(dx: dx, dy: dy)
        }
    }

    /// 방향 번호(0~255, 0 = 오른쪽 · 64 = 아래) → 라디안.
    package static func angle(ofAim k: Int) -> Double { Double(((k % 256) + 256) % 256) * Double.pi / 128 }

    /// 방향 번호 → 가장 가까운 축(0 · π/2 · π · 3π/2). 45° 경계(32 · 96 …)는 시계 방향 쪽 축으로 간다.
    package static func axisAngle(ofAim k: Int) -> Double {
        let quarter = ((((k + 32) % 256) + 256) % 256) / 64
        return Double(quarter) * Double.pi / 2
    }

    /// 이동 → 라디안(8방향으로 자른다 — 벽에 비벼 미끄러질 때 차체가 떨지 않게).
    package static func angle(dx: Int, dy: Int) -> Double {
        let ax = abs(dx)
        let ay = abs(dy)
        // 한 축이 다른 축의 절반도 안 되면 그 축은 0 — 벽 모서리 비켜 가기(한 틱 20u)가 대각선으로 읽히지 않게.
        let sx = ax * 2 >= ay && dx != 0 ? (dx > 0 ? 1 : -1) : 0
        let sy = ay * 2 >= ax && dy != 0 ? (dy > 0 ? 1 : -1) : 0
        return Foundation.atan2(Double(sy), Double(sx))
    }
}
