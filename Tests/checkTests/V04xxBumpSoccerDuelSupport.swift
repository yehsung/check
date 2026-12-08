import Foundation
import Testing
@testable import check
@testable import CheckCore

// 아잉 박치기 축구 1:1 시험 받침 — **계약을 계산하는 가짜 서버** + 가상 시계 + 호스트 + 스토어 조립(언덕 맥 0e7a0174 왕복 시험 꼴).
//
// 가짜 서버는 CONTRACT-bump-soccer.md §2(판정 순서) · §4.5(보고) · §5(state) 를 그대로 **계산**한다: 첫 보고 = 준비 · 둘째 준비에 큰 왕복으로
// D/De 와 느린 연결(> 300) · 느린 연결 [계속] 둘이면 +3초 시작 · [그만두기]나 15초 무응답이면 slow_link · 30초 안 준비 없으면 no_show ·
// 하트비트 간격 > 4초면 (간격 − 3초)를 자리 비움에 더함(away 가 먼저 왔으면 그 시각부터 전부) · 합 15초면 disconnect · 두 최종 보고를
// 늦음 값만 빼고 견줌(같으면 정산 · 다르면 void_dispute) · seq 는 늘기만(아니면 stale). 시험 DB 는 쓰지 않는다(이 갈래 규칙).

/// 잠금으로 지키는 가상 시계(스텁 처리기는 다른 스레드에서 읽는다).
final class BSDClock: @unchecked Sendable {
    private let lock = NSLock()
    private var wallSeconds: Double = 1_800_000_000
    private var upSeconds: Double = 7_000
    var wall: Double { lock.lock(); defer { lock.unlock() }; return wallSeconds }
    var up: Double { lock.lock(); defer { lock.unlock() }; return upSeconds }
    var nowMs: Int { Int((wall * 1_000).rounded()) }
    func advance(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        wallSeconds += seconds
        upSeconds += seconds
    }
}

final class BSDServer: @unchecked Sendable {
    /// 시험 전용: 서버 K4 막음(최종 보고 뒤 기권 거절)을 끈 옛 서버 흉내.
    var allowsResignAfterFinal = false
    struct Player {
        var readyAt: Int?
        var rtt: Int?
        var seq = 0
        var lastSeen: Int?
        var awayMs = 0
        var awayFrom: Int?
        var final: [String: Any]?
        var slow: String?
        var beats = 0
        var platform: String?
        /// 판 중 두 보고 사이 가장 긴 틈(ms).
        var maxGap = 0
    }

    struct Match {
        var id: String
        var challenger: String
        var opponent: String
        var stake: Int
        var status = "pending"
        var createdAt: Int
        var acceptedAt: Int?
        var startAt: Int?
        var finishedAt: Int?
        var result: String?
        var winner: String?
        var endReason: String?
        var endNote: String?
        var goals: (l: Int, r: Int)?
        var slowDeadline: Int?
        var slowRTT: Int?
        var slowOK = false
        var delay: (d: Int, de: Int)?
        var players: [String: Player] = [:]
    }

    let clock: BSDClock
    let seed: Int64
    /// 판 규칙(state.rules) — 시험은 본 시간을 줄여 빨리 끝낸다.
    let rules: [String: Any]
    /// 이 사람의 최종 보고 지문을 바꿔 적는다(다른 엔진 · 고친 앱 흉내 → 두 보고가 다름).
    var tamperFinalOf: String?
    /// 이 사람에게는 `my_device: "other"` 로 답한다(같은 계정의 다른 기기 흉내).
    var otherDeviceFor: Set<String> = []
    /// `frames` 를 null 로 답한다(입력 채널 스위치 꺼짐 흉내).
    var framesOff = false
    /// 신청을 이 상태로 거절한다(그룹 게임 막기 `game_blocked` · `target_game_blocked` 흉내).
    var challengeRefusal: String?
    private let lock = NSLock()
    private(set) var match: Match?
    private(set) var requestCount = 0
    private(set) var log: [(user: String, rpc: String, kind: String?, at: Int, args: [String: Any], status: String)] = []

    init(clock: BSDClock, seed: Int64 = 20_261_207, liveTicks: Int = 1_200, goldenTicks: Int = 600) {
        self.clock = clock
        self.seed = seed
        rules = ["tick_hz": 120, "live_ticks": liveTicks, "golden_ticks": goldenTicks, "win_goals": 5, "intro_ticks": 60,
                 "golden_reset": true, "cap_seconds": 180]
    }

