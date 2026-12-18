import Foundation
import Testing
@testable import CheckCore
@testable import CheckMobileKit

// 아잉 언덕 드라이브 1:1 — 폰 **가짜 서버 + 진짜 스토어 둘** 왕복 시험(맥 0e7a0174 `V04xxHillDuelRoundTripTests` 의 꼴 · 메모
// stub-tests-hide-roundtrip-bugs).
//
// 스텁 시험은 서버가 무엇을 적는지 모른다: 시간 하한으로 깎인 거리 · 카운트다운 중 안 적힘 · 250ms 하한 · 결승 뒤 굳음 · 15초 침묵 패 ·
// 판정 순서. 그래서 가짜 서버가 계약(CONTRACT-hill-duel.md §2 · §4.5 · §5)의 규칙을 그대로 **계산**하고, 두 사람의 진짜 스토어(폰과 같은
// 설정 — 아이폰 문 `hill_duel_ios_min_build`)가 폰 시험 스택(`MobileStubURLProtocol` · `BaseHoldURLProtocol` 세션) 위에서 겨룬다.
// 폰에만 있는 것: 문 이름(맥 문은 이 서버에서 **닫혀** 있다 — 폰이 맥 문을 읽으면 판이 안 선다) · 앱 내림/돌아옴(iOS 는 내리면 판 루프가
// 멎는다 — 10초 안에 돌아오면 산다 · 15초 넘으면 침묵 패, 돌아오자마자 판 상태를 다시 물어 결과를 본다).
// 시험 DB 는 쓰지 않는다 — 서버 SQL 자체의 시험은 서버 갈래가 한다.

/// 계약대로 계산하는 가짜 hill_duel 서버(한 판 · 두 사람).
final class HDPRServer: @unchecked Sendable {
    struct Player {
        var readyAt: Int?
        var seq = 0
        var dist = 0
        var goalAt: Int?
        var outAt: Int?
        var lastSeen: Int?
        var lastWrite: Int?
        /// 판 중(시작 뒤 · 결승/연료 끝 전) 두 보고 사이 가장 긴 틈(ms).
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

    let clock: HDPClock
    let goalM = 1_000
    let limitS = 180
    /// 시간 하한(ms/m). 운영은 45 — 시험은 100 으로 올려 '엔진은 결승인데 서버는 아직'을 만든다.
    let minMsPerM: Int
    let seed: UInt64 = 20_261_206
    private let lock = NSLock()
    private(set) var match: Match?
    private(set) var ruby: [String: Int]
    private(set) var staleCount = 0
    private(set) var requestCount = 0
    private(set) var doorReads: [String] = []
    private(set) var reportLog: [(user: String, at: Int, seq: Int, dist: Int, out: Bool, written: Bool, stale: Bool)] = []
    private(set) var stateLog: [(user: String, at: Int)] = []

    init(clock: HDPClock, users: [String], minMsPerM: Int) {
        self.clock = clock
        self.minMsPerM = minMsPerM
        ruby = Dictionary(uniqueKeysWithValues: users.map { ($0, 50) })
    }

    func snapshot() -> (match: Match?, ruby: [String: Int], stale: Int, requests: Int, doors: [String]) {
        lock.lock(); defer { lock.unlock() }
        return (match, ruby, staleCount, requestCount, doorReads)
    }

    func reports() -> [(user: String, at: Int, seq: Int, dist: Int, out: Bool, written: Bool, stale: Bool)] {
        lock.lock(); defer { lock.unlock() }
        return reportLog
    }

    func states() -> [(user: String, at: Int)] {
        lock.lock(); defer { lock.unlock() }
        return stateLog
    }

    private var nowMs: Int { Int((clock.wall * 1_000).rounded()) }

    // MARK: 처리기

