import Foundation
import Testing
@testable import check
@testable import CheckCore

// 아잉 언덕 드라이브 1:1 — **가짜 서버 + 진짜 스토어 둘** 왕복 시험(메모 stub-tests-hide-roundtrip-bugs).
//
// 스텁 시험은 서버가 무엇을 적는지 모른다: 시간 하한으로 깎인 거리 · 카운트다운 중 안 적힘 · 250ms 하한 · 결승 뒤 굳음 · 15초 침묵 패 ·
// 판정 순서. 그래서 여기 가짜 서버는 계약(CONTRACT-hill-duel.md §2 · §4.5 · §5)의 규칙을 그대로 **계산**하고, 두 사람의 진짜 스토어가
// 같은 가상 시계 위에서 신청 → 수락 → 준비 → 3-2-1 → 경주 → 결과까지 서로 겨룬다(초인종은 시험이 handleSignal 로 울린다).
// 서버 정규화도 흉내 낸다: uuid 는 대소문자 없이 받아 소문자로 돌려준다 · 적힌 거리는 서버 값이 이긴다 · seq 는 늘기만.
//
// 시험 DB 는 쓰지 않는다(이 갈래 규칙) — 서버 SQL 자체의 시험은 서버 갈래(tests-duel)가 한다. 여기서 재는 것은 "앱이 서버의 답을 믿고
// 끝까지 가는가"다.

/// 잠금으로 지키는 가상 시계(스텁 처리기는 다른 스레드에서 읽는다).
final class HDRClock: @unchecked Sendable {
    private let lock = NSLock()
    private var wallSeconds: Double = 1_800_000_000
    private var upSeconds: Double = 9_000
    var wall: Double { lock.lock(); defer { lock.unlock() }; return wallSeconds }
    var up: Double { lock.lock(); defer { lock.unlock() }; return upSeconds }
    var nowMs: Int { Int((wall * 1_000).rounded()) }
    func advance(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        wallSeconds += seconds
        upSeconds += seconds
    }
}

/// 계약대로 계산하는 가짜 hill_duel 서버(한 판 · 두 사람).
final class HDRServer: @unchecked Sendable {
    struct Player {
        var readyAt: Int?
        var seq = 0
        var dist = 0
        var goalAt: Int?
        var outAt: Int?
        var lastSeen: Int?
        var lastWrite: Int?
        /// 판 중(시작 뒤 · 결승/연료 끝 전) 두 보고 사이 가장 긴 틈(ms) — 침묵 판정이 얼마나 가까웠나.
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
        var players: [String: Player] = [:]
    }

    let clock: HDRClock
    let goalM = 1_000
    let limitS = 180
    /// 시간 하한(ms/m). 운영은 45 — 시험은 100 으로 올려 '엔진은 결승인데 서버는 아직'을 만든다(1,000 m 는 100초 전엔 안 선다).
    let minMsPerM: Int
    let seed: UInt64 = 20_261_206
    private let lock = NSLock()
    private(set) var match: Match?
    private(set) var ruby: [String: Int]
    private(set) var staleCount = 0
    private(set) var requestCount = 0
    private(set) var reportLog: [(user: String, at: Int, seq: Int, dist: Int, out: Bool, written: Bool, stale: Bool)] = []

    init(clock: HDRClock, users: [String], minMsPerM: Int) {
        self.clock = clock
        self.minMsPerM = minMsPerM
        ruby = Dictionary(uniqueKeysWithValues: users.map { ($0, 50) })
    }

    func snapshot() -> (match: Match?, ruby: [String: Int], stale: Int, requests: Int) {
        lock.lock(); defer { lock.unlock() }
        return (match, ruby, staleCount, requestCount)
    }

    func reports() -> [(user: String, at: Int, seq: Int, dist: Int, out: Bool, written: Bool, stale: Bool)] {
        lock.lock(); defer { lock.unlock() }
        return reportLog
    }

    // MARK: 처리기