    func snapshot() -> (match: Match?, requests: Int) {
        lock.lock(); defer { lock.unlock() }
        return (match, requestCount)
    }

    func calls(_ user: String? = nil, rpc: String? = nil, kind: String? = nil)
        -> [(user: String, rpc: String, kind: String?, at: Int, args: [String: Any], status: String)] {
        lock.lock(); defer { lock.unlock() }
        return log.filter { (user == nil || $0.user == user) && (rpc == nil || $0.rpc == rpc) && (kind == nil || $0.kind == kind) }
    }

    func setOtherDevice(_ users: Set<String>) { lock.lock(); otherDeviceFor = users; lock.unlock() }
    func setFramesOff(_ off: Bool) { lock.lock(); framesOff = off; lock.unlock() }
    func setChallengeRefusal(_ status: String?) { lock.lock(); challengeRefusal = status; lock.unlock() }

    // MARK: 처리기

    func handle(caller: String, rpc: String, body: String) -> GomokuStubProtocol.Reply? {
        lock.lock(); defer { lock.unlock() }
        requestCount += 1
        let args = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
        let now = clock.nowMs
        settle(now: now)
        let object: Any
        switch rpc {
        case "bump_soccer_min_build":
            object = 1
        case "bump_soccer_lobby":
            object = lobby(caller: caller, now: now)
        case "bump_soccer_challenge":
            if let refusal = challengeRefusal {
                object = ["status": refusal, "server_now_ms": now] as [String: Any]
                break
            }
            let opponent = ((args["p_opponent"] as? String) ?? "").lowercased()
            let id = "5ccee000-0000-4000-8000-00000000b0b0"
            match = Match(id: id, challenger: caller, opponent: opponent, stake: (args["p_stake"] as? Int) ?? 0, createdAt: now)
            object = ["status": "ok", "match_id": id, "expires_at_ms": now + 60_000, "server_now_ms": now] as [String: Any]
        case "bump_soccer_cancel":
            if var m = match, m.status == "pending", m.challenger == caller { m.status = "cancelled"; match = m }
            object = ["status": "ok", "server_now_ms": now] as [String: Any]
        case "bump_soccer_respond":
            object = respond(caller: caller, id: args["p_match_id"] as? String, accept: (args["p_accept"] as? Bool) ?? false, now: now)
        case "bump_soccer_report":
            object = report(caller: caller, args: args, now: now)
        case "bump_soccer_state":
            guard let m = match, m.id == (args["p_match_id"] as? String)?.lowercased(),
                  m.challenger == caller || m.opponent == caller else { object = ["status": "not_found"]; break }
            object = ["status": "ok", "state": state(for: caller, now: now)] as [String: Any]
        case "bump_soccer_resign":
            object = resign(caller: caller, id: args["p_match_id"] as? String, reason: args["p_reason"] as? String, now: now)
        case "bump_soccer_ranking":
            object = ["status": "ok", "server_now_ms": now, "rows": [] as [Any],
                      "me": ["rank": NSNull(), "wins": 0, "losses": 0, "draws": 0, "points": 0]] as [String: Any]
        default:
            return nil
        }
        let status = ((object as? [String: Any])?["status"] as? String) ?? "-"
        log.append((caller, rpc, args["p_kind"] as? String, now, args, status))
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
        return GomokuStubProtocol.Reply(body: String(decoding: data, as: UTF8.self))
    }

    private func lobby(caller: String, now: Int) -> [String: Any] {
        var incoming: [[String: Any]] = []
        var outgoing: Any = NSNull()
        var active: Any = NSNull()
        if let m = match {
            if m.status == "pending", now < m.createdAt + 60_000 {
                let row: [String: Any] = ["match_id": m.id, "stake": m.stake, "expires_at_ms": m.createdAt + 60_000,
                                          "engine_version": 1, "net_protocol": 1,
                                          "from": ["id": m.challenger, "display_name": name(m.challenger, m), "character": "fox"],
                                          "to": ["id": m.opponent, "display_name": name(m.opponent, m), "character": "aing"]]
                if m.opponent == caller { incoming.append(row) }
                if m.challenger == caller { outgoing = row }
            }
            if m.status == "active", m.challenger == caller || m.opponent == caller { active = m.id }
        }
        let others = ["0000000a-0000-4000-8000-00000000000a", "0000000b-0000-4000-8000-00000000000b"].filter { $0 != caller }
        let users: [[String: Any]] = others.map {
            ["id": $0, "display_name": $0.hasPrefix("0000000a") ? "도전자" : "받는사람", "character": "fox", "capable": true,
             "is_working": false, "in_match": false]
        }
        return ["status": "ok", "server_now_ms": now, "stakes": [0], "engine_version": 1, "net_protocol": 1, "rules": rules,
                "me": ["ruby_balance": 50, "wins": 2, "losses": 1, "draws": 0, "active_match_id": active, "incoming": incoming,
                       "outgoing": outgoing, "dispute_hold": false] as [String: Any],
                "users": users]
    }