    func handle(caller: String, request: MobileStubRequest) -> MobileStubResponse {
        lock.lock(); defer { lock.unlock() }
        requestCount += 1
        let rpc = request.rpcName ?? request.path
        let args = (try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8))) as? [String: Any] ?? [:]
        let now = nowMs
        settle(now: now)
        let object: Any
        switch rpc {
        case HillDuelWire.iosDoorRPC:
            doorReads.append(rpc)
            object = 1
        case HillDuelWire.doorRPC:
            // 맥 문 — 이 시험의 서버에선 닫혀 있다(폰이 이 문을 읽으면 입구가 안 열린다).
            doorReads.append(rpc)
            object = 2_147_483_647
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
            guard let m = match, m.id == (args["p_match_id"] as? String)?.lowercased(), m.challenger == caller || m.opponent == caller
            else { object = ["status": "not_found"]; break }
            stateLog.append((caller, now))
            object = ["status": "ok", "state": state(for: caller, now: now)]
        case "hill_duel_ranking":
            object = ["status": "ok", "server_now_ms": now, "rows": [] as [Any]]
        default:
            return .missingFunction(rpc)
        }
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
        return .json(String(decoding: data, as: UTF8.self))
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

/// 폰과 같은 설정의 진짜 스토어 하나(아이폰 문 · 앱 build 1 · 방송 없음).
@MainActor
private func hdprStore(server: HDPRServer, clock: HDPClock, userID: String, label: String) -> (HillDuelStore, HDPHost, String) {
    let host = BaseStub.makeHost("hill-rt-\(label)")
    MobileStubURLProtocol.register(host: host) { [server] request in server.handle(caller: userID, request: request) }
    let owner = HDPHost(service: BaseStub.makeService(host: host), userID: userID)
    HDPRetention.hosts.append(owner)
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
    store.doorRPCName = HillDuelWire.iosDoorRPC   // 폰 앱 모델(MobileAppModel)과 같은 줄
    store.appBuild = { 1 }
    store.makeFrameChannel = { nil }
    return (store, owner, host)
}

@MainActor
private func hdprWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try? await Task.sleep(for: .milliseconds(2))
    }
}

/// 한 걸음의 왕복이 가라앉을 때까지(요청 수가 멈추고 보고가 돌아올 때까지) 실제 시간으로 기다린다.
@MainActor
private func hdprSettle(_ server: HDPRServer, _ stores: [HillDuelStore]) async throws {
    var settled = 0
    while settled < 2 {
        let before = server.snapshot().requests
        try await Task.sleep(for: .milliseconds(1))
        let quiet = before == server.snapshot().requests && stores.allSatisfy { !$0.reportInFlight && $0.statePollSentUptime == nil }
        settled = quiet ? settled + 1 : 0
    }
}

/// 신청 → 수락 → A 판까지(둘 다 창을 연 폰). 시작 전 상태로 돌려준다.
@MainActor
private func hdprStartMatch(_ server: HDPRServer, a: HillDuelStore, b: HillDuelStore, bID: String) async throws {
    a.isWindowVisible = true
    await a.refreshDoor(force: true)
    await a.challenge(userID: bID)
    b.isWindowVisible = true
    await b.refreshDoor(force: true)
    await b.loadLobby(users: true)
    let invite = try #require(b.visibleInvites.first, "B 가 받은 신청을 못 봤다")
    await b.respond(matchID: invite.matchId, accept: true)
    a.handleSignal()
    await hdprWait("A 판") { a.game != nil }
}

