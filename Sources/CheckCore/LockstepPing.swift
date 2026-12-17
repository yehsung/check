import Foundation

// 준비 전 왕복 재기(계약 §6-2 "판 채널에 붙어 핑 10번(broadcast 메아리)" → 준비 보고 `p_rtt_ms` = 왕복 p90).
//
// broadcast 는 `self:false` 라 내 장이 나에게 돌아오지 않는다 — 메아리는 **상대가** 실어 준다. 그래서 따로 된 이벤트를 만들지 않고
// 입력 장 v1 모양(`in`) 그대로 '빈 장'을 핑으로 쓴다(서버는 장을 읽지 않는다 · 폰 · 안드로이드도 같은 해석기로 받는다):
//   핑 = {s: 내 자리, q: 핑 번호(1부터), c: 0, m: 0, e: 받은 상대 핑 번호(없으면 −1), h: 그 뒤 ms, a: [0, 0], g: 빈 두 갈래}
// **받은 끝 `a` 가 [0, 0]** 인 장은 핑이다 — 세션 장은 받은 끝이 언제나 입력 지연 D · De(≥ 4) 이상이라 섞이지 않는다
// (`LockstepRemoteStream.contig` 가 D 에서 시작). 핑은 세션에 넣지 않는다.
// 표본 = 지금 − 그 핑을 보낸 때 − h(상대가 들고 있던 시간). 10개 모이면 p90(`LockstepDelays.p90`)으로 준비를 낸다.
// 판이 서기 전까지는 표본을 다 모은 뒤에도 느리게 계속 보낸다 — 상대도 내 메아리가 있어야 10개를 모은다.
// 참을성 시계(8초)는 **상대 핑을 처음 받은 때** 연다(12-08 — 판 채널에 붙고 상대가 채널에 들어온 것을 안 뒤). 상대가 늦게 들어온
// 시간은 참을성을 깎지 않는다. 상대가 끝내 안 보이면 준비를 내지 않는다(서버 30초 준비 안 함 — 판돈은 돌려준다).

package nonisolated struct LockstepPinger: Equatable, Sendable {
    /// 준비에 쓰는 표본 수(계약 §6-2).
    package static let samplesWanted = 10
    /// 핑 간격(초) — 모으는 동안 · 다 모은 뒤.
    package static let interval: Double = 0.1
    package static let idleInterval: Double = 0.25
    /// 상대 핑을 처음 받고 이만큼 지나도 10개가 안 모이면 모인 것으로 낸다(하나도 없으면 `fallbackRTTMs`).
    package static let patienceSeconds: Double = 8
    /// 표본이 하나도 없을 때 준비에 싣는 왕복(ms) — 상대가 보인 뒤 8초 동안 메아리가 하나도 안 왔으니 왕복은 적어도 8초다(12-07 K5:
    /// 느린 연결로 보고 경고를 띄운다). 잰 값이 아니라 느린 연결 카드는 이 값에 'ms' 대신 '응답이 없어요' 를 쓴다(12-08). 느린 연결 문턱(`> 300`)을 넘고, 서버는 이 값으로 D/De 를 가장 크게(10 · 14) 잡는다. 계약 범위 0~60000 안.
    package static let fallbackRTTMs = Int64((patienceSeconds * 1_000).rounded())

    package let side: Int64
    /// 핑 장의 판(축구 1 · 탱크 2 — 세션 장과 같은 판으로 보낸다).
    package let wireVersion: Int64
    package private(set) var seq: Int64 = 0
    package private(set) var samplesMs: [Int64] = []
    /// 보낸 핑 시각(q → 초).
    private var sentAt: [Int64: Double] = [:]
    /// 마지막으로 받은 상대 핑 번호 · 받은 때.
    private var lastPeerSeq: Int64 = -1
    private var lastPeerAt: Double?
    private var nextSendAt: Double?
    /// 참을성 시계를 연 때 = 상대 핑을 처음 받은 때(12-08). 핑은 판 채널에 붙어 있어야만 받으니 '내가 붙음'도 함께 뜻한다.
    /// 옛 시계는 내 첫 핑(붙지 못했어도)부터 셌다 — 내가 먼저 붙고 상대가 7초 뒤 들어오면 1초 만에 메아리 없음(8000)으로 준비해
    /// 멀쩡한 연결에 느린 연결 카드가 섰다.
    package private(set) var startedAt: Double?

    package init(side: Int, wireVersion: Int64 = LockstepWireFrame.version) {
        self.side = Int64(side)
        self.wireVersion = wireVersion
    }

    /// 핑 장인가(받은 끝 [0, 0]).
    package static func isPing(_ f: LockstepWireFrame) -> Bool { f.acks.count == 2 && f.acks[0] == 0 && f.acks[1] == 0 }

    package var isComplete: Bool { samplesMs.count >= Self.samplesWanted }

    /// 준비에 실을 왕복(ms) — 10개 모였거나 참을성이 다 됐을 때만. 아니면 nil(더 기다린다).
    package func readyRTT(now: Double) -> Int64? {
        if isComplete { return LockstepDelays.p90(samplesMs) ?? Self.fallbackRTTMs }
        guard let startedAt, now - startedAt >= Self.patienceSeconds else { return nil }
        return LockstepDelays.p90(samplesMs) ?? Self.fallbackRTTMs
    }

    /// 보낼 핑(때가 아니면 nil).
    package mutating func next(now: Double) -> LockstepWireFrame? {
        if let due = nextSendAt, now < due - 0.0005 { return nil }
        nextSendAt = now + (isComplete ? Self.idleInterval : Self.interval)
        seq += 1
        sentAt[seq] = now
        if sentAt.count > 64, let oldest = sentAt.keys.min() { sentAt[oldest] = nil }
        let hold = lastPeerAt.map { Int64(min(max((now - $0) * 1_000, 0), 600_000).rounded()) } ?? 0
        let empty = LockstepWireRun(start: 1, values: [])
        return LockstepWireFrame(side: side, seq: seq, cur: 0, lead10: 0, echo: lastPeerSeq, holdMs: lastPeerSeq >= 0 ? hold : 0,
                                 acks: [0, 0], held: empty, edge: empty, wireVersion: wireVersion)
    }

    /// 상대 핑 하나(내 자리에서 온 장 · 핑 아닌 장은 무시).
    /// 메아리는 **마지막으로 받은** 상대 번호다(가장 큰 번호가 아니라). 상대가 판 전에 앱을 다시 켜면 핑 번호가 1 부터 다시
    /// 시작하는데, 큰 번호를 붙들면 옛 번호만 메아리쳐 상대의 새 핑 표가 그 번호를 모른다 — 상대는 표본을 하나도 못 모으고
    /// 8초 뒤 `fallbackRTTMs`(8000ms)로 준비해 연결이 멀쩡한데도 느린 연결 경고가 뜬다. 같은 번호 두 번은 처음 받은 때를 둔다.
    package mutating func receive(_ f: LockstepWireFrame, now: Double) {
        guard Self.isPing(f), f.side == 1 - side, f.wireVersion == wireVersion else { return }
        if startedAt == nil { startedAt = now }
        if f.seq != lastPeerSeq {
            lastPeerSeq = f.seq
            lastPeerAt = now
        }
        if f.echo >= 1, let at = sentAt.removeValue(forKey: f.echo) {
            let ms = Int64(((now - at) * 1_000 - Double(f.holdMs)).rounded())
            samplesMs.append(min(max(ms, 0), 60_000))
        }
    }
}
