import Foundation

// 아잉 언덕 드라이브 1:1 — 상대 **유령 차** 재생(설계서 §9.3 '유령 그리기' · 계약 §7). 순수 값 타입이라 시험이 시계를 쥐고 두드린다.
//
//  · 받은 프레임(200ms마다 한 장)을 걸음(`t`) 순으로 쌓고, 재생 머리(상대 걸음 단위)를 화면 시간으로 민다.
//  · 머리의 목표 = 최신 프레임 걸음 + (지금 − 도착) × 120 − **30걸음(250ms 늦춤)**. 늦춘 만큼 프레임 두 장 사이를 늘 보간할 수 있다.
//  · 머리가 목표보다 3걸음 넘게 뒤면 1.5배로 따라잡고, 앞서면 0.5배로 늦춘다. 0.6초(72걸음) 넘게 어긋나면 그 자리로 건너뛴다
//    (알까기 재생에서 배운 것 — 늦은 프레임마다 머리를 목표로 순간 이동시키면 유령이 덜컥거린다).
//  · 최신 프레임보다 앞으로는 안 간다(외삽 없음) — 프레임이 끊기면 마지막 자리에 선다.
//  · 위치 x · y 는 직선 보간, 각은 짧은 쪽(4096칸 원)으로 보간. **상태가 바뀌는 두 장 사이 · 순간 이동(넘어진 뒤 4 m 뒤로)**은
//    보간하지 않고 앞 장을 들고 있다가 뒷 장으로 건너뛴다(유령이 뒤로 미끄러지지 않게).
//  · 걸음이 거꾸로인 장 · 번호(`u`)가 이미 본 것 이하인데 걸음도 앞서지 않는 장은 버린다(순서 늦은 장). 번호가 작아도 걸음이 앞서면
//    받는다 — 상대 앱을 다시 켜면 번호가 1 부터 다시 센다.
//  · 마지막 프레임 도착이 1초 넘게 지나면 `isStale` — 화면은 유령을 0.2 로 흐리게 하고 '연결 확인 중' 을 띄운다.
//  · 넘어진 횟수는 프레임 상태가 달림(0) → 넘어짐 멈춤(1) 으로 바뀐 수다(표시 전용 — 판정은 서버 거리만).

