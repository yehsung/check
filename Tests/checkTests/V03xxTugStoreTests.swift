import Foundation
import Testing
@testable import CheckCore

// 아잉 줄다리기 와이어 · 스토어 시험. 서버 응답 `Fixtures/tug-rpc/*.json` 은 서버 초안을 하네스에 올려 **실제로 받은 원문**이다
// (tug/server/tests/t_90_fixtures.sql — 사람 번호 · 별명은 tug/fixtures/export.sh 가 지어낸 값으로 바꿨다).
// 판 흐름 시험은 시각을 손으로 정한 state 를 쓴다(벽시계 · 단조 시계를 둘 다 시험이 쥔다).

private let tsFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tug-rpc")
private let tsMe = "00000000-0000-4000-8000-000000000001"
private let tsPeer = "00000000-0000-4000-8000-000000000002"

private func tsText(_ name: String) throws -> String {
    try String(contentsOf: tsFolder.appendingPathComponent("\(name).json"), encoding: .utf8)
}

private func tsDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(try tsText(name).utf8))
}

private func tsDecode<T: Decodable>(_ type: T.Type, json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

private struct TSError: Error {}

@MainActor
private final class TSHost: GomokuStoreHost {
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
        guard let session else { throw TSError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum TSRetention { static var hosts: [TSHost] = [] }

/// 스텁 서버 + 스토어. `replies(rpc, 본문, 몇 번째)` 가 nil 이면 `[]`(200).
@MainActor
private func tsMake(_ label: String, userID: String = tsMe,
                    replies: @escaping @Sendable (String, String, Int) -> String?) -> (TugStore, String) {
    let host = "tug-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, body, index in
        replies(rpc, body, index).map { GomokuStubProtocol.Reply(status: 200, body: $0) }
    }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = TSHost(service: service, userID: userID)
    TSRetention.hosts.append(owner)
    let store = TugStore()
    store.attach(host: owner)
    store.loopStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.makeFrameChannel = { nil }
    return (store, host)
}

/// 손으로 쓴 state 한 장(서버 `tug__state` 모양). 시각은 서버 ms.
private func tsState(status: String = "active", nowMs: Double, startMs: Double? = nil, meReady: Bool = true, opReady: Bool = true,
                     meSeq: Int = 1, meHits: [Int?] = [], opHits: [Int?] = [], result: String? = nil, winner: String? = nil,
                     reason: String? = nil, finalPos: Int? = nil) -> String {
    func arr(_ a: [Int?]) -> String { "[" + a.map { $0.map(String.init) ?? "null" }.joined(separator: ",") + "]" }
    func zeros(_ n: Int) -> String { "[" + Array(repeating: "0", count: n).joined(separator: ",") + "]" }
    let start = startMs.map { String(format: "%.0f", $0) } ?? "null"
    let final = finalPos.map { "{\"pos\": \($0), \"decided_beat\": 7}" } ?? "null"
    return """
    {"status": "ok", "state": {"match_id": "aaaaaaaa-0000-4000-8000-0000000000aa", "status": "\(status)", "stake": 3,
      "server_now_ms": \(String(format: "%.0f", nowMs)), "start_at_ms": \(start), "beats": 41, "line": 15, "duration_ms": 20000,
      "report_ms": 1000, "countdown_ms": 3000,
      "me": {"id": "\(tsMe)", "display_name": "시험사용자1", "ready": \(meReady), "seq": \(meSeq), "hits": \(arr(meHits)), "extras": \(zeros(meHits.count))},
      "opponent": {"id": "\(tsPeer)", "display_name": "시험사용자2", "ready": \(opReady), "seq": 1, "hits": \(arr(opHits)), "extras": \(zeros(opHits.count))},
      "result": \(result.map { "\"\($0)\"" } ?? "null"), "winner": \(winner.map { "\"\($0)\"" } ?? "null"),
      "end_reason": \(reason.map { "\"\($0)\"" } ?? "null"), "final": \(final), "my_device": null,
      "frames": {"on": true, "topic": "tug:aaaaaaaa-0000-4000-8000-0000000000aa"}, "ruby_balance": 27}}
    """
}

@MainActor
private func tsWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try await Task.sleep(for: .milliseconds(10))
    }
}