@MainActor
@Suite("언덕 1:1 폰 왕복 — 가짜 서버(계약 규칙 계산) + 진짜 스토어 둘", .serialized)
struct V1024HillDuelRoundTripTests {
    /// 없으면(스텁만 있으면 초록으로 지나가는 결함):
    ///  · 폰이 맥 문을 읽으면 입구가 안 열린다 · 엔진 결승을 서버가 하한으로 깎으면 1초마다 다시 보내야 결승이 선다.
    ///  · 연료가 떨어진 쪽이 p_out 없이 보고를 끊으면 15초 침묵 패 · 대문자 상대 id 와 소문자 winner 를 그대로 비교하면 이긴 사람이 '졌어요'.
    @Test("신청 → 수락 → 3-2-1 → 경주(A 가속 · B 가만히) → B 연료 끝 → A 결승(하한에 깎였다가 다시 보내 선다) → 결과 · 루비")
    func fullRaceAgainstTheContractServer() async throws {
        let clock = HDPClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDPRServer(clock: clock, users: [a, b], minMsPerM: 100)
        let (storeA, hostA, hA) = hdprStore(server: server, clock: clock, userID: a, label: "a")
        let (storeB, hostB, hB) = hdprStore(server: server, clock: clock, userID: b, label: "b")
        defer { MobileStubURLProtocol.unregister(host: hA); MobileStubURLProtocol.unregister(host: hB) }
        var finishedA = 0, finishedB = 0, startedA = 0, invitesB: [String] = []
        storeA.onMatchFinished = { finishedA += 1 }
        storeB.onMatchFinished = { finishedB += 1 }
        storeA.onMatchStarted = { _ in startedA += 1 }
        storeB.onInviteArrived = { invitesB.append($0.matchId) }

        // 문(아이폰 문만 읽는다) · 로비 · 신청(상대 id 를 **대문자**로 보낸다 — 서버가 소문자로 받는다).
        await storeA.refreshDoor(force: true)
        await storeB.refreshDoor(force: true)
        #expect(storeA.doorOpen && storeB.doorOpen, "폰은 아이폰 문(열림)을 읽어야 한다")
        #expect(Set(server.snapshot().doors) == [HillDuelWire.iosDoorRPC], "읽은 문: \(server.snapshot().doors)")
        storeA.isWindowVisible = true
        await storeA.loadLobby(users: true)
        await storeA.challenge(userID: b.uppercased())
        #expect(storeA.outgoing?.to?.id == b, "보낸 신청이 로비에 섰다(소문자)")

        storeB.handleSignal()
        await hdprWait("B 받은 신청") { storeB.hasIncomingInvite }
        #expect(invitesB.count == 1)
        let invite = try #require(storeB.visibleInvites.first)
        await storeB.respond(matchID: invite.matchId, accept: true)
        #expect(storeB.match?.seed == 20_261_206 && storeB.isWindowVisible && storeB.game != nil)
        storeA.handleSignal()
        await hdprWait("A 판") { storeA.match != nil && storeA.game != nil }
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
            try await hdprSettle(server, [storeA, storeB])
            clock.advance(0.05)
            elapsed += 0.05
        }