package struct HillDuelGhost: Equatable, Sendable {
    /// 재생 늦춤(걸음) = 250ms × 120.
    package static let delayTicks = 30
    /// 이만큼(초) 프레임이 안 오면 흐리게.
    package static let staleSeconds: Double = 1
    package static let catchUpRate: Double = 1.5
    package static let slowDownRate: Double = 0.5
    /// 이만큼(걸음) 넘게 어긋나면 건너뛴다(0.6초).
    package static let jumpLagTicks: Double = 72
    /// 쌓아 두는 프레임 수(약 5초).
    package static let keep = 24
    /// 한 걸음에 차가 갈 수 있는 거리(m)의 넉넉한 상한 — 이보다 멀리 떨어진 두 장은 순간 이동으로 본다(엔진 최고 20 m/s 의 1.5배).
    package static let maxMetersPerTick: Double = 0.25
    package static let stepsPerSecond = Double(HillGame.stepsPerSecond)

    package struct Sample: Equatable, Sendable {
        package var frame: HillDuelFrame
        package var arrival: TimeInterval
    }

    /// 그릴 자세(세계 m, y 위 · 각 라디안 반시계 +).
    package struct Pose: Equatable, Sendable {
        package var x: Double
        package var y: Double
        package var angle: Double
        package var status: HillGame.DuelStatus
        package var distance: Int
    }

    package private(set) var samples: [Sample] = []
    /// 재생 머리(상대 엔진 걸음). 첫 프레임 전 nil.
    package private(set) var playhead: Double?
    package private(set) var lastAdvance: TimeInterval?
    package private(set) var lastArrival: TimeInterval?
    package private(set) var lastSeq = 0
    package private(set) var crashCount = 0
    package private(set) var lastStatus: HillGame.DuelStatus?

    package init() {}

    package var latest: HillDuelFrame? { samples.last?.frame }

    /// 프레임 한 장을 받는다. 걸음이 거꾸로면 버리고, 번호(`u`)가 이미 본 것 이하인데 걸음도 앞서지 않으면 버린다(늦게 온 장). 받았으면 true.
    /// 번호가 작아도 **걸음이 앞선 장은 받는다** — 상대 앱이 판 중에 죽었다 다시 켜지면 번호가 1 부터 다시 세는데, 번호만 보면 남은 판 내내
    /// 유령이 '연결 확인 중'에 멈춘다(12-07 안드로이드 검토 · 맥 · 아이폰도 같은 자리). 다시 켠 엔진은 출발부터 다시 굴러 금방 앞 걸음을 넘는다.
    /// 순서 늦은 장(한 앱의 번호 · 걸음은 같이 는다)은 걸음이 뒤라 그대로 버려진다.
    @discardableResult
    package mutating func receive(_ frame: HillDuelFrame, at now: TimeInterval) -> Bool {
        let newest = samples.last?.frame
        if let newest, frame.tick < newest.tick { return false }
        if frame.seq <= lastSeq, frame.tick <= (newest?.tick ?? Int.max) { return false }
        lastSeq = frame.seq
        if lastStatus == .running, frame.status == .respawning { crashCount += 1 }
        lastStatus = frame.status
        samples.append(Sample(frame: frame, arrival: now))
        if samples.count > Self.keep { samples.removeFirst(samples.count - Self.keep) }
        lastArrival = now
        return true
    }

    /// 머리가 지금 있어야 할 걸음(최신 프레임 걸음 + 흐른 시간 − 늦춤).
    package func target(at now: TimeInterval) -> Double? {
        guard let last = samples.last else { return nil }
        let since = max(0, now - last.arrival)
        return Double(last.frame.tick) + since * Self.stepsPerSecond - Double(Self.delayTicks)
    }

    /// 화면 한 프레임 — 머리를 민다. 첫 부름은 목표 자리에 선다.
    package mutating func advance(to now: TimeInterval) {
        guard let target = target(at: now), let first = samples.first?.frame, let last = samples.last?.frame else { return }
        let dt = lastAdvance.map { max(0, min(0.25, now - $0)) } ?? 0
        lastAdvance = now
        var head = playhead ?? target
        let lag = target - head
        let rate = lag > 3 ? Self.catchUpRate : (lag < -3 ? Self.slowDownRate : 1)
        head += dt * Self.stepsPerSecond * rate
        if abs(target - head) > Self.jumpLagTicks { head = target }
        playhead = min(max(head, Double(first.tick)), Double(last.tick))
    }

    package func isStale(at now: TimeInterval) -> Bool {
        guard let lastArrival else { return false }
        return now - lastArrival > Self.staleSeconds
    }

    /// 지금 머리 자리의 자세(프레임이 없으면 nil).
    package func pose() -> Pose? {
        guard let head = playhead, let firstSample = samples.first else { return nil }
        guard let i = samples.lastIndex(where: { Double($0.frame.tick) <= head }) else { return Self.pose(of: firstSample.frame) }
        let a = samples[i].frame
        guard i + 1 < samples.count else { return Self.pose(of: a) }
        let b = samples[i + 1].frame
        let span = Double(b.tick - a.tick)
        guard span > 0 else { return Self.pose(of: b) }
        let dx = Double(b.xCentimeters - a.xCentimeters) / 100
        let dy = Double(b.yCentimeters - a.yCentimeters) / 100
        // 상태가 바뀌는 두 장 · 순간 이동은 보간하지 않는다 — 앞 장을 들고 있다가 뒷 장으로 건너뛴다.
        if a.status != b.status || (dx * dx + dy * dy).squareRoot() > span * Self.maxMetersPerTick + 1 {
            return Self.pose(of: a)
        }
        let f = min(max((head - Double(a.tick)) / span, 0), 1)
        let turn = Double(HillDuelFrame.angleSteps)
        var delta = Double((b.angle4096 - a.angle4096) % HillDuelFrame.angleSteps)
        if delta > turn / 2 { delta -= turn }
        if delta < -turn / 2 { delta += turn }
        let angleUnits = Double(a.angle4096) + delta * f
        return Pose(x: Double(a.xCentimeters) / 100 + dx * f, y: Double(a.yCentimeters) / 100 + dy * f,
                    angle: angleUnits / turn * 2 * .pi, status: a.status, distance: a.distance)
    }

    package static func pose(of frame: HillDuelFrame) -> Pose {
        Pose(x: Double(frame.xCentimeters) / 100, y: Double(frame.yCentimeters) / 100,
             angle: Double(frame.angle4096) / Double(HillDuelFrame.angleSteps) * 2 * .pi, status: frame.status,
             distance: frame.distance)
    }
}
