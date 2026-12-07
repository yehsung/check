import Foundation
import Testing
@testable import CheckCore

// 아잉 언덕 드라이브 1:1(hill_duel) — 와이어 · 방송 프레임 · 유령 시험.
// 서버 응답은 계약(CONTRACT-hill-duel.md §4 · §5)과 서버 초안 `hill_duel__state` 의 jsonb_build_object 칸 이름 그대로 **손으로 쓴 견본**이다
// (이 갈래는 시험 DB 를 쓰지 않는다 — 서버 검토 갈래가 하네스를 쓰는 중). 사람 번호는 지어낸 값(00000000-0000-4000-8000-…)이다.
// 판 흐름 시험(가짜 서버 + 진짜 스토어 둘)은 V04xxHillDuelRoundTripTests 에 있다.

let hdwMe = "00000000-0000-4000-8000-000000000001"
let hdwPeer = "00000000-0000-4000-8000-000000000002"
let hdwMatch = "aaaaaaaa-0000-4000-8000-0000000000aa"

func hdwDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 계약 §5 의 `state` 한 장(내 시점). 시각은 서버 ms.
func hdwStateJSON(status: String = "active", nowMs: Double = 1_800_000_000_000, startMs: Double? = nil, stake: Int = 3,
                  seed: String = "20261206", meReady: Bool = true, opReady: Bool = true, meSeq: Int = 1, meDist: Int = 0,
                  opDist: Int = 0, meGoalMs: Double? = nil, meOutMs: Double? = nil, opGoalMs: Double? = nil, opOutMs: Double? = nil,
                  result: String? = nil, winner: String? = nil, reason: String? = nil, finalMe: Int? = nil, finalOp: Int? = nil,
                  myDevice: String? = "this", frames: Bool = true, terrain: Int = 1, physics: Int = 1, matchID: String = hdwMatch,
                  ruby: Int = 47, goalM: Int = 1_000, limitS: Int = 180, opSeq: Int = 4, finishedMs: Double? = nil) -> String {
    func num(_ v: Double?) -> String { v.map { String(format: "%.0f", $0) } ?? "null" }
    func str(_ v: String?) -> String { v.map { "\"\($0)\"" } ?? "null" }
    let accepted = nowMs - 5_000
    let end = startMs.map { $0 + Double(limitS) * 1_000 }
    let final = (finalMe != nil || finalOp != nil) ? "{\"me_m\": \(finalMe ?? 0), \"opponent_m\": \(finalOp ?? 0)}" : "null"
    let framesJSON = frames ? "{\"on\": true, \"topic\": \"hill_duel:\(matchID)\"}" : "null"
    return """
    {"match_id": "\(matchID)", "status": "\(status)", "stake": \(stake), "seed": \(seed), "terrain_version": \(terrain),
     "physics_version": \(physics), "goal_m": \(goalM), "limit_s": \(limitS), "server_now_ms": \(num(nowMs)), "accepted_at_ms": \(num(accepted)),
     "ready_deadline_ms": \(num(accepted + 30_000)), "start_at_ms": \(num(startMs)), "end_at_ms": \(num(end)),
     "grace_end_ms": \(num(end.map { $0 + 3_000 })), "finished_at_ms": \(status == "finished" ? num(finishedMs ?? nowMs) : "null"),
     "report_ms": 1000, "checkpoint_ms": 3000, "silence_ms": 15000, "countdown_ms": 3000, "frame_ms": 200,
     "me": {"id": "\(hdwMe)", "display_name": "시험사용자1", "avatar_url": null, "character": "aing", "ready": \(meReady),
            "seq": \(meSeq), "dist_m": \(meDist), "goal_at_ms": \(num(meGoalMs)), "out_at_ms": \(num(meOutMs)), "last_seen_ms": \(num(nowMs))},
     "opponent": {"id": "\(hdwPeer)", "display_name": "시험사용자2", "avatar_url": null, "character": "fox", "ready": \(opReady),
            "seq": \(opSeq), "dist_m": \(opDist), "goal_at_ms": \(num(opGoalMs)), "out_at_ms": \(num(opOutMs)), "last_seen_ms": \(num(nowMs))},
     "result": \(str(result)), "winner": \(str(winner)), "end_reason": \(str(reason)), "final": \(final),
     "my_device": \(str(myDevice)), "frames": \(framesJSON), "ruby_balance": \(ruby)}
    """
}