    func handle(caller: String, rpc: String, body: String) -> GomokuStubProtocol.Reply? {
        lock.lock(); defer { lock.unlock() }
        requestCount += 1
        let args = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
        let now = clock.nowMs
        settle(now: now)
        let object: Any
        switch rpc {
        case "hill_duel_min_build":
            object = 1
        case "hill_duel_lobby":
            object = lobby(caller: caller, users: (args["p_users"] as? Bool) ?? true, now: now)
        case "hill_duel_challenge":
            // uuid 는 대소문자 없이 받는다(Postgres uuid 캐스트) — 돌려줄 때는 소문자.
            let opponent = ((args["p_opponent"] as? String) ?? "").lowercased()
            let id = "dddddddd-0000-4000-8000-0000000000dd"
            match = Match(id: id, challenger: caller, opponent: opponent, stake: (args["p_stake"] as? Int) ?? 0, createdAt: now)
            object = ["status": "ok", "match_id": id, "expires_at_ms": now + 60_000, "server_now_ms": now]
        case "hill_duel_respond":
            object = respond(caller: caller, id: args["p_match_id"] as? String, accept: (args["p_accept"] as? Bool) ?? false, now: now)
        case "hill_duel_report":
            object = report(caller: caller, id: args["p_match_id"] as? String, seq: (args["p_seq"] as? Int) ?? 0,
                            dist: (args["p_dist_m"] as? Int) ?? 0, out: (args["p_out"] as? Bool) ?? false, now: now)
        case "hill_duel_state":
            guard let m = match, m.id == (args["p_match_id"] as? String)?.lowercased(), m.players[caller] != nil || m.challenger == caller
                || m.opponent == caller else { object = ["status": "not_found"]; break }
            object = ["status": "ok", "state": state(for: caller, now: now)]
        case "hill_duel_ranking":
            object = ["status": "ok", "server_now_ms": now, "rows": [] as [Any]]
        default:
            return nil
        }
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
        return GomokuStubProtocol.Reply(body: String(decoding: data, as: UTF8.self))
    }

    private func lobby(caller: String, users: Bool, now: Int) -> [String: Any] {
        var incoming: [[String: Any]] = []
        var outgoing: Any = NSNull()
        var active: Any = NSNull()
        if let m = match {
            if m.status == "pending", now < m.createdAt + 60_000 {
                let row: [String: Any] = ["match_id": m.id, "stake": m.stake, "expires_at_ms": m.createdAt + 60_000,
                                          "terrain_version": 2, "physics_version": 2,
                                          "from": ["id": m.challenger, "display_name": "도전자", "character": "fox"],
                                          "to": ["id": m.opponent, "display_name": "받는사람", "character": "aing"]]
                if m.opponent == caller { incoming.append(row) }
                if m.challenger == caller { outgoing = row }
            }
            if m.status == "active", m.challenger == caller || m.opponent == caller { active = m.id }
        }
        let others = ruby.keys.filter { $0 != caller }.sorted().map { id -> [String: Any] in
            ["id": id, "display_name": "상대", "avatar_url": NSNull(), "character": "fox", "is_working": true, "in_match": false,
             "capable": true, "focus_mode": false]
        }
        // 가벼운 로비(p_users=false)는 전적 셋이 null(계약 §4.1).
        let record: Any = users ? (0 as Any) : (NSNull() as Any)
        return ["status": "ok", "server_now_ms": now, "stakes": [3, 5, 10], "goal_m": goalM, "limit_s": limitS,
                "terrain_version": 2, "physics_version": 2,
                "me": ["ruby_balance": ruby[caller] ?? 0, "wins": record, "losses": record,
                       "draws": record, "active_match_id": active, "incoming": incoming, "outgoing": outgoing],
                "users": users ? others : []]
    }

