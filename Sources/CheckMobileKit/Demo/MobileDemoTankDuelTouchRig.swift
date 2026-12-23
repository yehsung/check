#if DEBUG
import CheckCore
import Foundation

/// 데모 `games/tank-duel/touch` — **손가락 시험(XCUITest) 전용** 기기 안 판(DEBUG 전용 · 출시 판에 없다 — 파일 통째가 `#if DEBUG`).
///
/// 12-21 폰 탱크 1:1 이 안 움직인 고장(이동 막대 누름이 코어에 닿지 않음)은 화면 캡처 · 스토어 시험이 못 잡았다. 판 진행 데모
/// (`games/tank-duel/match` — `GamesTankDuelDemoBoard`)는 컴퓨터 둘이 엔진을 바로 돌려 손가락 길(`GamesTankDuelControls` →
/// `GamesStore.setTankDuelMoves` → 코어 `TankDuelStore`)을 지나지 않는다. 이 장면은 **앱의 진짜 탱크 스토어**(`context.tankDuel`)에 판 하나를 세우고
/// 진짜 판 화면(`GamesTankDuelMatchScreen` — 막대 · 겨눔 · 지뢰 · 기권)을 그대로 띄운다. 실제 판과 다른 점은 셋뿐이다.
///   · 서버 state 를 이 파일이 만들어 `applyState` 로 넣는다(시작 시각 · 자리 · 규칙 — 서버가 주는 모양 그대로).
///   · 상대는 같은 기기 안의 되감기 세션(입력 없음 — 가만히 선다)이고, 판 채널은 메모리 허브다(`MemoryLockstepHub`).
///   · 보고(`tank_duel_report`) · 판 조회(`tank_duel_state`)는 장면 픽스처가 'ok' 로만 받는다. 판이 끝나면(내 세션의 끝 확정) 서버 정산 대신
///     끝난 state 를 넣어 결과 화면까지 간다.
/// 손가락이 지나는 길(화면 → GamesStore → 코어 걸쇠 → 엔진)은 하나도 흉내 내지 않는다.
///
/// 〔12-22 입력 연결 검토 ① · ④〕 결과 카드 [다시 하기]도 된다: 판이 끝난 뒤 앱이 같은 상대에게 다시 신청하면(`tank_duel_challenge` 요청이 스텁에
/// 찍힘 · 앱은 로비로 돌아감) 상대가 받아 준 것처럼 **새 판 id** 로 다음 판을 세운다. 둘째 판부터는 실제처럼 **준비 기다림**(시작 시각 없음 ·
/// 상대 준비 전)이 몇 초 있다가 3-2-1 로 간다 — 남은 쥔 값이 손 없이 눌리는가 · 준비 기다림에 댄 엄지가 판이 서면 먹는가를 손가락으로 잰다.
@MainActor
final class GamesTankDuelTouchRig {
    static let peerID = "d0000000-0000-4000-8000-000000000702"
    static let seed: Int64 = 20_261_221
    /// 3-2-1 앞 여유(ms) — 손가락 시험이 3-2-1 동안 막대를 쥐는 갈래를 잴 수 있게 서버보다 1초 길게 준다.
    static let leadMs: Double = 4_000
    /// 둘째 판부터 준비 기다림(초) — 상대 준비 전(시작 시각 없음). 손가락 시험이 이 사이에 막대를 쥔다.
    static let readyWaitSeconds: TimeInterval = 4
    /// 판 규칙 — 실제 규칙(먼저 5점 · 90초 · 연장 30초)에서 시간만 줄였다(시험이 끝까지 가게 — 첫 판 본 시간 25초 · 다음 판 12초 · 연장 5초).
    static let regulationTicks = 25 * 60
    static let rematchRegulationTicks = 12 * 60
    static let overtimeTicks = 5 * 60

    /// 판 번호(1 부터) → 판 id.
    static func matchID(round: Int) -> String { String(format: "d0000000-0000-4000-8000-%012x", 0x7b0 + round) }

    /// 장면 하나에 장치 하나(화면을 다시 열어도 새로 세우지 않는다).
    private static var current: GamesTankDuelTouchRig?