    private func name(_ id: String, _ m: Match) -> String { id == m.challenger ? "도전자" : "받는사람" }

    private func respond(caller: String, id: String?, accept: Bool, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), m.opponent == caller else { return ["status": "not_found"] }
        guard m.status == "pending" else { return ["status": "not_pending", "state": state(for: caller, now: now)] }
        if !accept {
            m.status = "declined"
            match = m
            return ["status": "ok", "state": state(for: caller, now: now)]
        }
        m.status = "active"
        m.acceptedAt = now
        m.players = [m.challenger: Player(), m.opponent: Player()]
        match = m
        return ["status": "ok", "state": state(for: caller, now: now)]
    }

    private func report(caller: String, args: [String: Any], now: Int) -> [String: Any] {
        guard var m = match, m.id == (args["p_match_id"] as? String)?.lowercased(), var p = m.players[caller] else {
            return ["status": "not_found"]
        }
        if m.status != "active" { return ["status": "ok", "state": state(for: caller, now: now)] }
        let seq = (args["p_seq"] as? Int) ?? 0
        guard seq > p.seq else { return ["status": "stale", "state": state(for: caller, now: now)] }
        p.seq = seq
        let kind = (args["p_kind"] as? String) ?? ""
        if p.readyAt == nil {
            // 첫 보고 = 준비(계약 §4.5).
            p.readyAt = now
            p.rtt = (args["p_rtt_ms"] as? Int) ?? 0
            p.platform = args["p_platform"] as? String
            m.players[caller] = p
            let all = m.players.values
            if all.allSatisfy({ $0.readyAt != nil }) {
                let rtt = all.map { $0.rtt ?? 0 }.max() ?? 0
                let d = min(10, max(4, Int(((Double(rtt) / 2 + 17) * 120 / 1_000).rounded(.up)) - 12))
                m.delay = (d, d + 4)
                if rtt > 300 {
                    m.slowDeadline = now + 15_000
                    m.slowRTT = rtt
                } else {
                    start(&m, now: now)
                }
            }
            match = m
            return ["status": "ok", "state": state(for: caller, now: now)]
        }
        switch kind {
        case "slow_ok", "slow_no":
            p.slow = kind == "slow_ok" ? "ok" : "no"
            m.players[caller] = p
            if kind == "slow_no" {
                finish(&m, now: now, winner: nil, reason: "slow_link")
            } else if m.players.values.allSatisfy({ $0.slow == "ok" }), m.startAt == nil {
                m.slowOK = true
                m.slowDeadline = nil
                start(&m, now: now)
            }
        case "beat", "final", "away":
            if let start = m.startAt, now >= start, p.final == nil {
                let last = p.lastSeen ?? start
                let gap = now - last
                p.maxGap = max(p.maxGap, gap)
                if let from = p.awayFrom {
                    p.awayMs += now - from
                    p.awayFrom = nil
                } else if gap > 4_000 {
                    p.awayMs += gap - 3_000
                }
                p.lastSeen = now
                if kind == "beat" { p.beats += 1 }
                if kind == "away" { p.awayFrom = now }
            }
            if kind == "final" {
                guard let start = m.startAt, now >= start, var final = args["p_final"] as? [String: Any] else {
                    return ["status": "invalid"]
                }
                if tamperFinalOf == caller { final["fp"] = "ffffffffffffffff" }
                p.final = final
            }
            m.players[caller] = p
            if kind == "final" { compareFinals(&m, now: now) }
        default:
            m.players[caller] = p
        }
        match = m
        settle(now: now)
        return ["status": "ok", "state": state(for: caller, now: now)]
    }

    private func start(_ m: inout Match, now: Int) {
        m.startAt = now + 3_000
        for id in m.players.keys { m.players[id]?.lastSeen = m.startAt }
    }

    /// 두 최종 보고를 늦음 값만 빼고 견준다(§4.5) — 같으면 그대로 정산, 다르면 void_dispute.
    private func compareFinals(_ m: inout Match, now: Int) {
        let finals = [m.players[m.challenger]?.final, m.players[m.opponent]?.final]
        guard let a = finals[0], let b = finals[1] else { return }
        func key(_ f: [String: Any]) -> String {
            var copy = f
            copy["late_p50"] = nil
            copy["late_p95"] = nil
            let data = try! JSONSerialization.data(withJSONObject: copy, options: [.sortedKeys])
            return String(decoding: data, as: UTF8.self)
        }
        guard key(a) == key(b) else {
            finish(&m, now: now, winner: nil, reason: "void_dispute")
            return
        }
        let goals = (a["goals"] as? [Int]) ?? [0, 0]
        m.goals = (goals[0], goals[1])
        let left = leftUser(m)
        let right = left == m.challenger ? m.opponent : m.challenger
        let winner: String? = switch a["winner_side"] as? String {
        case "L": left
        case "R": right
        default: nil
        }
        finish(&m, now: now, winner: winner, reason: (a["reason"] as? String) ?? "goals")
    }

    private func leftUser(_ m: Match) -> String { seed & 1 == 0 ? m.challenger : m.opponent }

    private func settle(now: Int) {
        guard var m = match else { return }
        defer { match = m }
        if m.status == "pending", now >= m.createdAt + 60_000 { m.status = "expired"; return }
        guard m.status == "active" else { return }
        if m.startAt == nil {
            if let deadline = m.slowDeadline {
                if now >= deadline { finish(&m, now: now, winner: nil, reason: "slow_link") }
            } else if let accepted = m.acceptedAt, now >= accepted + 30_000 {
                finish(&m, now: now, winner: nil, reason: "no_show")
            }
            return
        }
        guard let start = m.startAt, now >= start else { return }
        var over: [String] = []
        for (id, p) in m.players where p.final == nil {
            if awayTotal(p, start: start, now: now) >= 15_000 { over.append(id) }
        }
        if over.count == 2 {
            finish(&m, now: now, winner: nil, reason: "disconnect")
        } else if let loser = over.first {
            finish(&m, now: now, winner: loser == m.challenger ? m.opponent : m.challenger, reason: "disconnect")
        } else if now >= start + 180_000 {
            finish(&m, now: now, winner: nil, reason: "void_cap")
        }
    }

    /// 자리 비움 합(ms) — 적힌 값 + 지금 열린 틈(away 뒤면 전부 · 아니면 4초 넘는 틈의 − 3초).
    private func awayTotal(_ p: Player, start: Int, now: Int) -> Int {
        if let from = p.awayFrom { return p.awayMs + (now - from) }
        let gap = now - (p.lastSeen ?? start)
        return p.awayMs + (gap > 4_000 ? gap - 3_000 : 0)
    }

    private func resign(caller: String, id: String?, reason: String?, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), m.players[caller] != nil else { return ["status": "not_found"] }
        guard m.status == "active" else { return ["status": "not_active", "state": state(for: caller, now: now)] }
        if let reason, reason != "lost_state" { return ["status": "invalid"] }
        // 서버 초안 12-07 K4 막음 그대로: 보낸 사람의 final 이 이미 있으면 기권을 받지 않고 state 를 그대로 돌려준다.
        if m.players[caller]?.final != nil, !allowsResignAfterFinal {
            return ["status": "final_sent", "state": state(for: caller, now: now)]
        }
        finish(&m, now: now, winner: caller == m.challenger ? m.opponent : m.challenger, reason: "resign")
        m.endNote = reason
        match = m
        return ["status": "ok", "state": state(for: caller, now: now)]
    }

    private func finish(_ m: inout Match, now: Int, winner: String?, reason: String) {
        m.status = "finished"
        m.finishedAt = now
        m.winner = winner
        m.endReason = reason
        m.result = winner == nil ? "draw" : (winner == m.challenger ? "challenger_win" : "opponent_win")
    }

    // MARK: state(부르는 사람 시점 — 계약 §5 칸 그대로)

    private func state(for caller: String, now: Int) -> [String: Any] {
        guard let m = match else { return [:] }
        let peer = caller == m.challenger ? m.opponent : m.challenger
        let start = m.startAt
        func person(_ id: String) -> [String: Any] {
            let p = m.players[id] ?? Player()
            let away = start.map { awayTotal(p, start: $0, now: max(now, $0)) } ?? 0
            return ["id": id, "display_name": name(id, m), "avatar_url": NSNull(), "character": id == m.challenger ? "fox" : "aing",
                    "platform": bsdJ(p.platform), "ready": p.readyAt != nil, "seq": p.seq, "away_ms": away,
                    "away_left_ms": max(0, 15_000 - away), "final_sent": p.final != nil]
        }
        let accepted = m.acceptedAt != nil
        let left = leftUser(m)
        var net: Any = NSNull()
        if let delay = m.delay {
            net = ["input_delay": delay.d, "edge_delay": delay.de, "rollback_max": 20, "send_hz": 30, "heartbeat_ms": 3_000,
                   "report_floor_ms": 250, "final_grace_ms": 10_000, "away_budget_ms": 15_000, "stall_ms": 15_000,
                   "slow_link_rtt_ms": 300]
        }
        var slow: Any = NSNull()
        if let deadline = m.slowDeadline, m.startAt == nil {
            slow = ["rtt_ms": m.slowRTT ?? 0, "deadline_ms": deadline, "me": bsdJ(m.players[caller]?.slow),
                    "opponent": bsdJ(m.players[peer]?.slow)] as [String: Any]
        }
        let device = otherDeviceFor.contains(caller) ? "other" : "this"
        let frames: Any = (m.status == "active" && accepted && device == "this" && !framesOff)
            ? (["on": true, "topic": "ls:bump_soccer:\(m.id)", "event": "in", "send_hz": 30] as [String: Any]) : NSNull()
        return ["match_id": m.id, "status": m.status, "stake": m.stake, "mode": "group",
                "seed": accepted ? (seed as Any) : NSNull(), "left_user": accepted ? (left as Any) : NSNull(),
                "my_seat": accepted ? ((caller == left ? "L" : "R") as Any) : NSNull(),
                "engine_version": 1, "net_protocol": 1, "rules": rules, "net": net, "server_now_ms": now,
                "accepted_at_ms": bsdJ(m.acceptedAt), "ready_deadline_ms": bsdJ(m.acceptedAt.map { $0 + 30_000 }),
                "start_at_ms": bsdJ(m.startAt), "cap_at_ms": bsdJ(m.startAt.map { $0 + 180_000 }),
                "finished_at_ms": bsdJ(m.finishedAt), "countdown_ms": 3_000, "slow_link": slow, "slow_link_ok": m.slowOK,
                "me": person(caller), "opponent": person(peer),
                "result": bsdJ(m.result), "winner": bsdJ(m.winner), "end_reason": bsdJ(m.endReason),
                "end_note": bsdJ(m.endNote), "goals_l": bsdJ(m.goals?.l), "goals_r": bsdJ(m.goals?.r),
                "my_device": device, "frames": frames, "ruby_balance": 50]
    }
}