    private func respond(caller: String, id: String?, accept: Bool, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), m.opponent == caller else { return ["status": "not_found"] }
        guard m.status == "pending" else { return ["status": "not_pending", "match_status": m.status] }
        guard accept else {
            m.status = "declined"
            match = m
            return ["status": "ok", "accepted": false, "server_now_ms": now]
        }
        m.status = "active"
        m.acceptedAt = now
        m.players = [m.challenger: Player(), m.opponent: Player()]
        ruby[m.challenger, default: 0] -= m.stake
        ruby[m.opponent, default: 0] -= m.stake
        match = m
        return ["status": "ok", "accepted": true, "state": state(for: caller, now: now)]
    }

    private func report(caller: String, id: String?, seq: Int, dist: Int, out: Bool, now: Int) -> [String: Any] {
        guard var m = match, m.id == id?.lowercased(), var p = m.players[caller] else { return ["status": "not_found"] }
        // 서버 ⑧ 단조 가드(계약 §4.5 끝 줄 · hill_duel_report ⑧): seq 는 앞섰는데 거리가 줄면 같은 기기 → stale — 안 적고 last_seen 도
        // 안 늘린다. 앱을 다시 켜 엔진이 출발부터 다시 구른 뒤 엔진 거리를 그대로 보내면 여기 걸려 침묵 패로 간다(12-07 검토 — 그전 가짜
        // 서버엔 이 가드가 없어 왕복 시험이 못 잡았다).
        guard m.status == "active", seq > p.seq, dist >= p.dist else {
            staleCount += 1
            reportLog.append((caller, now, seq, dist, out, false, true))
            return ["status": "stale", "state": state(for: caller, now: now)]
        }
        p.seq = seq
        if let start = m.startAt, now >= start, p.goalAt == nil, p.outAt == nil {
            p.maxGap = max(p.maxGap, now - max(p.lastSeen ?? start, start))
        }
        p.lastSeen = now
        var written = false
        if p.readyAt == nil {
            p.readyAt = now   // 첫 보고 = 준비(거리는 안 적힘)
            m.players[caller] = p
            if m.startAt == nil, m.players.values.allSatisfy({ $0.readyAt != nil }) { m.startAt = now + 3_000 }
        } else if let start = m.startAt, now >= start, p.goalAt == nil, p.outAt == nil, now <= start + limitS * 1_000 + 3_000,
                  p.lastWrite.map({ now - $0 >= 250 }) ?? true {
            let end = start + limitS * 1_000
            let floor = (min(now, end) - start) / minMsPerM
            p.dist = min(goalM, max(p.dist, min(dist, floor)))
            p.lastWrite = now
            written = true
            if p.dist >= goalM, now <= end { p.goalAt = now }
            if out, now <= end { p.outAt = now }
        }
        m.players[caller] = p
        match = m
        reportLog.append((caller, now, seq, dist, out, written, false))
        settle(now: now)
        return ["status": "ok", "state": state(for: caller, now: now)]
    }

    // MARK: 판정(계약 §2 순서)

    private func settle(now: Int) {
        guard var m = match, m.status == "active" else { return }
        defer { match = m }
        guard let start = m.startAt else {
            if let accepted = m.acceptedAt, now > accepted + 30_000 { finish(&m, now: now, winner: nil, reason: "no_show") }
            return
        }
        let end = start + limitS * 1_000
        let ids = [m.challenger, m.opponent]
        let goals = ids.compactMap { id in m.players[id]?.goalAt.flatMap { $0 <= end ? (id, $0) : nil } }
        if !goals.isEmpty {
            let best = goals.map(\.1).min()!
            let firsts = goals.filter { $0.1 == best }
            finish(&m, now: now, winner: firsts.count == 1 ? firsts[0].0 : nil, reason: "goal")
            return
        }
        if ids.allSatisfy({ m.players[$0]?.outAt.map { $0 <= end } ?? false }) {
            finish(&m, now: now, winner: farther(m), reason: "fuel")
            return
        }
        let t = min(now, end)
        let silent = ids.filter { id in
            guard let p = m.players[id], p.goalAt == nil, p.outAt == nil else { return false }
            return t - max(p.lastSeen ?? start, start) > 15_000
        }
        if !silent.isEmpty {
            finish(&m, now: now, winner: silent.count == 1 ? ids.first { $0 != silent[0] } : nil, reason: "disconnect")
            return
        }
        if now > end + 3_000 { finish(&m, now: now, winner: farther(m), reason: "time") }
    }

    private func farther(_ m: Match) -> String? {
        let a = m.players[m.challenger]?.dist ?? 0, b = m.players[m.opponent]?.dist ?? 0
        return a == b ? nil : (a > b ? m.challenger : m.opponent)
    }

    private func finish(_ m: inout Match, now: Int, winner: String?, reason: String) {
        m.status = "finished"
        m.finishedAt = now
        m.winner = winner
        m.endReason = reason
        m.result = winner == nil ? "draw" : (winner == m.challenger ? "challenger_win" : "opponent_win")
        if let winner, reason != "no_show" {
            ruby[winner, default: 0] += 2 * m.stake
        } else {
            ruby[m.challenger, default: 0] += m.stake
            ruby[m.opponent, default: 0] += m.stake
        }
    }

    // MARK: state(부르는 사람 시점 — 서버 hill_duel__state 의 칸 그대로)

    private func state(for caller: String, now: Int) -> [String: Any] {
        guard let m = match else { return [:] }
        let peer = caller == m.challenger ? m.opponent : m.challenger
        func person(_ id: String) -> [String: Any] {
            let p = m.players[id] ?? Player()
            return ["id": id, "display_name": id == m.challenger ? "도전자" : "받는사람", "avatar_url": NSNull(), "character": "fox",
                    "ready": p.readyAt != nil, "seq": p.seq, "dist_m": p.dist, "goal_at_ms": p.goalAt ?? NSNull(),
                    "out_at_ms": p.outAt ?? NSNull(), "last_seen_ms": p.lastSeen ?? NSNull()]
        }
        let end = m.startAt.map { $0 + limitS * 1_000 }
        let final: Any = m.status == "finished"
            ? (["me_m": m.players[caller]?.dist ?? 0, "opponent_m": m.players[peer]?.dist ?? 0] as Any) : (NSNull() as Any)
        let seedValue: Any = m.acceptedAt == nil ? (NSNull() as Any) : (seed as Any)
        return ["match_id": m.id, "status": m.status, "stake": m.stake, "seed": seedValue,
                "terrain_version": 2, "physics_version": 2, "goal_m": goalM, "limit_s": limitS, "server_now_ms": now,
                "accepted_at_ms": m.acceptedAt ?? NSNull(), "ready_deadline_ms": m.acceptedAt.map { $0 + 30_000 } ?? NSNull(),
                "start_at_ms": m.startAt ?? NSNull(), "end_at_ms": end ?? NSNull(), "grace_end_ms": end.map { $0 + 3_000 } ?? NSNull(),
                "finished_at_ms": m.finishedAt ?? NSNull(), "report_ms": 1_000, "checkpoint_ms": 3_000, "silence_ms": 15_000,
                "countdown_ms": 3_000, "frame_ms": 200, "me": person(caller), "opponent": person(peer),
                "result": m.result ?? NSNull(), "winner": m.winner ?? NSNull(), "end_reason": m.endReason ?? NSNull(),
                "final": final, "my_device": "this", "frames": NSNull(), "ruby_balance": ruby[caller] ?? 0]
    }
}