    private let duel: TankDuelStore
    private let hub = MemoryLockstepHub()
    private let peerChannel: MemoryLockstepChannel
    private let peerSeat = TankDuelSeat(side: 1)
    private var peer: TankDuelSession?
    private var peerLatch = TankDuelInputLatch()
    private var peerInbox: [LockstepWireFrame] = []
    private var startUptime: TimeInterval = 0
    private var serverBaseMs: Double = 1_793_699_160_000
    private var epoch: TimeInterval = 0
    private var loop: Task<Void, Never>?
    /// 지금 판 번호 · 그 판이 끝난 state 를 넣었는가 · 끝났을 때 스텁에 찍힌 다시 신청 수 · 다음 판을 세우는 중인가.
    private(set) var round = 1
    private var finishedApplied = false
    private var challengesAtFinish = 0
    private var nextRoundPending = false

    private init(duel: TankDuelStore) {
        self.duel = duel
        peerChannel = MemoryLockstepChannel(hub: hub, wireVersion: LockstepWireFrame.wideVersion)
    }

    /// 판 화면이 처음 보일 때(`GamesStore.tankDuelScreenDidAppear` — 장면이 `touch` 일 때만).
    static func startIfNeeded(_ duel: TankDuelStore) {
        guard current == nil else { return }
        let rig = GamesTankDuelTouchRig(duel: duel)
        current = rig
        rig.start()
    }

    /// 엿보기: 지금 판 번호 · 상대 기기 엔진이 보는 내 탱크 자리(화면 방향 u — 상대에게도 내 이동이 갔는가).
    static var probeRound: Int? { current?.round }
    static var opponentViewOfMe: (x: Int, y: Int)? {
        guard let rig = current, let peer = rig.peer, let seat = rig.duel.match?.seat else { return nil }
        let me = peer.engine.tanks[seat.side]
        return (seat.screenX(engine: me.x), seat.screenY(engine: me.y))
    }

    private var topic: String { "ls:\(TankDuelLockstep.game):\(Self.matchID(round: round))" }
    private var serverNowMs: Double { serverBaseMs + (duel.uptime() - epoch) * 1_000 }

    private func start() {
        let hub = self.hub
        duel.makeChannel = { MemoryLockstepChannel(hub: hub, wireVersion: LockstepWireFrame.wideVersion) }
        epoch = duel.uptime()
        peerChannel.onEvent = { [weak self] event in
            guard case .frame(let frame) = event, !LockstepPinger.isPing(frame) else { return }
            self?.peerInbox.append(frame)
        }
        guard beginPlay() else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.step()
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// 지금 판을 3-2-1 로 세운다(시작 시각 · 둘 다 준비) — 상대 세션 · 상대 채널을 새로 잇는다.
    @discardableResult
    private func beginPlay() -> Bool {
        guard let me = duel.myUserID, let state = Self.decode(stateJSON(me: me, phase: .play)) else {
            print("[AingCheckDemo] 탱크 손가락 판: state 를 못 세웠다(판 \(round))")
            return false
        }
        duel.applyState(state, sentAt: duel.uptime())
        startUptime = duel.uptime() + Self.leadMs / 1_000
        guard let rules = state.rules?.engineRules, let config = state.net?.lockstepConfig else { return false }
        peerInbox = []
        peerLatch = TankDuelInputLatch()
        peer = TankDuelLockstep.session(seat: peerSeat, seed: Self.seed, rules: rules, config: config)
        peer?.setLink(up: true, at: -Self.leadMs / 1_000)
        peerChannel.connect(url: URL(string: "https://\(MobileDemo.host)")!, apiKey: "demo-anon-key", accessToken: "demo", topic: topic)
        finishedApplied = false
        return true
    }

    /// 한 걸음: 허브 건넴(두 쪽) → 상대 세션 프레임(입력 없음) → 상대 장 보내기 → 끝이면 끝난 state → 다시 신청이면 다음 판.
    private func step() {
        hub.deliver()
        if !finishedApplied, var session = peer {
            let t = duel.uptime() - startUptime
            let inbox = peerInbox
            peerInbox = []
            var latch = peerLatch
            let out = session.frame(now: t, inbox: inbox, seat: peerSeat, latch: &latch)
            peerLatch = latch
            peer = session
            if let frame = out.outgoing { peerChannel.send(frame) }
            finishIfDone()
            return
        }
        if finishedApplied { rematchIfAsked() }
    }

    /// 내 세션이 끝을 확정했으면 서버 정산 대신 끝난 state 를 넣는다(결과 화면 · 결과 단추).
    private func finishIfDone() {
        guard let mine = duel.session, mine.final != nil, let result = mine.confirmedState.result, let me = duel.myUserID else { return }
        let finished = Finished(winner: result.winner.map { $0 == 0 ? me : Self.peerID },
                                reason: TankDuelEndReason(result.end).rawValue,
                                scoreL: Int64(mine.confirmedState.scores[0]), scoreR: Int64(mine.confirmedState.scores[1]))
        guard let state = Self.decode(stateJSON(me: me, phase: .finished(finished))) else { return }
        finishedApplied = true
        challengesAtFinish = Self.challengeCount()
        duel.applyState(state, sentAt: duel.uptime())
        peerChannel.disconnect()
    }

    /// [다시 하기]: 앱이 로비로 돌아가(판 접음) 같은 상대에게 다시 신청했으면 — 상대가 받아 준 것처럼 새 판(준비 기다림 → 3-2-1).
    private func rematchIfAsked() {
        guard !nextRoundPending, duel.match == nil, Self.challengeCount() > challengesAtFinish, let me = duel.myUserID else { return }
        nextRoundPending = true
        round += 1
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, let waiting = Self.decode(self.stateJSON(me: me, phase: .readyWait)) else { return }
            self.duel.applyState(waiting, sentAt: self.duel.uptime())
            try? await Task.sleep(for: .seconds(Self.readyWaitSeconds))
            self.beginPlay()
            self.nextRoundPending = false
        }
    }