func hdwAction(_ status: String = "ok", state: String? = nil, extra: String = "") -> String {
    let body = state.map { "\"state\": \($0)" } ?? "\"server_now_ms\": 1800000000000"
    return "{\"status\": \"\(status)\"\(extra.isEmpty ? "" : ", " + extra), \(body)}"
}

func hdwLobbyJSON(nowMs: Double = 1_800_000_000_000, users: Bool = true, incoming: [(id: String, from: String, name: String, expires: Double)] = [],
                  outgoing: (id: String, to: String, expires: Double)? = nil, active: String? = nil, stakes: String = "[3, 5, 10]",
                  terrain: Int = 1, physics: Int = 1) -> String {
    let inc = incoming.map { row in
        """
        {"match_id": "\(row.id)", "from": {"id": "\(row.from)", "display_name": "\(row.name)", "character": "fox"}, "stake": 3,
         "expires_at_ms": \(String(format: "%.0f", row.expires)), "terrain_version": 1, "physics_version": 1}
        """
    }.joined(separator: ",")
    let out = outgoing.map { row in
        """
        {"match_id": "\(row.id)", "to": {"id": "\(row.to)", "display_name": "받는사람", "character": "aing"}, "stake": 5,
         "expires_at_ms": \(String(format: "%.0f", row.expires)), "terrain_version": 1, "physics_version": 1}
        """
    } ?? "null"
    let people = users ? """
    [{"id": "\(hdwPeer)", "display_name": "시험사용자2", "avatar_url": null, "character": "fox", "is_working": true,
      "in_match": false, "capable": true, "focus_mode": false},
     {"id": "00000000-0000-4000-8000-000000000003", "display_name": "옛앱사람", "avatar_url": null, "character": "aing",
      "is_working": false, "in_match": false, "capable": false, "focus_mode": false}]
    """ : "[]"
    let record = users ? "\"wins\": 4, \"losses\": 2, \"draws\": 1" : "\"wins\": null, \"losses\": null, \"draws\": null"
    return """
    {"status": "ok", "server_now_ms": \(String(format: "%.0f", nowMs)), "stakes": \(stakes), "goal_m": 1000, "limit_s": 180,
     "terrain_version": \(terrain), "physics_version": \(physics),
     "me": {"ruby_balance": 50, \(record), "active_match_id": \(active.map { "\"\($0)\"" } ?? "null"),
            "incoming": [\(inc)], "outgoing": \(out)},
     "users": \(people)}
    """
}

