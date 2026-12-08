import Foundation
import Testing
@testable import CheckCore
@testable import CheckMobileKit

// 아잉 박치기 축구 — 폰 시험 받침: **계약을 계산하는 가짜 서버** + 가상 시계 + 호스트 + 스토어 조립.
// 맥 `Tests/checkTests/V04xxBumpSoccerDuelSupport.swift`(BSDServer)를 폰 스텁(`MobileStubURLProtocol`)으로 옮긴 것이다 — 판정은 같다:
// 첫 보고 = 준비 · 둘째 준비의 큰 왕복으로 D/De 와 느린 연결(> 300) · 하트비트 간격 > 4초면 (간격 − 3초)를 자리 비움에 · away 가 먼저 왔으면
// 그 시각부터 전부 · 합 15초면 disconnect · 두 최종 보고를 늦음 값만 빼고 견줌(같으면 정산 · 다르면 void_dispute) · seq 는 늘기만 ·
// 보낸 사람의 final 이 있으면 resign 을 받지 않음(12-07 K4 서버 막음). 폰이 더하는 것: 문이 **둘**(맥 `bump_soccer_min_build` ·
// 아이폰 `bump_soccer_ios_min_build`)이라 어느 문을 물었는지 따로 적는다. 시험 DB 는 쓰지 않는다.

final class SCClock: @unchecked Sendable {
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

final class SCServer: @unchecked Sendable {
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
        var maxGap = 0
        var aways = 0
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
        var platforms: [String: String] = [:]
    }

    let clock: SCClock
    let seed: Int64
    let rules: [String: Any]
    /// 아이폰 문 값(열림 1 · 닫힘 2147483647). 맥 문은 늘 1.
    var iosDoor = 1
    private let lock = NSLock()
    private(set) var match: Match?
    private(set) var requestCount = 0
    private(set) var log: [(user: String, rpc: String, kind: String?, at: Int, args: [String: Any], status: String)] = []