    /// 스텁이 받은 다시 신청(`tank_duel_challenge`) 수.
    private static func challengeCount() -> Int {
        MobileStubURLProtocol.requests(host: MobileDemo.host).filter { $0.rpcName == "tank_duel_challenge" }.count
    }

    private struct Finished {
        let winner: String?
        let reason: String
        let scoreL: Int64
        let scoreR: Int64
    }

    private enum Phase {
        /// 수락됨 · 상대 준비 전(시작 시각 없음 — 화면 '준비 기다림').
        case readyWait
        /// 둘 다 준비 · 시작 시각(3-2-1 → 판).
        case play
        case finished(Finished)
    }

    /// 서버 `tank_duel_state` 의 state 모양(계약 §5 — 가짜 서버 `TDDServer.state(for:now:)` 와 같은 칸).
    private func stateJSON(me: String, phase: Phase) -> [String: Any] {
        let now = serverNowMs
        let startAt = now + Self.leadMs
        var finished: Finished?
        if case .finished(let f) = phase { finished = f }
        var waiting = false
        if case .readyWait = phase { waiting = true }
        func person(_ id: String, name: String, character: String, platform: String, ready: Bool) -> [String: Any] {
            ["id": id, "display_name": name, "avatar_url": NSNull(), "character": character, "platform": platform, "ready": ready,
             "seq": finished == nil ? 1 : 2, "away_ms": 0, "away_left_ms": 15_000, "final_sent": finished != nil]
        }
        let rules: [String: Any] = ["tick_hz": 60, "regulation_ticks": round == 1 ? Self.regulationTicks : Self.rematchRegulationTicks,
                                    "overtime_ticks": Self.overtimeTicks,
                                    "target_score": 5, "start_intro_ticks": 180, "point_ticks": 45, "respawn_ticks": 45,
                                    "overtime_intro_ticks": 90, "turret_step": 6, "shell_bounces": 3, "fire_cool": 60, "max_shells": 5,
                                    "cap_seconds": 235]
        let net: [String: Any] = ["input_delay": 2, "edge_delay": 4, "rollback_max": 20, "send_hz": 30, "heartbeat_ms": 3_000,
                                  "report_floor_ms": 250, "final_grace_ms": 10_000, "away_budget_ms": 15_000, "stall_ms": 15_000,
                                  "slow_link_rtt_ms": 300]
        var state: [String: Any] = [
            "match_id": Self.matchID(round: round), "status": finished == nil ? "active" : "finished", "stake": 0, "mode": "group",
            "seed": Self.seed, "left_user": me, "my_seat": "L", "engine_version": 1, "net_protocol": 1, "rules": rules, "net": net,
            "server_now_ms": now, "accepted_at_ms": now - 1_000, "ready_deadline_ms": now + 30_000,
            "start_at_ms": waiting ? NSNull() : startAt, "cap_at_ms": NSNull(), "countdown_ms": 3_000, "slow_link": NSNull(), "slow_link_ok": false,
            "me": person(me, name: "아잉러", character: "aing", platform: "ios", ready: true),
            "opponent": person(Self.peerID, name: "별사탕", character: "fox", platform: "android", ready: !waiting),
            "my_device": "this", "ruby_balance": 50,
        ]
        if let finished {
            state["result"] = finished.winner == nil ? "draw" : "decided"
            state["winner"] = finished.winner ?? NSNull()
            state["end_reason"] = finished.reason
            state["score_l"] = finished.scoreL
            state["score_r"] = finished.scoreR
            state["finished_at_ms"] = now
            state["frames"] = NSNull()
        } else {
            state["frames"] = ["on": true, "topic": topic, "event": "in", "send_hz": 30] as [String: Any]
        }
        return state
    }