@Suite("언덕 드라이브 1:1 와이어 — 계약 견본을 앱 디코더로")
struct V04xxHillDuelWireTests {
    @Test("로비: 판돈 · 판 번호 · 받은 신청 · 보낸 신청 · 사람(capable) · 전적 — 가벼운 로비는 전적이 null")
    func lobbyDecodes() throws {
        let lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(
            incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdwPeer, name: "시험사용자2", expires: 1_800_000_060_000)],
            outgoing: (id: "cccccccc-0000-4000-8000-0000000000cc", to: hdwPeer, expires: 1_800_000_050_000)))
        #expect(lobby.status == .ok && lobby.stakes == [3, 5, 10] && lobby.versionsMatchApp)
        let invite = try #require(lobby.me?.incoming?.first)
        #expect(invite.from?.id == hdwPeer && invite.stake == 3 && invite.expiresAtMs == 1_800_000_060_000 && invite.matchesThisApp)
        #expect(lobby.me?.outgoing?.to?.displayName == "받는사람" && lobby.me?.wins == 4 && lobby.me?.rubyBalance == 50)
        let people = lobby.users ?? []
        #expect(people.map(\.canBeChallenged) == [true, false], "capable=false 인 사람(옛 앱)은 신청 단추가 꺼진다")
        let light = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(users: false))
        #expect(light.users == [] && light.me?.wins == nil && light.me?.losses == nil)
        // 그룹 모드는 판돈 0 이 들어온다 — 그대로 보여 준다(앱이 거르지 않는다).
        let group = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(stakes: "[0, 3, 5, 10]"))
        #expect(group.stakes == [0, 3, 5, 10])
        // ★ 기준선: 서버 판 번호가 앱과 다르면 versionsMatchApp 이 거짓(같은 값만 넣으면 영원히 초록).
        let newer = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(terrain: HillDuelWire.terrainVersion + 1))
        #expect(!newer.versionsMatchApp)
    }

    @Test("state: 진행 중(씨앗 · 시각 · 방송 토픽) · 끝난 판(winner · final · end_reason) · 다른 기기 · 모르는 사유")
    func stateDecodes() throws {
        let active = try hdwDecode(HillDuelActionResponse.self, hdwAction(state: hdwStateJSON(startMs: 1_800_000_003_000)))
        let state = try #require(active.state)
        #expect(state.isActive && state.seed == 20_261_206 && state.startAtMs == 1_800_000_003_000 && state.endAtMs == 1_800_000_183_000)
        #expect(state.frames?.activeTopic == "hill_duel:" + hdwMatch && state.checkpointMs == 3_000 && state.reportMs == 1_000)
        #expect(state.me?.ready == true && state.opponent?.character == "fox" && state.rubyBalance == 47)
        // 씨앗은 2^53−1 까지 온다(UInt64 로 그대로).
        let bigSeed = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(seed: "9007199254740991"))
        #expect(bigSeed.seed == 9_007_199_254_740_991)
        let finished = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", startMs: 1_799_999_900_000, meDist: 1_000, opDist: 612, meGoalMs: 1_799_999_990_000,
            result: "opponent_win", winner: hdwMe, reason: "goal", finalMe: 1_000, finalOp: 612, frames: false))
        #expect(finished.isFinished && finished.endReason == .goal && finished.final?.meM == 1_000 && finished.final?.opponentM == 612)
        #expect(finished.frames == nil && finished.frames?.activeTopic == nil)
        #expect(HillDuelStore.outcome(result: finished.result, winner: finished.winner, myID: hdwMe) == .win,
                "result 의 challenger/opponent 는 판 행 기준 — 화면은 winner 로 정한다")
        #expect(HillDuelStore.outcome(result: finished.result, winner: finished.winner, myID: hdwPeer) == .loss)
        #expect(HillDuelStore.outcome(result: "draw", winner: nil, myID: hdwMe) == .draw)
        let other = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(myDevice: "other", frames: false))
        #expect(other.isOtherDevice)
        let noShow = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", result: "draw", reason: "no_show"))
        #expect(noShow.endReason == .noShow && noShow.endReason?.isVoidLike == true)
        let future = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", reason: "meteor"))
        #expect(future.endReason == .unknown, "모르는 사유는 unknown 으로 접는다(디코딩이 죽지 않게)")
        let futureStatus = try hdwDecode(HillDuelActionResponse.self, "{\"status\": \"rate_limited\"}")
        #expect(futureStatus.status == .unknown)
    }

    @Test("요청 몸: 이름으로 보내는 인자 · 판 번호 둘 · 보고 p_out · 순위는 값 있는 키만")
    func requestBodies() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.sortedKeys]
        func text(_ value: some Encodable) throws -> String { String(decoding: try encoder.encode(value), as: UTF8.self) }
        #expect(try text(HillDuelReportRequest(pMatchId: hdwMatch, pSeq: 7, pDistM: 431, pOut: true))
                == "{\"p_dist_m\":431,\"p_match_id\":\"\(hdwMatch)\",\"p_out\":true,\"p_protocol\":1,\"p_seq\":7}")
        #expect(try text(HillDuelChallengeRequest(pOpponent: hdwPeer, pStake: 5))
                == "{\"p_opponent\":\"\(hdwPeer)\",\"p_physics_version\":\(HillCar.hillPhysicsVersion),\"p_protocol\":1,\"p_stake\":5,\"p_terrain_version\":\(HillTerrain.hillTerrainVersion)}")
        #expect(try text(HillDuelRespondRequest(pMatchId: hdwMatch, pAccept: false)).contains("\"p_accept\":false"))
        #expect(try text(HillDuelRankingRequest()) == "{\"p_protocol\":1}")
        #expect(try text(HillDuelRankingRequest(pScope: "global")) == "{\"p_protocol\":1,\"p_scope\":\"global\"}")
        #expect(try text(HillDuelDoorRequest()) == "{}")
        #expect(HillDuelWire.RPC.allCases.map(\.rawValue).allSatisfy { $0.hasPrefix("hill_duel_") })
        #expect(HillDuelWire.doorRPC == "hill_duel_min_build" && HillDuelWire.broadcastEvent == "hill_duel")
    }
}

// MARK: - 방송 프레임