/// 없는 값은 JSON null.
func bsdJ(_ value: Any?) -> Any { value ?? NSNull() }

final class BSDHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService, userID: String) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw URLError(.userAuthenticationRequired) }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
enum BSDRetention { static var hosts: [BSDHost] = [] }

let bsdUserA = "0000000a-0000-4000-8000-00000000000a"
let bsdUserB = "0000000b-0000-4000-8000-00000000000b"

/// 스토어 하나(가짜 서버 · 가상 시계 · 메모리 채널 허브). 폴링 · 루프 박자는 늘려 두고 시험이 `tick()` 을 직접 부른다.
@MainActor
func bsdStore(server: BSDServer, clock: BSDClock, hub: MemoryLockstepHub?, userID: String, label: String)
    -> (BumpSoccerDuelStore, BSDHost, String) {
    let host = "bump-duel-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { [server] rpc, body, _ in server.handle(caller: userID, rpc: rpc, body: body) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = BSDHost(service: service, userID: userID)
    BSDRetention.hosts.append(owner)
    let store = BumpSoccerDuelStore()
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.frameRetryDelaySeconds = 3_600
    store.appBuild = { 1 }
    if let hub {
        store.makeChannel = { MemoryLockstepChannel(hub: hub) }
    } else {
        store.makeChannel = { nil }
    }
    return (store, owner, host)
}