        let final = server.snapshot()
        let m = try #require(final.match)
        let start = try #require(m.startAt)
        let goalA = try #require(m.players[a]?.goalAt)
        #expect(m.status == "finished" && m.endReason == "goal" && m.winner == a, "서버 판정: \(m.endReason ?? "-") · \(m.winner ?? "-")")
        let engineGoal = try #require(engineGoalAt)
        #expect(abs(engineGoal - 10_243.0 / 120) < 0.06, "엔진 결승 \(engineGoal)초")
        #expect(goalA - start >= 100_000 && goalA - start <= 101_300, "서버 결승 \(goalA - start)ms — 하한 뒤 1초 안에 다시 보내 섰어야 한다")
        #expect(Double(goalA - start) / 1_000 - engineGoal > 14, "★ 기준선: 엔진 결승과 서버 결승이 갈렸다(하한이 실제로 깎았다)")
        let resent = server.reports().filter { $0.user == a && $0.dist == 1_000 }
        #expect(resent.count >= 14, "결승 거리 보고를 하한이 풀릴 때까지 다시 보냈다 — \(resent.count)번")
        let outB = try #require(m.players[b]?.outAt)
        #expect(abs(Double(outB - start) / 1_000 - 30) < 0.5, "B 연료 끝 \(outB - start)ms")
        #expect(abs((outAtB ?? 0) - 30) < 0.1)
        #expect((m.players[a]?.maxGap ?? .max) <= 1_400 && (m.players[b]?.maxGap ?? .max) <= 1_400,
                "가장 긴 틈 A \(m.players[a]?.maxGap ?? -1) · B \(m.players[b]?.maxGap ?? -1)ms — 방송이 없으니 1초마다")
        #expect(final.stale == 0, "seq 는 늘기만 · 거리는 줄지 않는다 — 서버가 stale 을 \(final.stale)번 돌려줬다")
        for user in [a, b] {
            let sent = server.reports().filter { $0.user == user }.map { $0.dist }
            #expect(sent == sent.sorted(), "보낸 거리가 줄었다(계약 §4.5) — \(user)")
        }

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

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥 · 아이폰도 같은 자리): 판 중에 앱이 죽었다 다시 켜지면(iOS 는 내린 앱을 시스템이 자주 죽인다)
    /// 새 엔진은 출발선부터 손 뗀 채 다시 굴러 서버에 적힌 거리보다 짧다. 그 거리를 그대로 보내면 서버 ⑧ 단조 가드가 `stale`(안 적힘 ·
    /// last_seen 안 늘어남)로 돌려 — 1초마다 보고해도 — 15초 뒤 **침묵 패**가 되고, 커피가 떨어져도 `p_out` 이 안 적힌다.
    /// 계약 §4.5: `p_dist_m` 은 줄지 않는다 · 다시 켜면 `me.seq + 1` 부터.
    @Test("다시 켠 앱: 서버에 적힌 거리보다 짧게 보내지 않는다 — stale 0 · 침묵 패 없음 · 커피 끝이 적히고 결승 A 로 닫힌다")
    func restartedAppKeepsItsServerDistance() async throws {
        let clock = HDPClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDPRServer(clock: clock, users: [a, b], minMsPerM: 100)
        let (storeA, _, hA) = hdprStore(server: server, clock: clock, userID: a, label: "ra")
        let (storeB, _, hB) = hdprStore(server: server, clock: clock, userID: b, label: "rb")
        var revivedHost: String?
        defer {
            MobileStubURLProtocol.unregister(host: hA)
            MobileStubURLProtocol.unregister(host: hB)
            if let revivedHost { MobileStubURLProtocol.unregister(host: revivedHost) }
        }
        try await hdprStartMatch(server, a: storeA, b: storeB, bID: b)

        // 둘 다 가속을 밟고 출발 뒤 20초를 달린다.
        var elapsed = 0.0
        while elapsed < 60 {
            storeA.tick()
            storeB.tick()
            if storeA.acceptsPedals, !storeA.gasHeld { storeA.pedal(gas: true, down: true) }
            if storeB.acceptsPedals, !storeB.gasHeld { storeB.pedal(gas: true, down: true) }
            try await hdprSettle(server, [storeA, storeB])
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
        let restartAt = Int((clock.wall * 1_000).rounded())
        let (revived, _, hR) = hdprStore(server: server, clock: clock, userID: b, label: "rb2")
        revivedHost = hR
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        #expect(revived.match?.id == m0.id, "다시 켠 앱이 진행 판을 되찾았다")
        revived.tick()
        try await hdprSettle(server, [storeA, revived])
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
            try await hdprSettle(server, [storeA, revived])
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

    /// 폰만의 위험: iOS 는 앱을 내리면 판 루프가 멎는다(보고 0). 계약의 침묵 한도(15초)보다 짧게 다녀오면 살고, 길면 진다 —
    /// 그리고 어느 쪽이든 돌아오자마자 판 상태를 물어 **서버가 정한 결과**를 본다(GamesStore 가 내림/돌아옴에 부르는 코어 호출 그대로).
    @Test("앱 내림: 8초 다녀오면 판이 이어진다 · 16초면 그쪽 침묵 패 — 돌아오자마자 state 로 결과를 본다", arguments: [8.0, 16.0])
    func backgroundTripAgainstSilenceLimit(away: Double) async throws {
        let clock = HDPClock()
        let a = "0000000a-0000-4000-8000-00000000000a", b = "0000000b-0000-4000-8000-00000000000b"
        let server = HDPRServer(clock: clock, users: [a, b], minMsPerM: 45)
        let (storeA, _, hA) = hdprStore(server: server, clock: clock, userID: a, label: "ba")
        let (storeB, _, hB) = hdprStore(server: server, clock: clock, userID: b, label: "bb")
        defer { MobileStubURLProtocol.unregister(host: hA); MobileStubURLProtocol.unregister(host: hB) }
        try await hdprStartMatch(server, a: storeA, b: storeB, bID: b)
        // 시작 뒤 5초까지는 둘 다 돈다(B 는 가속을 밟고 있다).
        var elapsed = 0.0
        var leftAt: Double?
        var returnedAt: Double?
        var statesAtReturn = 0
        while elapsed < 60 {
            storeA.tick()
            let gone = leftAt.map { clock.up - $0 < away } ?? false
            if !gone { storeB.tick() }
            if storeB.acceptsPedals, !storeB.gasHeld, leftAt == nil { storeB.pedal(gas: true, down: true) }
            if leftAt == nil, let s = storeB.startUptime, clock.up - s > 5 {
                // 앱 내림(GamesStore.sceneWillResignActive · appDidEnterBackground 의 코어 호출).
                storeB.releasePedals()
                storeB.windowOcclusionDidChange(visible: false)
                leftAt = clock.up
                #expect(!storeB.gasHeld && storeB.game?.gasHeld == false, "내리면 페달이 놓인다")
            }
            if let left = leftAt, returnedAt == nil, clock.up - left >= away {
                // 돌아옴(GamesStore.hillDuelDidBecomeActive — 화면 · 창이 떠 있던 판).
                statesAtReturn = server.states().filter { $0.user == b }.count
                storeB.windowOcclusionDidChange(visible: true)
                storeB.handleSignal()
                returnedAt = clock.up
                try await hdprSettle(server, [storeA, storeB])
                #expect(server.states().filter { $0.user == b }.count > statesAtReturn, "돌아오자마자 판 상태를 묻지 않았다")
                if away > 15 {
                    #expect(storeB.match?.isFinished == true && storeB.match?.outcome == .loss && storeB.match?.endReason == .disconnect,
                            "돌아온 B 가 서버가 정한 침묵 패를 곧바로 못 봤다")
                }
            }
            try await hdprSettle(server, [storeA, storeB])
            clock.advance(0.05)
            elapsed += 0.05
            if returnedAt != nil, clock.up - (returnedAt ?? 0) > 3 { break }
        }
        let m = try #require(server.snapshot().match)
        if away > 15 {
            #expect(m.status == "finished" && m.endReason == "disconnect" && m.winner == a, "\(m.status) · \(m.endReason ?? "-")")
        } else {
            // ★ 기준선: 침묵 한도 안에 돌아왔다 — 판은 이어지고, 돌아온 뒤 B 의 보고가 다시 적힌다.
            #expect(m.status == "active", "8초 다녀왔는데 판이 끝났다 — \(m.endReason ?? "-")")
            let back = try #require(returnedAt)
            let start = try #require(m.startAt)
            let resumed = server.reports().filter { $0.user == b && $0.written && Double($0.at - start) / 1_000 > 5 + away }
            #expect(!resumed.isEmpty && back > 0, "돌아온 뒤 B 의 보고가 적히지 않았다")
            #expect((m.players[b]?.dist ?? 0) > 0)
            #expect(storeB.match?.isFinished == false && storeB.acceptsPedals, "돌아온 B 는 다시 페달을 밟을 수 있다")
        }
    }
}