@Suite("언덕 드라이브 1:1 방송 프레임 — 보내는 꼴 · 받는 거름")
struct V04xxHillDuelFrameTests {
    @Test("엔진 → 프레임: x = (cx·100)>>24 · a = 위 12비트 · d = score · st = duelStatus, 본문 왕복이 같다")
    func frameFromGameRoundTrips() throws {
        var game = HillGame(seed: 20_261_206, mode: .duelStandard)
        game.setControls(gas: true, brake: false)
        game.action()
        for _ in 0..<600 { game.step() }
        let frame = HillDuelFrame(game: game, seq: 9)
        #expect(frame.tick == 600 && frame.seq == 9 && frame.distance == game.score && frame.status == .running)
        #expect(frame.xCentimeters == Int((game.car.cx &* 100) >> 24))
        #expect((0..<4_096).contains(frame.angle4096))
        let decoded = try HillDuelFrame.decode(payload: frame.payload).get()
        #expect(decoded == frame)
        // ★ 기준선: 다른 걸음의 프레임은 다르다(같은 판만 비교하면 영원히 초록).
        for _ in 0..<120 { game.step() }
        #expect(HillDuelFrame(game: game, seq: 10) != frame)
    }

    @Test("받는 거름: 참거짓 · 소수 · 빠진 칸 · 모르는 판 · 범위 밖은 버리고, 덧붙은 id 는 무시한다")
    func decodeRejects() {
        let good: [String: Any] = ["v": 1, "u": 3, "t": 240, "x": 12_345, "y": -88, "a": 4_095, "d": 31, "st": 1]
        #expect((try? HillDuelFrame.decode(payload: good).get())?.status == .respawning)
        var withID = good
        withID["id"] = "realtime-added"
        #expect((try? HillDuelFrame.decode(payload: withID).get()) != nil, "운영 realtime 이 id 를 덧붙인다 — 버리면 유령이 안 뜬다")
        func rejected(_ key: String, _ value: Any?) -> HillDuelFrameRejection? {
            var p = good
            p[key] = value
            if case .failure(let r) = HillDuelFrame.decode(payload: p) { return r }
            return nil
        }
        #expect(rejected("v", 2) == .unknownVersion)
        #expect(rejected("u", true) == .malformed)
        #expect(rejected("t", 1.5) == .malformed)
        #expect(rejected("x", nil) == .malformed)
        #expect(rejected("a", 4_096) == .outOfRange)
        #expect(rejected("st", 4) == .outOfRange)
        #expect(rejected("d", 100_001) == .outOfRange)
        #expect(rejected("t", 40_001) == .outOfRange)
    }

    @Test("토픽 · 소켓 글: hill_duel:<id> 만 · 다른 토픽 글은 버린다")
    func frameWireTopic() {
        #expect(HillDuelFrameWire.isFrameTopic("hill_duel:" + hdwMatch))
        #expect(!HillDuelFrameWire.isFrameTopic("hill_duel:") && !HillDuelFrameWire.isFrameTopic("tug:" + hdwMatch))
        let topic = "hill_duel:" + hdwMatch
        let text = """
        {"topic":"realtime:\(topic)","event":"broadcast","payload":{"event":"frame","payload":{"v":1,"u":2,"t":120,"x":100,"y":200,"a":0,"d":5,"st":0}},"ref":null}
        """
        guard case .frame(let frame)? = HillDuelFrameWire.event(text: text, topic: topic, joinRef: "1") else {
            Issue.record("방송 글을 프레임으로 못 읽었다")
            return
        }
        #expect(frame.seq == 2 && frame.tick == 120)
        #expect(HillDuelFrameWire.event(text: text, topic: "hill_duel:other", joinRef: "1") == nil)
    }
}

// MARK: - 유령

private func hdgFrame(_ seq: Int, tick: Int, x: Int, st: HillGame.DuelStatus = .running, a: Int = 0, d: Int? = nil) -> HillDuelFrame {
    HillDuelFrame(seq: seq, tick: tick, xCentimeters: x, yCentimeters: 0, angle4096: a, distance: d ?? x / 100, status: st)
}