@Suite("아잉 줄다리기 와이어 — 서버 원문을 앱 디코더로")
struct V03xxTugWireTests {
    @Test("로비: 받은 신청 · 판돈 목록 · 규칙 값 · 사람 · 전적이 값까지 읽힌다")
    func lobbyDecodes() throws {
        let lobby = try tsDecode(TugLobbyResponse.self, "lobby")
        #expect(lobby.status == .ok && lobby.stakes == [3, 5, 10] && lobby.rulesMatchApp)
        let invite = try #require(lobby.me?.incoming?.first)
        #expect(invite.from?.id == tsMe && invite.from?.displayName == "시험사용자1" && invite.stake == 3 && invite.expiresAtMs != nil)
        #expect(lobby.me?.wins != nil && lobby.me?.rubyBalance == 27)
        #expect((lobby.users ?? []).count >= 3 && lobby.users?.allSatisfy { $0.capable == true } == true)
        let light = try tsDecode(TugLobbyResponse.self, "lobby_light")
        #expect(light.users == [] && light.me?.wins == nil && light.me?.outgoing?.to?.id == tsPeer)
    }

    @Test("보고 응답: 판 중 배열(null 포함) · 끝난 판 결과 · 내 시점 줄 자리")
    func reportDecodes() throws {
        let playing = try tsDecode(TugActionResponse.self, "report_playing")
        let state = try #require(playing.state)
        #expect(playing.status == .ok && state.isActive && state.startAtMs != nil && state.frames?.activeTopic == "tug:" + state.matchId,
                "진행 중 판은 방송을 켠다(토픽은 서버가 조립)")
        #expect(state.me?.hits == [0, 20, -30, 55] && state.opponent?.hits == [40, nil, -90, 150, 10])
        #expect(state.opponent?.extras == [0, 0, 1, 0, 0])
        let finished = try #require(try tsDecode(TugActionResponse.self, "report_finished").state)
        #expect(finished.isFinished && finished.result == "challenger_win" && finished.winner == tsMe && finished.endReason == .pull)
        #expect(finished.final?.pos == 16 && finished.final?.decidedBeat == 7)
        let loser = try #require(try tsDecode(TugActionResponse.self, "state_finished_loser").state)
        #expect(loser.final?.pos == -16, "상대 시점은 부호가 반대")
        let invalid = try tsDecode(TugActionResponse.self, "challenge_invalid")
        #expect(invalid.status == .invalid && invalid.stakes == [3, 5, 10])
        let ranking = try tsDecode(TugRankingResponse.self, "ranking")
        #expect(ranking.status == .ok && ranking.rows?.first?.rank == 1 && ranking.me?.wins != nil)
        #expect(ranking.rows?.allSatisfy { $0.points == $0.wins - $0.losses } == true)
    }

    @Test("보고 요청 몸: 칸 이름 · 배열 안 null 을 그대로 싣는다")
    func reportRequestKeepsNulls() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = TugReportRequest(pMatchId: "m", pSeq: 2, pHits: [0, nil, 30], pExtras: [0, 0, 1])
        let object = try #require(try JSONSerialization.jsonObject(with: encoder.encode(body)) as? [String: Any])
        #expect(Set(object.keys) == ["p_protocol", "p_match_id", "p_seq", "p_hits", "p_extras", "p_round"])
        let hits = try #require(object["p_hits"] as? [Any])
        #expect(hits.count == 3 && hits[1] is NSNull)
        let ranking = try #require(try JSONSerialization.jsonObject(with: encoder.encode(TugRankingRequest())) as? [String: Any])
        #expect(Set(ranking.keys) == ["p_protocol"], "범위 · 그룹은 값이 있을 때만")
    }

    @Test("상태값 글자: 모르는 값은 unknown · 정지는 suspended")
    func statusVocabulary() throws {
        #expect(try tsDecode(TugActionResponse.self, json: #"{"status":"suspended"}"#).status == .suspended)
        #expect(try tsDecode(TugActionResponse.self, json: #"{"status":"brand_new"}"#).status == .unknown)
        #expect(TugNoticeText.status(.suspended)?.contains("정지") == true)
    }
}

@MainActor
@Suite("아잉 줄다리기 스토어 — 창 밖 표면 · 판 흐름 · 연습판")
struct V03xxTugStoreTests {
    @Test("받은 신청: 로비가 알리고(한 번) · 차단 · 만료는 목록에서 걷는다")
    func invitesSurface() async throws {
        let lobby = try tsText("lobby")
        let (store, _) = tsMake("invites", userID: tsPeer) { rpc, _, _ in rpc == "tug_lobby" ? lobby : nil }
        var arrived: [String] = []
        store.onInviteArrived = { arrived.append($0.matchId) }
        await store.refreshLobby()
        #expect(store.hasIncomingInvite && store.visibleInvites.count == 1 && arrived.count == 1)
        await store.refreshLobby()
        #expect(arrived.count == 1, "같은 신청은 한 번만 알린다")
        store.hiddenPeerIDs = [tsMe]
        #expect(!store.hasIncomingInvite, "차단한 사람의 신청은 안 보인다")
        store.hiddenPeerIDs = []
        let now = store.clock()
        store.clock = { now.addingTimeInterval(61) }
        store.pruneExpiredInvites()
        #expect(!store.hasIncomingInvite, "1분이 지나면 걷힌다")
    }