/// 나가 있는 요청이 가라앉을 때까지(요청 수가 두 번 연달아 그대로 · 보고 · 판 조회가 안 나가 있음) 실제 시간으로 기다린다.
@MainActor
func bsdSettle(_ server: BSDServer, _ stores: [BumpSoccerDuelStore]) async {
    var calm = 0
    var rounds = 0
    while calm < 2 {
        let before = server.snapshot().requests
        try? await Task.sleep(for: .milliseconds(1))
        let quiet = before == server.snapshot().requests
            && stores.allSatisfy { !$0.reportInFlight && $0.statePollSentUptime == nil && !$0.isWorking }
        calm = quiet ? calm + 1 : 0
        rounds += 1
        if rounds > 5_000 { Issue.record("요청이 가라앉지 않는다"); return }
    }
}

@MainActor
func bsdWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try? await Task.sleep(for: .milliseconds(2))
    }
}

/// 늦게 건네는 허브 걸음(`lag` 걸음 전에 보낸 글자만 건넨다 — 0 이면 바로).
@MainActor
final class BSDDelivery {
    let hub: MemoryLockstepHub
    var lag: Int
    private var posted: [Int] = []
    private var queued = 0

    init(hub: MemoryLockstepHub, lag: Int = 0) {
        self.hub = hub
        self.lag = lag
    }