@Suite("언덕 드라이브 1:1 유령 — 250ms 늦춘 보간 · 흐림 · 건너뜀 · 넘어짐 셈")
struct V04xxHillDuelGhostTests {
    @Test("두 장 사이를 늦춰 보간한다: 머리 = 최신 걸음 + 흐른 시간 − 30걸음")
    func interpolatesWithDelay() throws {
        var ghost = HillDuelGhost()
        ghost.receive(hdgFrame(1, tick: 0, x: 0), at: 10.0)
        ghost.receive(hdgFrame(2, tick: 24, x: 240), at: 10.2)   // 200ms 뒤 한 장(24걸음 · 2.4 m)
        ghost.advance(to: 10.2)
        // 목표 = 24 − 30 = −6 → 첫 장(0) 에 묶인다.
        #expect(ghost.playhead == 0)
        ghost.advance(to: 10.3)   // 목표 = 24 + 12 − 30 = 6 → 0.1초 × 120 × 1.5(따라잡기) = 18 이지만 72걸음 안이라 밀며 따라간다
        let head = try #require(ghost.playhead)
        #expect(head > 0 && head <= 24)
        let pose = try #require(ghost.pose())
        #expect(abs(pose.x - head / 24 * 2.4) < 0.001, "x 는 두 장 사이 직선 보간이어야 한다(cm → m)")
        // ★ 기준선: 늦춤이 없다면 머리는 24(최신) 에 있다 — 늦춘 머리는 그보다 뒤다.
        #expect(head < 24)
    }

    @Test("1초 넘게 안 오면 흐림 · 다시 오면 풀린다 · 최신보다 앞으로 안 간다(외삽 없음)")
    func staleAndNoExtrapolation() {
        var ghost = HillDuelGhost()
        ghost.receive(hdgFrame(1, tick: 0, x: 0), at: 0)
        ghost.receive(hdgFrame(2, tick: 24, x: 500), at: 0.2)
        #expect(!ghost.isStale(at: 1.2))
        #expect(ghost.isStale(at: 1.21))
        for t in stride(from: 0.2, through: 5.0, by: 0.05) { ghost.advance(to: t) }
        #expect(ghost.playhead == 24, "프레임이 끊기면 마지막 자리에 선다")
        ghost.receive(hdgFrame(3, tick: 48, x: 1_000), at: 5.0)
        #expect(!ghost.isStale(at: 5.5))
    }

