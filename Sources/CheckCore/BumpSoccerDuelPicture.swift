import Foundation

// 1:1 판 그림 한 장의 재료(화면 방향 — 나는 늘 왼쪽 · 연보라). 엔진 · 세션은 자리(L/R) 기준이라 여기서 한 번 뒤집는다:
//  · 예측 상태(`session.engine`)에 되감기 따라붙기 어긋남(`smoothOffsets` — 공 · 상대 몸, L2)을 **먼저** 더하고,
//  · 그 뒤에 x → 292 − x(내가 R 이면 — `BumpSoccerSeat.screenX(points:)`, 보간 · 어긋남 **뒤에**).
//  · '골!' 은 확정된 골(`goalFlash`)에서만 · 점수판은 확정 상태에서만(계약 §6-5). 시계 · 단계는 예측 상태(판이 흐르는 그대로).
// 맥 화면(`BumpSoccerScene(duel:)`)과 시험이 같은 값을 읽는다.

package nonisolated struct BumpSoccerDuelPicture: Equatable, Sendable {
    package var backdrop: BumpSoccerBackdrop
    package var pose: BumpSoccerPose
    package var ballVX: Double
    package var ballVY: Double
    package var leftKicking: Bool
    package var rightKicking: Bool
    package var leftAirborne: Bool
    package var rightAirborne: Bool
    package var tick: Int64
    package var phase: BumpSoccerPhase
    package var phaseLeft: Int64
    package var introTicks: Int64
    /// 확정된 골(화면 자리 · 자책골 · 골 뒤 걸음). 골 연출 시간(90걸음) 안에서만.
    package var goal: (scorer: Int, own: Bool, since: Int64)?
    package var goldenSince: Int64?
    /// 살아 있는 연출(화면 좌표로 뒤집은 것).
    package var effects: [BumpSoccerEffect]
    package var myGoals: Int64
    package var theirGoals: Int64
    package var secondsLeft: Int64
    package var golden: Bool
    package var showsMeMarker: Bool
    package var countdownDigit: Int?

    package static func == (a: BumpSoccerDuelPicture, b: BumpSoccerDuelPicture) -> Bool {
        a.backdrop == b.backdrop && a.pose == b.pose && a.ballVX == b.ballVX && a.ballVY == b.ballVY && a.leftKicking == b.leftKicking
            && a.rightKicking == b.rightKicking && a.leftAirborne == b.leftAirborne && a.rightAirborne == b.rightAirborne
            && a.tick == b.tick && a.phase == b.phase && a.phaseLeft == b.phaseLeft && a.introTicks == b.introTicks
            && a.goal?.scorer == b.goal?.scorer && a.goal?.own == b.goal?.own && a.goal?.since == b.goal?.since
            && a.goldenSince == b.goldenSince && a.effects == b.effects && a.myGoals == b.myGoals && a.theirGoals == b.theirGoals
            && a.secondsLeft == b.secondsLeft && a.golden == b.golden && a.showsMeMarker == b.showsMeMarker
            && a.countdownDigit == b.countdownDigit
    }

    /// '나 ▼' 를 보이는 걸음(시작 연출 뒤 1초 — 연습과 같다).
    package static let meMarkerTicks: Int64 = 120

    /// 세션 · 자리 · 확정 값 → 그림 재료.
    package init(session: BumpSoccerDuelSession, seat: BumpSoccerSeat, backdrop: BumpSoccerBackdrop,
                 goalFlash: BumpSoccerDuelGoalFlash?, goldenTick: Int64?, effects: [BumpSoccerEffect], countdownDigit: Int?) {
        let game = session.engine
        let u = Double(BumpSoccerConst.unit)
        let offsets = session.smoothOffsets
        let ballOff = offsets.indices.contains(BumpSoccerLockstep.smoothBall) ? offsets[BumpSoccerLockstep.smoothBall] : LockstepPoint(x: 0, y: 0)
        let peerOff = offsets.indices.contains(BumpSoccerLockstep.smoothPeer) ? offsets[BumpSoccerLockstep.smoothPeer] : LockstepPoint(x: 0, y: 0)
        let me = game.body(seat.side)
        let peer = game.body(1 - seat.side)
        pose = BumpSoccerPose(ballX: seat.screenX(points: Double(game.ball.x) / u + ballOff.x),
                              ballY: Double(game.ball.y) / u + ballOff.y,
                              leftX: seat.screenX(points: Double(me.x) / u), leftY: Double(me.y) / u,
                              rightX: seat.screenX(points: Double(peer.x) / u + peerOff.x), rightY: Double(peer.y) / u + peerOff.y)
        self.backdrop = backdrop
        let perSecond = Double(BumpSoccerConst.tickHz) / u
        ballVX = Double(seat.screenVX(units: game.ball.vx)) * perSecond
        ballVY = Double(game.ball.vy) * perSecond
        leftKicking = me.kickT > 0
        rightKicking = peer.kickT > 0
        leftAirborne = !me.grounded
        rightAirborne = !peer.grounded
        tick = game.tickNo
        phase = game.phase
        phaseLeft = game.phaseLeft
        introTicks = game.rules.introTicks
        if let flash = goalFlash {
            let since = game.tickNo - flash.tick
            goal = (0..<BumpSoccerConst.goalFreeze).contains(since) ? (flash.screenScorer, flash.own, since) : nil
        } else {
            goal = nil
        }
        if let goldenTick, game.phase == .goldenFreeze { goldenSince = max(0, game.tickNo - goldenTick) } else { goldenSince = nil }
        self.effects = effects.filter { game.tickNo - $0.tick < $0.lifeTicks && game.tickNo >= $0.tick }.map { fx in
            let screenSide = fx.side == seat.side ? 0 : 1
            let deg = seat == .left ? fx.degrees : 180 - fx.degrees
            return BumpSoccerEffect(kind: fx.kind, side: screenSide, x: seat.screenX(points: fx.x), y: fx.y, degrees: deg, tick: fx.tick)
        }
        let confirmed = session.confirmedState
        myGoals = seat.myGoals(confirmed)
        theirGoals = seat.theirGoals(confirmed)
        secondsLeft = game.secondsLeft
        golden = game.golden
        showsMeMarker = game.phase == .intro || (game.tickNo < game.rules.introTicks + Self.meMarkerTicks && game.phase == .live)
        self.countdownDigit = countdownDigit
    }
}

extension BumpSoccerDuelStore {
    /// 지금 그림 재료(판이 섰을 때만).
    package func picture(at now: TimeInterval) -> BumpSoccerDuelPicture? {
        guard let session, let match, let seat = match.seat else { return nil }
        return BumpSoccerDuelPicture(session: session, seat: seat, backdrop: match.backdrop, goalFlash: goalFlash, goldenTick: goldenTick,
                                     effects: effects, countdownDigit: countdownDigit(at: now))
    }
}