@MainActor
private enum HDRRetention { static var hosts: [HDSHost] = [] }

@MainActor
private func hdrStore(server: HDRServer, clock: HDRClock, userID: String, label: String) -> (HillDuelStore, HDSHost) {
    let host = "hill-rt-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { [server] rpc, body, _ in server.handle(caller: userID, rpc: rpc, body: body) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = HDSHost(service: service, userID: userID)
    HDRRetention.hosts.append(owner)
    let store = HillDuelStore()
    // 가속만 밟는 대본(1,000 m 결승 · 넘어짐 한 번)은 고전 코스 판에서 잰다 — 묘기 코스는 HillStuntGoldenTests.
    store.course = .classic
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.appBuild = { 1 }
    store.makeFrameChannel = { nil }
    return (store, owner)
}

@MainActor
// 기다림 상한 60초(12-18: 'Hill' 전체를 한 번에 돌리면 메인 액터를 오래 쥐는 렌더 시험(로봇 20만 걸음 등)과 겹쳐
// 이 시험이 200초 동안 살아 있고 A 판이 10초 안에 못 선다 — 이 묶음만 돌리면 1초 안. 제품이 아니라 시험 부하).
private func hdrWait(_ what: String, timeout: Double = 60, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try? await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
@Suite("언덕 드라이브 1:1 왕복 — 가짜 서버(계약 규칙 계산) + 진짜 스토어 둘", .serialized)
struct V04xxHillDuelRoundTripTests {
    /// 없으면(스텁만 있으면 초록으로 지나가는 결함):
    ///  · 엔진이 결승인데 서버가 시간 하한으로 깎아 적으면 앱이 '결승 보냈음'으로 멈춰 영영 결승이 안 선다(1초마다 다시 보내야 한다).
    ///  · 연료가 떨어진 쪽이 p_out 없이 보고를 끊으면 15초 침묵 패가 된다 · 멈춰 선 차가 보고를 아끼면 침묵 패가 된다.
    ///  · 대문자로 보낸 상대 id · 서버가 소문자로 돌려준 winner 를 앱이 그대로 비교하면 이긴 사람이 '졌어요'를 본다.
    @Test("신청 → 수락 → 준비 → 3-2-1 → 경주(A 가속 · B 가만히) → B 연료 끝 → A 결승(하한에 깎였다가 다시 보내 선다) → 결과 · 루비")
    func fullRaceAgainstTheContractServer() async throws {
        let clock = HDRClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDRServer(clock: clock, users: [a, b], minMsPerM: 100)
        let (storeA, hostA) = hdrStore(server: server, clock: clock, userID: a, label: "a")
        let (storeB, hostB) = hdrStore(server: server, clock: clock, userID: b, label: "b")
        var finishedA = 0, finishedB = 0, startedA = 0, invitesB: [String] = []
        storeA.onMatchFinished = { finishedA += 1 }
        storeB.onMatchFinished = { finishedB += 1 }
        storeA.onMatchStarted = { _ in startedA += 1 }
        storeB.onInviteArrived = { invitesB.append($0.matchId) }

        // 문 · 로비 · 신청(상대 id 를 **대문자**로 보낸다 — 서버가 소문자로 받는다).
        await storeA.refreshDoor(force: true)
        await storeB.refreshDoor(force: true)
        #expect(storeA.doorOpen && storeB.doorOpen)
        storeA.isWindowVisible = true
        await storeA.loadLobby(users: true)
        await storeA.challenge(userID: b.uppercased())
        #expect(storeA.outgoing?.to?.id == b, "보낸 신청이 로비에 섰다(소문자)")

        // B 에게 초인종 → 로비 → 받은 신청 → 수락(창이 열린다 · 준비 문이 열린다).
        storeB.handleSignal()
        await hdrWait("B 받은 신청") { storeB.hasIncomingInvite }
        #expect(invitesB.count == 1)
        let invite = try #require(storeB.visibleInvites.first)
        await storeB.respond(matchID: invite.matchId, accept: true)
        #expect(storeB.match?.seed == 20_261_206 && storeB.isWindowVisible && storeB.game != nil)
        // A 에게 초인종(수락) → 진행 중 판.
        storeA.handleSignal()
        await hdrWait("A 판") { storeA.match != nil && storeA.game != nil }
        #expect(startedA == 1)
        #expect(hostA.rubyBalance == 47 && hostB.rubyBalance == 47, "수락 순간 양쪽 −판돈 3")

        // 가상 시계로 달린다(50ms 걸음). A 는 3-2-1 동안 가속을 밟아 두고 놓지 않는다 · B 는 아무것도 안 누른다.
        var engineGoalAt: Double?
        var outAtB: Double?
        var startUp: Double?
        var elapsed = 0.0
        while elapsed < 260, !(storeA.match?.isFinished == true && storeB.match?.isFinished == true) {
            storeA.tick()
            storeB.tick()
            if storeA.acceptsPedals, !storeA.gasHeld { storeA.pedal(gas: true, down: true) }
            if startUp == nil, let s = storeA.startUptime { startUp = s }
            if engineGoalAt == nil, storeA.game?.endReason == .goal, let s = startUp { engineGoalAt = clock.up - s }
            if outAtB == nil, storeB.game?.endReason == .outOfCoffee, let s = startUp { outAtB = clock.up - s }
            // 한 걸음의 왕복이 가라앉을 때까지(요청 수가 멈추고 보고가 돌아올 때까지) 실제 시간으로 기다린다.
            var settled = 0
            while settled < 2 {
                let before = server.snapshot().requests
                try await Task.sleep(for: .milliseconds(1))
                settled = (before == server.snapshot().requests && !storeA.reportInFlight && !storeB.reportInFlight) ? settled + 1 : 0
            }
            clock.advance(0.05)
            elapsed += 0.05
        }

        let final = server.snapshot()
        let m = try #require(final.match)
        let start = try #require(m.startAt)
        let goalA = try #require(m.players[a]?.goalAt)
        #expect(m.status == "finished" && m.endReason == "goal" && m.winner == a, "서버 판정: \(m.endReason ?? "-") · \(m.winner ?? "-")")
        // 엔진은 85.36초(10,243걸음)에 결승 — 하한(100 ms/m)에 깎였다가 100초가 지나 다시 보낸 보고에서 결승이 선다.
        let engineGoal = try #require(engineGoalAt)
        #expect(abs(engineGoal - 10_243.0 / 120) < 0.06, "엔진 결승 \(engineGoal)초")
        #expect(goalA - start >= 100_000 && goalA - start <= 101_300, "서버 결승 \(goalA - start)ms — 하한 뒤 1초 안에 다시 보내 섰어야 한다")
        #expect(Double(goalA - start) / 1_000 - engineGoal > 14, "★ 기준선: 엔진 결승과 서버 결승이 갈렸다(하한이 실제로 깎았다)")
        let resent = server.reports().filter { $0.user == a && $0.dist == 1_000 }
        #expect(resent.count >= 14, "결승 거리 보고를 하한이 풀릴 때까지 다시 보냈다 — \(resent.count)번")
        // B 는 30초에 커피가 떨어졌고 p_out 으로 곧바로 알렸다 → 그 뒤 침묵해도 지지 않는다(판정은 결승 A).
        let outB = try #require(m.players[b]?.outAt)
        #expect(abs(Double(outB - start) / 1_000 - 30) < 0.5, "B 연료 끝 \(outB - start)ms")
        #expect(abs((outAtB ?? 0) - 30) < 0.1)
        // 침묵: 판 중 두 보고 사이 가장 긴 틈 — 15초 패와 멀다(방송이 없으니 1초마다).
        #expect((m.players[a]?.maxGap ?? .max) <= 1_400 && (m.players[b]?.maxGap ?? .max) <= 1_400,
                "가장 긴 틈 A \(m.players[a]?.maxGap ?? -1) · B \(m.players[b]?.maxGap ?? -1)ms")
        #expect(final.stale == 0, "seq 는 늘기만 · 거리는 줄지 않는다 — 서버가 stale 을 \(final.stale)번 돌려줬다")
        for user in [a, b] {
            let sent = server.reports().filter { $0.user == user }.map { $0.dist }
            #expect(sent == sent.sorted(), "보낸 거리가 줄었다(계약 §4.5) — \(user)")
        }

        // 두 앱의 결과가 서버와 같다(winner 는 소문자 uuid — 앱도 소문자로 비교).
        let matchA = try #require(storeA.match), matchB = try #require(storeB.match)
        #expect(matchA.outcome == .win && matchA.endReason == .goal && matchA.rubyDelta == 3)
        #expect(matchA.finalMe == 1_000 && matchA.finalOpponent == 0)
        #expect(matchB.outcome == .loss && matchB.endReason == .goal && matchB.rubyDelta == -3 && matchB.finalOpponent == 1_000)
        #expect(hostA.rubyBalance == 53 && hostB.rubyBalance == 47, "승자 +2×판돈 — A \(hostA.rubyBalance ?? -1) · B \(hostB.rubyBalance ?? -1)")
        #expect(final.ruby[a] == 53 && final.ruby[b] == 47)
        #expect(finishedA == 1 && finishedB == 1, "판 끝 알림(미션 새로 읽기)은 한 번씩")
        #expect(storeA.game?.crashCount == 2, "같은 씨앗 · 같은 입력 = 엔진 시험과 같은 판(넘어짐 둘)")
        #expect(storeA.snapshot(at: clock.up).screen == .finished && !storeA.gasHeld, "끝나면 페달을 놓는다")
    }

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥도 같은 자리): 판 중에 앱이 죽었다 다시 켜지면 새 엔진은 출발선부터 손 뗀 채 다시 굴러 서버에 적힌
    /// 거리보다 짧다. 그 거리를 그대로 보내면 서버 ⑧ 단조 가드가 `stale`(안 적힘 · last_seen 안 늘어남)로 돌려 — 1초마다 보고해도 — 15초 뒤
    /// **침묵 패**가 되고, 커피가 떨어져도 `p_out` 이 안 적힌다. 계약 §4.5: `p_dist_m` 은 줄지 않는다 · 다시 켜면 `me.seq + 1` 부터.
    @Test("다시 켠 앱: 서버에 적힌 거리보다 짧게 보내지 않는다 — stale 0 · 침묵 패 없음 · 커피 끝이 적히고 결승 A 로 닫힌다")
    func restartedAppKeepsItsServerDistance() async throws {
        let clock = HDRClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDRServer(clock: clock, users: [a, b], minMsPerM: 100)
        let (storeA, _) = hdrStore(server: server, clock: clock, userID: a, label: "ra")
        let (storeB, _) = hdrStore(server: server, clock: clock, userID: b, label: "rb")
        storeA.isWindowVisible = true
        await storeA.refreshDoor(force: true)
        await storeA.challenge(userID: b)
        storeB.isWindowVisible = true
        await storeB.refreshDoor(force: true)
        await storeB.loadLobby(users: true)
        let invite = try #require(storeB.visibleInvites.first)
        await storeB.respond(matchID: invite.matchId, accept: true)
        storeA.handleSignal()
        await hdrWait("A 판") { storeA.game != nil }
        func settle(_ stores: [HillDuelStore]) async throws {
            var settled = 0
            while settled < 2 {
                let before = server.snapshot().requests
                try await Task.sleep(for: .milliseconds(1))
                settled = (before == server.snapshot().requests && stores.allSatisfy { !$0.reportInFlight }) ? settled + 1 : 0
            }
        }

        // 둘 다 가속을 밟고 출발 뒤 20초를 달린다.
        var elapsed = 0.0
        while elapsed < 60 {
            storeA.tick()
            storeB.tick()
            if storeA.acceptsPedals, !storeA.gasHeld { storeA.pedal(gas: true, down: true) }
            if storeB.acceptsPedals, !storeB.gasHeld { storeB.pedal(gas: true, down: true) }
            try await settle([storeA, storeB])
            if let s = storeA.startUptime, clock.up - s >= 20 { break }
            clock.advance(0.05)
            elapsed += 0.05
        }
        let m0 = try #require(server.snapshot().match)
        let start = try #require(m0.startAt)
        let before = try #require(m0.players[b]).dist
        let seqBefore = try #require(m0.players[b]).seq
        #expect(before > 50, "B 는 20초 동안 서버에 \(before) m 를 적었다")

        // B 의 앱이 죽는다(옛 스토어는 더 안 돈다) → 1초 뒤 다시 켠 앱: 새 스토어가 로비의 active_match_id 로 판을 되찾는다. 손가락은 아직 안 올렸다.
        // 다시 뜨는 1초를 흘린다 — 옛 앱의 마지막 보고가 바로 이 순간에 적혔을 수 있어, 같은 순간을 경계로 자르면 옛 보고(시간 하한에 잘리기 전
        // 거리 · 앞 번호)가 '다시 켠 뒤' 보고에 섞인다(12-07 아이폰 검토: 출발 박자에 따라 옛 보고 seq 22 · 246 m 가 첫 장으로 잡혀 빨강).
        clock.advance(1)
        let restartAt = clock.nowMs
        let (revived, _) = hdrStore(server: server, clock: clock, userID: b, label: "rb2")
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        #expect(revived.match?.id == m0.id, "다시 켠 앱이 진행 판을 되찾았다")
        revived.tick()
        try await settle([storeA, revived])
        let engine = try #require(revived.game)
        // ★ 기준선: 다시 켠 엔진의 거리는 서버 거리보다 짧다 — 엔진 거리를 그대로 보냈다면 서버가 stale 로 돌려줬을 값이다.
        #expect(engine.score < before, "다시 켠 엔진 \(engine.score) m · 서버 \(before) m")
        let firstAfter = try #require(server.reports().first { $0.user == b && $0.at >= restartAt }, "다시 켠 앱이 보고하지 않았다")
        #expect(firstAfter.seq == seqBefore + 1, "다시 켜면 state.me.seq + 1 부터(계약 §4.5) — \(firstAfter.seq)")
        #expect(firstAfter.dist >= before, "다시 켠 앱이 서버 거리보다 짧게 보냈다 — \(firstAfter.dist) < \(before)")

        // A 는 계속 밟고 · 다시 켠 B 는 손을 안 댄다 → B 는 출발 30초에 커피가 떨어지고 A 가 결승에 먼저 닿는다.
        while elapsed < 260, !(storeA.match?.isFinished == true && revived.match?.isFinished == true) {
            storeA.tick()
            revived.tick()
            if storeA.acceptsPedals, !storeA.gasHeld { storeA.pedal(gas: true, down: true) }
            try await settle([storeA, revived])
            clock.advance(0.05)
            elapsed += 0.05
        }
        let afterRestart = server.reports().filter { $0.user == b && $0.at >= restartAt }
        let staleAfter = afterRestart.filter { $0.stale }.count
        #expect(staleAfter == 0, "다시 켠 앱의 보고가 stale 로 버려졌다 — \(staleAfter)번")
        let sent = afterRestart.map { $0.dist }
        #expect(sent == sent.sorted() && (sent.first ?? 0) >= before, "다시 켠 앱이 보낸 거리가 줄었다 — \(sent.prefix(5))")
        let m = try #require(server.snapshot().match)
        #expect(m.status == "finished")
        #expect(m.endReason == "goal" && m.winner == a, "다시 켠 B 가 침묵 패로 판을 닫았다 — \(m.endReason ?? "-") · \(m.winner ?? "-")")
        let outB = try #require(m.players[b]?.outAt, "다시 켠 B 의 커피 끝(p_out)이 서버에 안 적혔다")
        #expect(abs(Double(outB - start) / 1_000 - 30) < 1.5, "B 커피 끝 \(outB - start)ms")
        #expect(m.players[b]?.dist == before, "커피 끝은 서버 거리 그대로 굳는다(줄지 않는다)")
        #expect(revived.match?.outcome == .loss && revived.match?.endReason == .goal)
        #expect(revived.match?.finalMe == before)
    }

    /// 없으면: 넘어져 멈춘 3초 · 결승 뒤 상대를 기다리는 동안 보고를 멈춘 쪽이 15초 침묵으로 진다 — 또는 거꾸로, 정말 끊긴 쪽이 안 진다.
    @Test("침묵: 판 중에 한쪽 앱이 사라지면(보고 0) 15초 뒤 그쪽 패 disconnect — 남은 쪽은 계속 보고해서 이긴다")
    func silentSideLosesByDisconnect() async throws {
        let clock = HDRClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDRServer(clock: clock, users: [a, b], minMsPerM: 45)
        let (storeA, _) = hdrStore(server: server, clock: clock, userID: a, label: "sa")
        let (storeB, _) = hdrStore(server: server, clock: clock, userID: b, label: "sb")
        storeA.isWindowVisible = true
        await storeA.refreshDoor(force: true)
        await storeA.challenge(userID: b)
        storeB.isWindowVisible = true
        // 앱에서 B 의 창은 문을 읽은 뒤에 로비를 읽는다(`windowDidShow` → refreshDoor → refreshAll) — 문이 닫힌 앱엔 받은 신청이 안 선다.
        await storeB.refreshDoor(force: true)
        await storeB.loadLobby(users: true)
        let invite = try #require(storeB.visibleInvites.first)
        await storeB.respond(matchID: invite.matchId, accept: true)
        storeA.handleSignal()
        await hdrWait("A 판") { storeA.game != nil }
        // 둘 다 준비 · 시작 뒤 5초까지는 둘 다 돈다. 그 뒤 B 의 앱이 사라진다(tick 을 더 안 부른다).
        var elapsed = 0.0
        var bGone = false
        while elapsed < 60, storeA.match?.isFinished != true {
            storeA.tick()
            if !bGone { storeB.tick() }
            if let s = storeA.startUptime, clock.up - s > 5 { bGone = true }
            var settled = 0
            while settled < 2 {
                let before = server.snapshot().requests
                try await Task.sleep(for: .milliseconds(1))
                settled = (before == server.snapshot().requests && !storeA.reportInFlight && !storeB.reportInFlight) ? settled + 1 : 0
            }
            clock.advance(0.05)
            elapsed += 0.05
        }
        let m = try #require(server.snapshot().match)
        #expect(m.endReason == "disconnect" && m.winner == a, "\(m.endReason ?? "-") · \(m.winner ?? "-")")
        let finishedAt = try #require(m.finishedAt), start = try #require(m.startAt)
        let lastB = try #require(m.players[b]?.lastSeen)
        #expect(lastB - start > 4_000 && lastB - start < 6_000, "B 는 시작 뒤 5초 언저리까지 보고했다 — \(lastB - start)ms")
        #expect(finishedAt - lastB > 15_000 && finishedAt - lastB <= 16_200,
                "B 의 마지막 보고 + 15초 뒤(다음 A 보고에서) 닫혀야 한다 — \(finishedAt - lastB)ms")
        #expect(storeA.match?.outcome == .win && storeA.match?.endReason == .disconnect)
        // ★ 기준선: A 는 같은 동안 페달을 안 밟아 0 m 인데도 지지 않았다(거리가 아니라 보고가 침묵을 막는다).
        #expect(storeA.game?.score == 0)
    }
}