    @Test("늦게 온 장 · 거꾸로 걸음은 버린다 · 넘어짐(0→1)만 센다 · 상태가 바뀌는 두 장은 보간하지 않는다")
    func dropsLateFramesCountsCrashesAndSnaps() throws {
        var ghost = HillDuelGhost()
        let took = [
            ghost.receive(hdgFrame(5, tick: 100, x: 10_000), at: 0),
            ghost.receive(hdgFrame(4, tick: 76, x: 9_800), at: 0.2),                      // 낮은 번호 · 뒤 걸음은 늦은 장
            ghost.receive(hdgFrame(6, tick: 90, x: 9_000), at: 0.2),                      // 거꾸로 걸음은 버린다
            ghost.receive(hdgFrame(7, tick: 124, x: 10_400, st: .respawning), at: 0.2),
            ghost.receive(hdgFrame(8, tick: 148, x: 10_400, st: .respawning), at: 0.4),
            ghost.receive(hdgFrame(9, tick: 172, x: 10_000, st: .running), at: 0.6),
            ghost.receive(hdgFrame(10, tick: 196, x: 10_100, st: .respawning), at: 0.8),
        ]
        #expect(took == [true, false, false, true, true, true, true], "늦은 장 · 거꾸로 걸음만 버린다")
        #expect(ghost.crashCount == 2, "달림 → 넘어짐 바뀜만 센다(멈춤이 이어지는 장은 안 센다)")
        // 달림(100) → 넘어짐(124) 사이 머리 112: 보간하지 않고 앞 장(100 m)을 든다.
        var probe = HillDuelGhost()
        probe.receive(hdgFrame(1, tick: 100, x: 10_000), at: 0)
        probe.receive(hdgFrame(2, tick: 124, x: 10_400, st: .respawning), at: 0.25 - 0.0)
        probe.advance(to: 0.25 + 18.0 / 120)   // 목표 = 124 + 18 − 30 = 112
        let pose = try #require(probe.pose())
        #expect(pose.x == 100 && pose.status == .running)
        // ★ 기준선: 같은 상태의 두 장이면 같은 머리에서 보간된다(100 m 보다 앞).
        var smooth = HillDuelGhost()
        smooth.receive(hdgFrame(1, tick: 100, x: 10_000), at: 0)
        smooth.receive(hdgFrame(2, tick: 124, x: 10_400), at: 0.25)
        smooth.advance(to: 0.25 + 18.0 / 120)
        #expect((smooth.pose()?.x ?? 0) > 100)
    }

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥도 같은 자리): 상대 앱이 판 중에 죽었다 다시 켜지면 방송 번호(`u`)가 1 부터 다시 센다 — 번호만 보는
    /// 유령은 새 번호가 앞 번호를 넘을 때까지(앞 프로세스가 산 만큼) 모든 장을 버려 '연결 확인 중'에 멈춘다. 걸음이 앞선 장은 번호가 작아도 받는다.
    /// 순서 늦은 장(한 앱의 번호 · 걸음은 같이 는다)은 걸음이 뒤라 그대로 버린다.
    @Test("다시 켠 상대: 번호가 1 부터여도 걸음이 앞선 장은 받는다 — 뒤 걸음 · 같은 걸음의 낮은 번호 · 앞 프로세스의 늦은 장은 버린다")
    func takesARestartedSendersFramesOnceItsStepMovesAhead() {
        var ghost = HillDuelGhost()
        // `#expect` 안에서는 mutating 을 못 부른다 — 받기를 함수로 감싼다.
        func take(_ frame: HillDuelFrame, _ at: TimeInterval) -> Bool { ghost.receive(frame, at: at) }
        // 앞 프로세스: 60초(7,200걸음) · 번호 300 까지 보내고 죽었다.
        #expect(take(hdgFrame(299, tick: 7_176, x: 50_000), 0.0))
        #expect(take(hdgFrame(300, tick: 7_200, x: 50_200), 0.2))
        // 다시 켠 앱이 엔진을 출발부터 따라잡는 동안의 장(걸음이 뒤)은 버린다.
        #expect(!take(hdgFrame(1, tick: 2_400, x: 0), 3.0), "따라잡는 중인 뒤 걸음 장을 받았다")
        #expect(ghost.isStale(at: 3.0))
        // 걸음이 앞선 장은 번호가 작아도 받는다.
        #expect(take(hdgFrame(2, tick: 7_560, x: 300), 3.2), "다시 켠 상대의 앞선 걸음 장을 버렸다")
        #expect(take(hdgFrame(3, tick: 7_584, x: 320), 3.4))
        #expect(!ghost.isStale(at: 3.5), "유령이 '연결 확인 중'에서 풀려야 한다")
        #expect(ghost.latest?.seq == 3)
        #expect(ghost.lastSeq == 3, "번호표는 다시 켠 앱의 번호로 이어 간다")
        // 그 뒤로도 순서 늦은 장은 버린다 — 새 앱의 늦은 장(번호 · 걸음 둘 다 뒤) · 앞 프로세스의 늦은 장(번호는 커도 걸음이 뒤).
        #expect(!take(hdgFrame(2, tick: 7_560, x: 300), 3.5))
        #expect(!take(hdgFrame(301, tick: 7_224, x: 50_400), 3.6), "앞 프로세스의 늦게 온 장을 받았다")
        // ★ 기준선: 같은 걸음에 번호만 작은 장은 여전히 버린다(받는 것은 걸음이 앞설 때뿐).
        #expect(!take(hdgFrame(1, tick: 7_584, x: 320), 3.7))
        #expect(take(hdgFrame(4, tick: 7_584, x: 320), 3.8), "끝난 엔진(걸음 멈춤)의 다음 번호 장은 받는다")
    }

    @Test("크게 어긋나면(72걸음 넘게) 그 자리로 건너뛰고, 조금 뒤면 1.5배로 따라잡는다")
    func catchUpAndJump() throws {
        var ghost = HillDuelGhost()
        ghost.receive(hdgFrame(1, tick: 0, x: 0), at: 0)
        ghost.receive(hdgFrame(2, tick: 600, x: 60_000), at: 0.1)
        ghost.advance(to: 0.1)
        #expect(ghost.playhead == 570, "첫 부름은 목표(600 − 30)에 선다")
        ghost.receive(hdgFrame(3, tick: 1_000, x: 100_000), at: 0.2)
        ghost.advance(to: 0.2)
        #expect(ghost.playhead == 970, "400걸음 어긋남 → 건너뜀")
        ghost.receive(hdgFrame(4, tick: 1_010, x: 101_000), at: 0.3)
        ghost.advance(to: 0.3)   // 목표 980 · 머리 970 + 12×1.5 = 988 → 최신 1,010 안
        let head = try #require(ghost.playhead)
        #expect(abs(head - 988) < 0.001, "3걸음 넘게 뒤면 1.5배")
    }
}