    @Test("판 흐름: 창이 보이면 준비 보고 → 시작 굳힘 → 닫힌 박자 보고(앞부분 그대로) → 화면 줄 자리")
    func reportFlow() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = t0.timeIntervalSince1970 * 1000
        let (store, host) = tsMake("flow") { rpc, _, index in
            guard rpc == "tug_report" else { return nil }
            if index == 0 { return tsState(nowMs: nowMs, startMs: nowMs + 3000, meSeq: 1) }
            return tsState(nowMs: nowMs + 5300, startMs: nowMs + 3000, meSeq: 2, meHits: [0, 0, 0, 0], opHits: [nil, nil, nil, nil, nil])
        }
        var up: TimeInterval = 100
        store.clock = { t0 }
        store.uptime = { up }
        let pending = try tsDecode(TugActionResponse.self, json: tsState(nowMs: nowMs, meReady: false, opReady: false, meSeq: 0))
        var started = 0
        store.onMatchStarted = { _ in started += 1 }
        store.applyState(try #require(pending.state))
        #expect(started == 1 && store.screen == .waiting)
        store.tick()
        #expect(GomokuStubProtocol.count(host: host, rpc: "tug_report") == 0, "창이 안 보이면 준비하지 않는다")
        store.isWindowVisible = true
        store.tick()
        try await tsWait("준비 보고") { GomokuStubProtocol.count(host: host, rpc: "tug_report") == 1 && !store.reportInFlight }
        let ready = GomokuStubProtocol.calls(host: host, rpc: "tug_report")[0].json
        #expect((ready["p_hits"] as? [Any])?.isEmpty == true && ready["p_seq"] as? Int == 1)
        #expect(store.startUptime == 103 && store.screen == .countdown)
        // 박자 0 ~ 3 정각에 누른다 → 2.3초에 닫힌 박자 넷을 보고.
        for k in 0..<4 {
            up = 103 + Double(TugRules.beatTimes[k]) / 1000
            #expect(store.press())
        }
        up = 103 + 2.3
        store.tick()
        try await tsWait("박자 보고") { GomokuStubProtocol.count(host: host, rpc: "tug_report") == 2 && !store.reportInFlight }
        let report = GomokuStubProtocol.calls(host: host, rpc: "tug_report")[1].json
        #expect(report["p_hits"] as? [Int] == [0, 0, 0, 0] && report["p_extras"] as? [Int] == [0, 0, 0, 0] && report["p_seq"] as? Int == 2)
        let shot = store.snapshot(at: up)
        #expect(shot.screen == .playing && shot.myPower == 12 && shot.opponentPower == 0 && shot.position == 12)
        #expect(shot.lastGrade == .great && shot.remainingSeconds == 18)
    }