    private static func decode(_ object: [String: Any]) -> TankDuelServerState? {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase   // 서비스 해석기(`SupabaseWorkService.decoder`)와 같은 규칙
        return try? decoder.decode(TankDuelServerState.self, from: data)
    }
}

/// 손가락 시험 장면 라우트(`games/tank-duel/touch`). 출시 전 화면 캡처 장면(`MobileDemoTankDuelRoute.Scene`)과 따로 둔다.
package enum MobileDemoTankDuelTouchRig {
    package static let route = "games/tank-duel/touch"

    /// 빈 칸 · 앞뒤 슬래시 · 대문자는 다듬는다(다른 데모 라우트와 같은 규약).
    package static func matches(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == route
    }

    /// 지금까지 한 번이라도 쥔 막대 비트(OR) · 코어 걸쇠에 한 번이라도 선 비트(OR) — 손가락이 화면에 닿았는데 코어에 안 닿은 고장을 가른다.
    @MainActor private static var heldEver = 0
    @MainActor private static var bitsEver = 0

    /// 엿보기 한 줄(XCUITest 가 읽는다): 화면 단계 · 걸음 · 내 탱크 자리(화면 방향 u) · 쏜 포탄 수 · 놓은 지뢰 수 · 포탑 · 겨눈 곳 · 쥔 막대 · 코어 걸쇠 비트
    /// (지금 · 지금까지 OR) · 결과.
    @MainActor
    package static func probeLine(_ store: GamesStore) -> String {
        let duel = store.tankDuel
        var parts = ["screen=\(duel.screen)"]
        if let session = duel.session, let seat = duel.match?.seat {
            let e = session.engine
            let me = e.tanks[seat.side]
            parts += ["tick=\(e.tickNo)", "x=\(seat.screenX(engine: me.x))", "y=\(seat.screenY(engine: me.y))",
                      "shots=\(e.nextShellId - 1)", "mines=\(e.nextMineId - 1)", "score=\(e.scores[seat.side]):\(e.scores[1 - seat.side])",
                      // 포탑(화면 방향 번호 0…255) · 겨눈 곳 — 겨눔 막대 손가락 시험이 읽는다(12-21 훑기).
                      "aim=\(seat.screenAim(engine: me.aim))", "aimT=\(seat.screenAim(engine: me.aimTarget))"]
        }
        heldEver |= store.tankDuelHeldMoves
        bitsEver |= duel.latch.move.bits
        parts += ["held=\(store.tankDuelHeldMoves)", "bits=\(duel.latch.move.bits)", "heldEver=\(heldEver)", "bitsEver=\(bitsEver)"]
        // 판 번호(다시 하기 판 = 2 · 3 …) · 상대 기기 엔진이 보는 내 탱크 자리(내 이동이 상대에게도 갔는가 — 12-22 검토 ⑥).
        if let round = GamesTankDuelTouchRig.probeRound { parts.append("round=\(round)") }
        if let seen = GamesTankDuelTouchRig.opponentViewOfMe { parts += ["ox=\(seen.x)", "oy=\(seen.y)"] }
        if let match = duel.match, match.isFinished { parts.append("finished=\(match.outcome.map { "\($0)" } ?? "-")") }
        return parts.joined(separator: " ")
    }
}

#if os(iOS)
import SwiftUI

/// 손가락 시험 장면의 엿보기 한 줄(판 화면 위 · 손가락을 받지 않는다). 0.1초마다 다시 쓴다.
struct GamesTankDuelTouchProbe: View {
    let store: GamesStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let line = MobileDemoTankDuelTouchRig.probeLine(store)
            Text(line)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("tank-touch-probe")
                .accessibilityLabel(line)
        }
        .allowsHitTesting(false)
    }
}
#endif
#endif
