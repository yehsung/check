import Foundation

// 1:1 판 그림 한 장의 재료(축구 `BumpSoccerDuelPicture` 와 같은 자리). 엔진 · 세션은 자리 0/1 기준이고, 화면은 늘 **내가 아래쪽**이다
// (자리 1 은 판을 180° 돌려 본다 — `TankDuelSeat`). 그리는 쪽이 `seat` 로 한 번 돌린다:
//  · 예측 상태(`session.engine`) 그대로 그리고, 상대 탱크에만 되감기 따라붙기 어긋남(`peerOffset`, pt · 엔진 방향)을 더한 뒤 돌린다.
//  · 점수판은 확정 상태에서만, '맞혔어요 · 1점' 띠는 확정된 점수(`pointFlash`)에서만(축구 '골!' 과 같은 규칙 — 되감기로 사라질 맞음을
//    먼저 보이지 않는다). 시계 · 멈춤 세기 · '연장' 띠는 예측 상태(판이 흐르는 그대로).
//  · 판이 끝나도 엔진 결과는 띄우지 않는다 — 결과는 서버 state 로 결과 카드가 그린다.
package nonisolated struct TankDuelPicture: Equatable, Sendable {
    /// 확정된 점수 띠 한 장.
    package struct PointShow: Equatable, Sendable {
        /// 넣은 쪽(화면 기준 — 0 나 · 1 상대).
        package var screenScorer: Int
        package var text: String
        /// 점수 걸음 뒤 지난 걸음.
        package var since: Int
    }

    package var engine: TankDuelEngine
    package var seat: TankDuelSeat
    package var peerOffset: LockstepPoint
    package var hud: TankDuelHUD
    package var point: PointShow?
    package var effects: [TankDuelEffect]
    package var countdownDigit: Int?

    /// 세션 · 자리 · 확정 값 → 그림 재료.
    package init(session: TankDuelSession, seat: TankDuelSeat, pointFlash: TankDuelPointFlash?, effects: [TankDuelEffect],
                 countdownDigit: Int?) {
        let e = session.engine
        engine = e
        self.seat = seat
        let offsets = session.smoothOffsets
        peerOffset = offsets.indices.contains(TankDuelLockstep.smoothPeer) ? offsets[TankDuelLockstep.smoothPeer] : LockstepPoint(x: 0, y: 0)
        let confirmed = session.confirmedState
        var hud = TankDuelHUD(engine: e, mySlot: seat.side)
        hud.myScore = confirmed.scores[seat.side]
        hud.theirScore = confirmed.scores[1 - seat.side]
        if e.phase == .point || e.phase == .finished {
            hud.banner = nil
            hud.outcome = nil
            hud.resultLine = nil
        }
        let show = e.rules.pointTicks + e.rules.respawnTicks
        if let flash = pointFlash, case let since = e.tickNo - Int(flash.tick), (0..<show).contains(since) {
            let text = TankDuelHUD.pointText(confirmed.lastPoint, me: seat.side) ?? (flash.screenScorer == 0 ? "맞혔어요 · 1점" : "맞았어요")
            point = PointShow(screenScorer: flash.screenScorer, text: text, since: since)
        } else {
            point = nil
        }
        self.hud = hud
        self.effects = effects.filter { e.tickNo >= Int($0.tick) && e.tickNo - Int($0.tick) < Self.effectTicks }
        self.countdownDigit = countdownDigit
    }

    /// 판이 서기 전 · 세션 없이 끝난 판의 배경 — 엔진(보통 막 깐 판) 그대로, 어긋남 · 띠 · 연출 없이.
    package init(preview e: TankDuelEngine, seat: TankDuelSeat) {
        engine = e
        self.seat = seat
        peerOffset = LockstepPoint(x: 0, y: 0)
        hud = TankDuelHUD(engine: e, mySlot: seat.side)
        point = nil
        effects = []
        countdownDigit = nil
    }

    /// 연출 하나가 사는 걸음(0.5초).
    package static let effectTicks = 30
}

extension TankDuelStore {
    /// 지금 그림 재료(판이 섰을 때만).
    package func picture(at now: TimeInterval) -> TankDuelPicture? {
        guard let session, let match, let seat = match.seat else { return nil }
        return TankDuelPicture(session: session, seat: seat, pointFlash: pointFlash, effects: effects, countdownDigit: countdownDigit(at: now))
    }
}

extension TankDuelEngine {
    /// 화면 방향 사본 — 자리 1 이면 판을 180° 돌린 모습(칸 · 탱크 · 포탄 · 지뢰 · 연출 자리 · 포탑 · 이동 방향).
    /// **그리기 전용**이다: 걸음을 돌리거나 지문 · 판정에 쓰지 않는다(자리 0 은 그대로 돌려준다).
    package func screenView(seat: TankDuelSeat) -> TankDuelEngine {
        guard seat.rotated else { return self }
        var v = self
        v.cells = Array(cells.reversed())
        for i in v.tanks.indices {
            v.tanks[i].x = seat.screenX(engine: tanks[i].x)
            v.tanks[i].y = seat.screenY(engine: tanks[i].y)
            v.tanks[i].aim = seat.screenAim(engine: tanks[i].aim)
            v.tanks[i].aimTarget = seat.screenAim(engine: tanks[i].aimTarget)
            v.tanks[i].facing = seat.engineMove(screen: tanks[i].facing)
        }
        for i in v.shells.indices {
            v.shells[i].x = seat.screenX(engine: shells[i].x)
            v.shells[i].y = seat.screenY(engine: shells[i].y)
            v.shells[i].vx = -shells[i].vx
            v.shells[i].vy = -shells[i].vy
        }
        for i in v.mines.indices {
            v.mines[i].x = seat.screenX(engine: mines[i].x)
            v.mines[i].y = seat.screenY(engine: mines[i].y)
        }
        v.fx = fx.map { TankFx(kind: $0.kind, x: seat.screenX(engine: $0.x), y: seat.screenY(engine: $0.y)) }
        return v
    }
}