    @Test("앱을 다시 켜도 앞부분이 어긋나지 않는다 — 서버가 가진 박자 위에 붙여 보고한다")
    func resumeKeepsServerPrefix() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = t0.timeIntervalSince1970 * 1000
        let (store, host) = tsMake("resume") { rpc, _, _ in
            rpc == "tug_report" ? tsState(nowMs: nowMs, startMs: nowMs - 3000, meSeq: 4, meHits: [10, nil, 30]) : nil
        }
        var up: TimeInterval = 50
        store.clock = { t0 }
        store.uptime = { up }
        store.applyState(try #require(try tsDecode(TugActionResponse.self,
                                                   json: tsState(nowMs: nowMs, startMs: nowMs - 2000, meSeq: 3, meHits: [10, nil, 30])).state))
        up += 1.3   // 시작 뒤 3.3초 — 박자 0 ~ 5 가 닫혔다(경계 3250)
        _ = store.press()
        store.tick()
        try await tsWait("붙인 보고") { GomokuStubProtocol.count(host: host, rpc: "tug_report") == 1 && !store.reportInFlight }
        // 기다림이 끝나도(바쁜 맥) 빈 목록을 [0] 으로 읽어 시험 프로세스 전체가 죽지 않게 — 그 시험만 빨강.
        let body = try #require(GomokuStubProtocol.calls(host: host, rpc: "tug_report").first).json
        let hits = try #require(body["p_hits"] as? [Any])
        #expect(hits.count == 6 && hits[0] as? Int == 10 && hits[1] is NSNull && hits[2] as? Int == 30, "앞 세 박자는 서버 값 그대로")
        #expect(body["p_seq"] as? Int == 4)
    }

    @Test("방송: 상대가 보낸 더 긴 앞부분만 받는다(남 · 어긋난 앞부분 · 끝난 판은 버림)")
    func framesApply() throws {
        let (store, _) = tsMake("frames") { _, _, _ in nil }
        store.applyState(try #require(try tsDecode(TugActionResponse.self,
                                                   json: tsState(nowMs: 1, startMs: 0, opHits: [0, 10])).state))
        store.applyFrame(TugFrame(sender: "someone-else", seq: 1, hits: [0, 10, 20], extras: [0, 0, 0]))
        #expect(store.match?.opponentHits == [0, 10])
        store.applyFrame(TugFrame(sender: tsPeer, seq: 1, hits: [5, 10, 20], extras: [0, 0, 0]))
        #expect(store.match?.opponentHits == [0, 10], "앞부분이 다르면 버린다")
        store.applyFrame(TugFrame(sender: tsPeer.uppercased(), seq: 2, hits: [0, 10, nil], extras: [0, 0, 0]))
        #expect(store.match?.opponentHits == [0, 10, nil])
        // 보고 응답이 짧아도(방송이 앞섰다) 되감지 않는다.
        store.applyState(try #require(try tsDecode(TugActionResponse.self,
                                                   json: tsState(nowMs: 2, startMs: 0, meSeq: 2, opHits: [0, 10])).state))
        #expect(store.match?.opponentHits == [0, 10, nil])
    }

    @Test("끝난 판: 결과 · 루비 · 미션 꼬리 한 번 · 로비로 접으면 늦은 응답이 끌고 가지 않는다")
    func finishedMatch() throws {
        let (store, _) = tsMake("finish") { _, _, _ in nil }
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        store.applyState(try #require(try tsDecode(TugActionResponse.self, json: tsState(nowMs: 1, startMs: 0)).state))
        let done = try tsDecode(TugActionResponse.self,
                                json: tsState(status: "finished", nowMs: 2, startMs: 0, meSeq: 3, result: "challenger_win",
                                              winner: tsMe, reason: "pull", finalPos: 16))
        store.applyState(try #require(done.state))
        store.applyState(try #require(done.state))
        #expect(finished == 1 && store.match?.outcome == .win && store.match?.rubyDelta == 3 && store.match?.endReason == .pull)
        let shot = store.snapshot(at: store.uptime())
        #expect(shot.screen == .finished && shot.position == 15, "줄 자리는 선까지만")
        store.backToLobby()
        #expect(store.match == nil)
        #expect(store.applyState(try #require(done.state)) == .ignored, "접은 판은 다시 안 뜬다")
    }

    @Test("연습판: 정각에 누르면 쉬운 컴퓨터를 끌어온다 · 안 누르면 끌려간다 · 기권")
    func practice() {
        let (store, _) = tsMake("practice") { _, _, _ in nil }
        var up: TimeInterval = 10
        store.uptime = { up }
        store.practiceSeed = { 7 }
        store.practiceLevel = .easy
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        store.startPractice()
        #expect(store.match?.isPractice == true && store.screen == .countdown && !store.press())
        for k in 0..<TugRules.beats {
            up = 13 + Double(TugRules.beatTimes[k]) / 1000
            _ = store.press()
            up += 0.3
            store.tick()
            if store.match?.isFinished == true || store.match?.roundNo != 1 { break }
        }
        // 세 판 두 판(12-11) — 첫 판을 끌어오면 다음 판으로 넘어간다(끝까지는 V1026TugRoundsTests 가 잰다).
        #expect(store.match?.roundResults == [.win] && store.match?.roundPos.first ?? 0 >= TugRules.line && finished == 0,
                "연습판은 미션 · 전적이 없다")
        store.practiceLevel = .hard
        store.startPractice()
        up += 3 + 21
        store.tick()
        #expect(store.match?.roundResults == [.loss], "안 누르면 진다")
        store.startPractice()
        Task { await store.resign() }
    }

    @Test("확성기 미룸: 카운트다운 · 판 중만(연습판 포함)")
    func megaphoneDeferral() throws {
        let (store, _) = tsMake("mega") { _, _, _ in nil }
        var up: TimeInterval = 0
        store.uptime = { up }
        #expect(!store.defersMegaphoneBanner)
        store.startPractice()
        #expect(store.defersMegaphoneBanner, "카운트다운")
        up = 5
        #expect(store.defersMegaphoneBanner, "판 중")
        store.backToLobby()
        #expect(!store.defersMegaphoneBanner)
    }
}