    init(clock: SCClock, seed: Int64 = 20_261_207, liveTicks: Int = 1_200, goldenTicks: Int = 600) {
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

    func setIOSDoor(_ value: Int) { lock.lock(); iosDoor = value; lock.unlock() }

    /// 이 사람의 최종 보고가 서버에 있는 것으로 적는다(다시 켠 앱 흉내 — 앞 프로세스가 final 을 냈다).
    func markFinal(_ user: String) {
        lock.lock(); defer { lock.unlock() }
        guard var m = match, var p = m.players[user] else { return }
        p.final = ["winner_side": "L", "goals": [1, 0], "end_tick": 1, "fp": "0000000000000000", "chain": "0000000000000000",
                   "reason": "time", "late_p50": NSNull(), "late_p95": NSNull()]
        m.players[user] = p
        match = m
    }

    func handle(caller: String, rpc: String, body: String) -> MobileStubResponse {
        lock.lock(); defer { lock.unlock() }
        requestCount += 1
        let args = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
        let now = clock.nowMs
        settle(now: now)
        let object: Any
        switch rpc {
        case "bump_soccer_min_build":
            object = 1
        case "bump_soccer_ios_min_build":
            object = iosDoor
        case "bump_soccer_lobby":
            object = lobby(caller: caller, now: now)
        case "bump_soccer_challenge":
            let opponent = ((args["p_opponent"] as? String) ?? "").lowercased()
            let id = "5ccee000-0000-4000-8000-00000000b0b0"
            var m = Match(id: id, challenger: caller, opponent: opponent, stake: (args["p_stake"] as? Int) ?? 0, createdAt: now)
            m.platforms[caller] = args["p_platform"] as? String
            match = m
            object = ["status": "ok", "match_id": id, "expires_at_ms": now + 60_000, "server_now_ms": now] as [String: Any]
        case "bump_soccer_cancel":
            if var m = match, m.status == "pending", m.challenger == caller { m.status = "cancelled"; match = m }
            object = ["status": "ok", "server_now_ms": now] as [String: Any]
        case "bump_soccer_respond":
            object = respond(caller: caller, id: args["p_match_id"] as? String, accept: (args["p_accept"] as? Bool) ?? false,
                             platform: args["p_platform"] as? String, now: now)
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
            return .json("{\"message\":\"no stub\"}", status: 404)
        }
        let status = ((object as? [String: Any])?["status"] as? String) ?? "-"
        log.append((caller, rpc, args["p_kind"] as? String, now, args, status))
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
        return MobileStubResponse(status: 200, body: data)
    }

    private func lobby(caller: String, now: Int) -> [String: Any] {
        var incoming: [[String: Any]] = []
        var outgoing: Any = NSNull()
        var active: Any = NSNull()
        if let m = match {
            if m.status == "pending", now < m.createdAt + 60_000 {
                let row: [String: Any] = ["match_id": m.id, "stake": m.stake, "expires_at_ms": m.createdAt + 60_000,
                                          "engine_version": 1, "net_protocol": 1,
                                          "from": ["id": m.challenger, "display_name": name(m.challenger, m), "character": "fox",
                                                   "platform": scJ(m.platforms[m.challenger])],
                                          "to": ["id": m.opponent, "display_name": name(m.opponent, m), "character": "aing"]]
                if m.opponent == caller { incoming.append(row) }
                if m.challenger == caller { outgoing = row }
            }
            if m.status == "active", m.challenger == caller || m.opponent == caller { active = m.id }
        }
        let others = [scUserA, scUserB].filter { $0 != caller }
        let users: [[String: Any]] = others.map {
            ["id": $0, "display_name": $0 == scUserA ? "도전자" : "받는사람", "character": "fox", "capable": true,
             "is_working": false, "in_match": false, "platform": $0 == scUserA ? "ios" : "mac"]
        }
        return ["status": "ok", "server_now_ms": now, "stakes": [0], "engine_version": 1, "net_protocol": 1, "rules": rules,
                "me": ["ruby_balance": 50, "wins": 2, "losses": 1, "draws": 0, "active_match_id": active, "incoming": incoming,
                       "outgoing": outgoing, "dispute_hold": false] as [String: Any],
                "users": users]
    }

    private func name(_ id: String, _ m: Match) -> String { id == m.challenger ? "도전자" : "받는사람" }

    private func respond(caller: String, id: String?, accept: Bool, platform: String?, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), m.opponent == caller else { return ["status": "not_found"] }
        guard m.status == "pending" else { return ["status": "not_pending", "state": state(for: caller, now: now)] }
        m.platforms[caller] = platform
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
                if kind == "away" { p.awayFrom = now; p.aways += 1 }
            }
            if kind == "final" {
                guard let start = m.startAt, now >= start, let final = args["p_final"] as? [String: Any] else {
                    return ["status": "invalid"]
                }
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

    private func awayTotal(_ p: Player, start: Int, now: Int) -> Int {
        if let from = p.awayFrom { return p.awayMs + (now - from) }
        let gap = now - (p.lastSeen ?? start)
        return p.awayMs + (gap > 4_000 ? gap - 3_000 : 0)
    }

    /// 12-07 K4 서버 막음: 보낸 사람의 final 이 이미 있으면 resign 을 받지 않는다(`final_sent{state}` · 아무것도 안 바꿈).
    private func resign(caller: String, id: String?, reason: String?, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), let p = m.players[caller] else { return ["status": "not_found"] }
        guard m.status == "active" else { return ["status": "not_active", "state": state(for: caller, now: now)] }
        if let reason, reason != "lost_state" { return ["status": "invalid"] }
        if p.final != nil { return ["status": "final_sent", "state": state(for: caller, now: now)] }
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

    private func state(for caller: String, now: Int) -> [String: Any] {
        guard let m = match else { return [:] }
        let peer = caller == m.challenger ? m.opponent : m.challenger
        let start = m.startAt
        func person(_ id: String) -> [String: Any] {
            let p = m.players[id] ?? Player()
            let away = start.map { awayTotal(p, start: $0, now: max(now, $0)) } ?? 0
            return ["id": id, "display_name": name(id, m), "avatar_url": NSNull(), "character": id == m.challenger ? "fox" : "aing",
                    "platform": scJ(p.platform ?? m.platforms[id]), "ready": p.readyAt != nil, "seq": p.seq, "away_ms": away,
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
            slow = ["rtt_ms": m.slowRTT ?? 0, "deadline_ms": deadline, "me": scJ(m.players[caller]?.slow),
                    "opponent": scJ(m.players[peer]?.slow)] as [String: Any]
        }
        let frames: Any = (m.status == "active" && accepted)
            ? (["on": true, "topic": "ls:bump_soccer:\(m.id)", "event": "in", "send_hz": 30] as [String: Any]) : NSNull()
        return ["match_id": m.id, "status": m.status, "stake": m.stake, "mode": "group",
                "seed": accepted ? (seed as Any) : NSNull(), "left_user": accepted ? (left as Any) : NSNull(),
                "my_seat": accepted ? ((caller == left ? "L" : "R") as Any) : NSNull(),
                "engine_version": 1, "net_protocol": 1, "rules": rules, "net": net, "server_now_ms": now,
                "accepted_at_ms": scJ(m.acceptedAt), "ready_deadline_ms": scJ(m.acceptedAt.map { $0 + 30_000 }),
                "start_at_ms": scJ(m.startAt), "cap_at_ms": scJ(m.startAt.map { $0 + 180_000 }),
                "finished_at_ms": scJ(m.finishedAt), "countdown_ms": 3_000, "slow_link": slow, "slow_link_ok": m.slowOK,
                "me": person(caller), "opponent": person(peer),
                "result": scJ(m.result), "winner": scJ(m.winner), "end_reason": scJ(m.endReason),
                "end_note": scJ(m.endNote), "goals_l": scJ(m.goals?.l), "goals_r": scJ(m.goals?.r),
                "my_device": "this", "frames": frames, "ruby_balance": 50]
    }
}

func scJ(_ value: Any?) -> Any { value ?? NSNull() }

final class SCHost: GomokuStoreHost {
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
enum SCRetention { static var hosts: [SCHost] = [] }

let scUserA = "0000000a-0000-4000-8000-00000000000a"
let scUserB = "0000000b-0000-4000-8000-00000000000b"

/// 스토어 하나(가짜 서버 · 가상 시계 · 메모리 채널 허브). `phone` 이면 폰 앱 모델과 **같은 배선**(아이폰 문 · 기기 `ios`)을 끼운다.
@MainActor
func scStore(server: SCServer, clock: SCClock, hub: MemoryLockstepHub?, userID: String, label: String, phone: Bool)
    -> (BumpSoccerDuelStore, SCHost, String) {
    let host = BaseStub.makeHost("soccer-\(label)")
    MobileStubURLProtocol.register(host: host) { [server] request in
        server.handle(caller: userID, rpc: request.rpcName ?? request.path, body: request.bodyText)
    }
    let owner = SCHost(service: BaseStub.makeService(host: host), userID: userID)
    SCRetention.hosts.append(owner)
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
    if phone {
        store.doorRPCName = BumpSoccerDuelWire.iosDoorRPC
        store.platformName = BumpSoccerDuelWire.iosPlatform
    }
    if let hub {
        store.makeChannel = { MemoryLockstepChannel(hub: hub) }
    } else {
        store.makeChannel = { nil }
    }
    return (store, owner, host)
}

@MainActor
func scSettle(_ server: SCServer, _ stores: [BumpSoccerDuelStore]) async {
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
func scWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try? await Task.sleep(for: .milliseconds(2))
    }
}

/// 늦게 건네는 허브 걸음(`lag` 걸음 전에 보낸 글자만 건넨다 — 0 이면 바로).
@MainActor
final class SCDelivery {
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

/// 둘을 판까지: 문 · 신청(A) · 받은 신청(B) · 수락 · A 초인종. 반환 = 판 id.
@MainActor
@discardableResult
func scAcceptedPair(_ server: SCServer, a storeA: BumpSoccerDuelStore, b storeB: BumpSoccerDuelStore) async throws -> String {
    await storeA.refreshDoor(force: true)
    await storeB.refreshDoor(force: true)
    storeA.isWindowVisible = true
    storeB.isWindowVisible = true
    await storeA.loadLobby(users: true)
    await storeA.challenge(userID: scUserB.uppercased())
    await storeB.loadLobby(users: true)
    let invite = try #require(storeB.visibleInvites.first, "B 에게 받은 신청이 안 섰다")
    await storeB.respond(matchID: invite.matchId, accept: true)
    storeA.handleSignal()
    await scWait("A 판") { storeA.match != nil }
    return invite.matchId
}

/// 간단한 사람 흉내(화면 방향) — **폰 손가락 단추 길**(`GamesSoccerButton` 고정 키 번호)로 누른다.
@MainActor
func scBot(_ store: BumpSoccerDuelStore, step: Int, kicks: Bool = true) {
    guard store.takesKeys, let session = store.session, let seat = store.match?.seat else { return }
    let game = session.engine
    let u = BumpSoccerConst.unit
    let me = game.body(seat.side), ball = game.ball
    let myX = seat.screenX(units: me.x), ballX = seat.screenX(units: ball.x)
    let target = ballX - 14 * u
    let wantLeft = myX > target + 4 * u, wantRight = myX < target - 4 * u
    store.setHeld(left: true, keyCode: GamesSoccerButton.leftCode, down: wantLeft)
    store.setHeld(left: false, keyCode: GamesSoccerButton.rightCode, down: wantRight)
    if kicks, abs(ballX - myX) < 34 * u && abs(ball.y - me.y) < 30 * u, step % 3 == 0 { store.pressKick() }
    if me.grounded && ball.y > me.y + 26 * u && abs(ballX - myX) < 40 * u { store.pressJump() }
}

/// 둘 다 판(3-2-1 지나 playing)까지.
@MainActor
func scPlayingPair(_ label: String, lag: Int = 0, liveTicks: Int = 7_200, phoneA: Bool = true)
    async throws -> (SCServer, SCClock, MemoryLockstepHub, SCDelivery, BumpSoccerDuelStore, BumpSoccerDuelStore) {
    let clock = SCClock()
    let server = SCServer(clock: clock, liveTicks: liveTicks)
    let hub = MemoryLockstepHub()
    let net = SCDelivery(hub: hub, lag: lag)
    let (a, _, _) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "\(label)a", phone: phoneA)
    let (b, _, _) = scStore(server: server, clock: clock, hub: hub, userID: scUserB, label: "\(label)b", phone: false)
    try await scAcceptedPair(server, a: a, b: b)
    for _ in 0..<(30 * 8) {
        a.tick(); b.tick(); net.step()
        await scSettle(server, [a, b])
        if a.screen == .playing && b.screen == .playing { break }
        clock.advance(1.0 / 30)
    }
    #expect(a.screen == .playing && b.screen == .playing, "판까지 못 갔다 — \(a.screen)")
    return (server, clock, hub, net, a, b)
}