    func step() {
        let fresh = hub.inFlight.count - queued
        posted.append(fresh)
        queued += fresh
        while posted.count > lag {
            let n = posted.removeFirst()
            hub.deliver(limit: n)
            queued -= n
        }
    }
}

/// 둘을 판까지 데려간다: 문 · 신청 · 받은 신청 · 수락 · A 초인종. 반환 = 받은 신청 id.
@MainActor
@discardableResult
func bsdAcceptedPair(_ server: BSDServer, a storeA: BumpSoccerDuelStore, b storeB: BumpSoccerDuelStore) async throws -> String {
    await storeA.refreshDoor(force: true)
    await storeB.refreshDoor(force: true)
    storeA.isWindowVisible = true
    storeB.isWindowVisible = true
    await storeA.loadLobby(users: true)
    await storeA.challenge(userID: bsdUserB.uppercased())
    await storeB.loadLobby(users: true)
    let invite = try #require(storeB.visibleInvites.first, "B 에게 받은 신청이 안 섰다")
    await storeB.respond(matchID: invite.matchId, accept: true)
    storeA.handleSignal()
    await bsdWait("A 판") { storeA.match != nil }
    return invite.matchId
}

/// 간단한 사람 흉내(화면 방향): 공 뒤(내 쪽)에 서고 가까우면 차고 공이 머리 위면 뛴다. 엔진 좌표는 자리에 따라 뒤집는다.
@MainActor
func bsdBot(_ store: BumpSoccerDuelStore, step: Int, kicks: Bool = true) {
    guard store.takesKeys, let session = store.session, let seat = store.match?.seat else { return }
    let game = session.engine
    let u = BumpSoccerConst.unit
    let me = game.body(seat.side), ball = game.ball
    // 화면 x(내가 늘 왼쪽 · 상대 골은 오른쪽).
    let myX = seat.screenX(units: me.x), ballX = seat.screenX(units: ball.x)
    let target = ballX - 14 * u
    let wantLeft = myX > target + 4 * u, wantRight = myX < target - 4 * u
    store.setHeld(left: true, keyCode: 123, down: wantLeft)
    store.setHeld(left: false, keyCode: 124, down: wantRight)
    if kicks, abs(ballX - myX) < 34 * u && abs(ball.y - me.y) < 30 * u, step % 3 == 0 { store.pressKick() }
    if me.grounded && ball.y > me.y + 26 * u && abs(ballX - myX) < 40 * u { store.pressJump() }
}

/// 스텁 처리기(다른 스레드)와 시험이 같이 쥐는 값 하나.
final class BSDBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
    /// 값을 꺼내고 바꾼다(한 번에).
    func take(_ next: Value) -> Value {
        lock.lock(); defer { lock.unlock() }
        let old = stored
        stored = next
        return old
    }
}
