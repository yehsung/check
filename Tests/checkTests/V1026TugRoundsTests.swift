import Foundation
import Testing
@testable import CheckCore

// 아잉 줄다리기 세 판 두 판(대표 #d_6SQBVdnxN5ur "한 판 20초 그대로, 세 판 중 두 판 이기기" ·
// #d_kH9fVK4xqz7l "비긴 판도 한 판으로 치고, 세 판 끝나 같으면 비김") — 규칙 표 · 와이어(프로토콜 2) · 판 넘김 · 보고 · 방송 · 연습판.
// 규칙 표 `Fixtures/tug/rounds.tsv` 는 기준 `tug/fixtures/gen_judge.py` 가 만들고 서버 `tug__rounds_judge` 도 같은 줄을 잰다.

private let trFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tug")
private let trMe = "00000000-0000-4000-8000-000000000001"
private let trPeer = "00000000-0000-4000-8000-000000000002"

private func trDecode<T: Decodable>(_ type: T.Type, json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

private struct TRError: Error {}

@MainActor
private final class TRHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: trMe)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw TRError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum TRRetention { static var hosts: [TRHost] = [] }

@MainActor
private func trMake(_ label: String, replies: @escaping @Sendable (String, String, Int) -> String?) -> (TugStore, String) {
    let host = "tugr-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, body, index in
        replies(rpc, body, index).map { GomokuStubProtocol.Reply(status: 200, body: $0) }
    }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = TRHost(service: service)
    TRRetention.hosts.append(owner)
    let store = TugStore()
    store.attach(host: owner)
    store.loopStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.makeFrameChannel = { nil }
    return (store, host)
}

/// 서버 `tug__state`(프로토콜 2) 모양 한 장. round_results 는 보는 사람 쪽(me · op · draw).
private func trState(status: String = "active", nowMs: Double, startMs: Double?, meSeq: Int, round: Int, results: [String] = [],
                     meHits: [Int?] = [], opHits: [Int?] = [], result: String? = nil, winner: String? = nil,
                     reason: String? = nil, finalPos: Int? = nil) -> String {
    func arr(_ a: [Int?]) -> String { "[" + a.map { $0.map(String.init) ?? "null" }.joined(separator: ",") + "]" }
    func zeros(_ n: Int) -> String { "[" + Array(repeating: "0", count: n).joined(separator: ",") + "]" }
    let start = startMs.map { String(format: "%.0f", $0) } ?? "null"
    let final = finalPos.map { "{\"pos\": \($0), \"decided_beat\": 4}" } ?? "null"
    let res = "[" + results.map { "\"\($0)\"" }.joined(separator: ",") + "]"
    let reasons = "[" + results.map { _ in "\"pull\"" }.joined(separator: ",") + "]"
    let beats = "[" + results.map { _ in "4" }.joined(separator: ",") + "]"
    let pos = "[" + results.map { $0 == "me" ? "15" : ($0 == "op" ? "-15" : "0") }.joined(separator: ",") + "]"
    return """
    {"status": "ok", "state": {"match_id": "aaaaaaaa-0000-4000-8000-0000000000bb", "status": "\(status)", "stake": 5,
      "server_now_ms": \(String(format: "%.0f", nowMs)), "start_at_ms": \(start), "beats": 41, "line": 15, "duration_ms": 20000,
      "report_ms": 1000, "countdown_ms": 3000, "rounds": 3, "round_no": \(round), "round_break_ms": 4000,
      "round_results": \(res), "round_reasons": \(reasons), "round_beats": \(beats), "round_pos": \(pos),
      "me": {"id": "\(trMe)", "display_name": "시험사용자1", "ready": true, "seq": \(meSeq), "hits": \(arr(meHits)), "extras": \(zeros(meHits.count))},
      "opponent": {"id": "\(trPeer)", "display_name": "시험사용자2", "ready": true, "seq": 1, "hits": \(arr(opHits)), "extras": \(zeros(opHits.count))},
      "result": \(result.map { "\"\($0)\"" } ?? "null"), "winner": \(winner.map { "\"\($0)\"" } ?? "null"),
      "end_reason": \(reason.map { "\"\($0)\"" } ?? "null"), "final": \(final), "my_device": null,
      "frames": {"on": true, "topic": "tug:aaaaaaaa-0000-4000-8000-0000000000bb"}, "ruby_balance": 20}}
    """
}

@MainActor
private func trWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
@Suite("아잉 줄다리기 세 판 두 판 — 규칙 표 · 와이어 · 판 넘김 · 보고 · 방송 · 연습판")
struct V1026TugRoundsTests {
    @Test("규칙 표: 기준 · 서버와 같은 40 줄(먼저 두 판 · 세 판 뒤 판 수가 같으면 비김)")
    func roundsTable() throws {
        let text = try String(contentsOf: trFolder.appendingPathComponent("rounds.tsv"), encoding: .utf8)
        var rows = 0
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            try #require(cols.count == 3)
            let results: [TugRules.Result] = cols[0] == "-" ? [] : cols[0].map {
                $0 == "c" ? .challengerWin : ($0 == "o" ? .opponentWin : .draw)
            }
            #expect(TugRules.roundsResult(results).rawValue == cols[1], "\(cols[0])")
            rows += 1
        }
        #expect(rows == 40)
        #expect(TugRules.rounds == 3 && TugRules.roundBreakMs == 4_000 && TugWire.protocolVersion == 2)
        #expect(TugRules.roundsResult([.draw, .draw, .challengerWin]) == .challengerWin, "비김 둘 뒤 한 판 = 승")
        #expect(TugRules.roundsResult([.challengerWin, .opponentWin, .draw]) == .draw, "1승 1패 1무 = 비김")
    }

    @Test("와이어: 판 칸 · 사유 rounds · 보고 몸의 p_round · 방송의 판 번호")
    func wire() throws {
        let state = try #require(try trDecode(TugActionResponse.self,
                                               json: trState(nowMs: 1, startMs: 0, meSeq: 3, round: 2, results: ["op"])).state)
        #expect(state.rounds == 3 && state.currentRound == 2 && state.roundBreakMs == 4000 && state.roundOutcomes == [.loss])
        #expect(state.roundPos == [-15] && state.roundReasons == ["pull"] && state.roundBeats == [4])
        let old = try #require(try trDecode(TugStatePayload.self, json: #"{"match_id": "m", "status": "active"}"#))
        #expect(old.currentRound == 1 && old.roundOutcomes.isEmpty, "판 칸이 없는 응답은 한 판")
        let done = try #require(try trDecode(TugActionResponse.self,
                                              json: trState(status: "finished", nowMs: 1, startMs: 0, meSeq: 3, round: 2,
                                                            results: ["me", "me"], result: "challenger_win", winner: trMe,
                                                            reason: "rounds", finalPos: 15)).state)
        #expect(done.endReason == .rounds)

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = TugReportRequest(pMatchId: "m", pSeq: 2, pHits: [0, nil], pExtras: [0, 0], pRound: 3)
        let object = try #require(try JSONSerialization.jsonObject(with: encoder.encode(body)) as? [String: Any])
        #expect(Set(object.keys) == ["p_protocol", "p_match_id", "p_seq", "p_hits", "p_extras", "p_round"])
        #expect(object["p_round"] as? Int == 3 && object["p_protocol"] as? Int == 2)

        let frame = TugFrame(sender: trPeer, seq: 4, hits: [0, nil], extras: [0, 1], round: 2)
        #expect(try TugFrame.decode(payload: frame.payload).get() == frame)
        var legacy = frame.payload
        legacy.removeValue(forKey: "r")
        #expect(try TugFrame.decode(payload: legacy).get().round == 1, "판 번호 없는 방송 = 1")
        legacy["r"] = 0
        #expect(TugFrame.decode(payload: legacy) == .failure(.malformed))
        legacy["r"] = true
        #expect(TugFrame.decode(payload: legacy) == .failure(.malformed))

        #expect(TugNoticeText.reasonText(.rounds, won: nil).contains("비겼어요"))
        #expect(TugNoticeText.reasonText(.rounds, won: true) != TugNoticeText.reasonText(.rounds, won: false))
        #expect(TugNoticeText.roundScore(my: 1, opponent: 0) == "1 : 0" && TugNoticeText.roundLabel(2) == "2판째")
    }

    @Test("판 넘김: 다음 판 상태가 오면 장부 · 시작 · 보고 셈을 새로 · 쉼 화면 · 앞 판 늦은 응답과 방송은 버린다")
    func nextRound() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = t0.timeIntervalSince1970 * 1000
        let (store, host) = trMake("next") { rpc, _, _ in
            rpc == "tug_report" ? trState(nowMs: nowMs + 30_000, startMs: nowMs + 28_000, meSeq: 6, round: 2, results: ["me"],
                                          meHits: [0, 0, 0]) : nil
        }
        var up: TimeInterval = 100
        store.clock = { t0.addingTimeInterval(up - 100) }
        store.uptime = { up }
        store.isWindowVisible = true
        // 판 1: 이미 시작했다(서버 시각 t0 − 3초 → 단조 97).
        store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(nowMs: nowMs, startMs: nowMs - 3000, meSeq: 2, round: 1,
                                                                  opHits: [nil, nil])).state))
        #expect(store.startUptime == 97 && store.match?.roundNo == 1 && store.match?.rounds == 3)
        for k in 0..<5 {
            up = 97 + Double(TugRules.beatTimes[k]) / 1000
            #expect(store.press())
        }
        store.applyFrame(TugFrame(sender: trPeer, seq: 2, hits: [nil, nil, nil], extras: [0, 0, 0], round: 1))
        #expect(store.match?.opponentHits.count == 3)
        // 판 1 이 끝나고 판 2 가 4초 뒤 시작(서버 t0 + 10초 → 단조 110 · 지금 106).
        up = 106
        store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(nowMs: nowMs + 6000, startMs: nowMs + 10_000, meSeq: 4, round: 2,
                                                                  results: ["me"])).state))
        #expect(store.match?.roundNo == 2 && store.match?.roundResults == [.win] && store.match?.myRoundWins == 1)
        #expect(store.startUptime == 110 && store.pressLog == TugPressLog() && store.lastReportedBeats == -1 && store.lastFrameBeats == -1)
        #expect(store.match?.opponentHits.isEmpty == true, "앞 판의 방송 박자를 다음 판에 이어 붙이지 않는다")
        var shot = store.snapshot(at: up)
        #expect(shot.screen == .countdown && shot.isRoundBreak && shot.lastRoundOutcome == .win && shot.roundNo == 2)
        #expect(shot.myRoundWins == 1 && shot.opponentRoundWins == 0 && shot.rounds == 3)
        #expect(!store.press(), "쉼 동안 누름은 받지 않는다")
        // 앞 판의 늦은 응답 · 방송은 버린다.
        #expect(store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                            json: trState(nowMs: nowMs + 6100, startMs: nowMs - 3000, meSeq: 4,
                                                                          round: 1, meHits: [0, 0, 0, 0, 0])).state)) == .ignored)
        #expect(store.match?.roundNo == 2 && store.startUptime == 110)
        store.applyFrame(TugFrame(sender: trPeer, seq: 3, hits: [0, 0, 0, 0], extras: [0, 0, 0, 0], round: 1))
        #expect(store.match?.opponentHits.isEmpty == true, "앞 판 방송은 버린다")
        store.applyFrame(TugFrame(sender: trPeer, seq: 3, hits: [10], extras: [0], round: 2))
        #expect(store.match?.opponentHits == [10])
        // 판 2: 박자 셋을 누르고 보고하면 p_round = 2.
        for k in 0..<3 {
            up = 110 + Double(TugRules.beatTimes[k]) / 1000
            #expect(store.press())
        }
        up = 110 + 1.8
        store.tick()
        try await trWait("판 2 보고") { GomokuStubProtocol.count(host: host, rpc: "tug_report") == 1 && !store.reportInFlight }
        // 기다림이 끝나도 보고가 없으면(바쁜 맥에서 3초 넘김) 여기서 이 시험만 실패로 멈춘다 — `[0]` 으로 읽으면 시험 프로세스가 통째로 죽어
        // 뒤 스위트(산타 등)가 결과 없이 끝난다(12-22 전체 시험 c-full1 실측 · 입력 연결 다시 검토).
        let body = try #require(GomokuStubProtocol.calls(host: host, rpc: "tug_report").first, "판 2 보고가 안 나갔다").json
        #expect(body["p_round"] as? Int == 2 && body["p_hits"] as? [Int] == [0, 0, 0] && body["p_seq"] as? Int == 5)
        shot = store.snapshot(at: up)
        #expect(shot.screen == .playing && !shot.isRoundBreak && shot.lastRoundOutcome == nil)
    }

    @Test("앞 판 보고의 응답이 판이 넘어간 뒤 와도 다음 판 보고 셈을 올리지 않는다")
    func lateReportResponse() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = t0.timeIntervalSince1970 * 1000
        let gate = TRGate()
        let (store, host) = trMake("late") { rpc, _, _ in
            guard rpc == "tug_report" else { return nil }
            gate.wait()
            return trState(nowMs: nowMs + 1000, startMs: nowMs - 3000, meSeq: 3, round: 1, meHits: [0, 0, 0, 0, 0])
        }
        var up: TimeInterval = 100
        store.clock = { t0.addingTimeInterval(up - 100) }
        store.uptime = { up }
        store.isWindowVisible = true
        store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(nowMs: nowMs, startMs: nowMs - 3000, meSeq: 2, round: 1)).state))
        for k in 0..<5 {
            up = 97 + Double(TugRules.beatTimes[k]) / 1000
            #expect(store.press())
        }
        up = 97 + 3.2
        store.tick()
        try await trWait("판 1 보고 보냄") { GomokuStubProtocol.count(host: host, rpc: "tug_report") == 1 }
        // 보고가 서버에 가 있는 동안 판 2 상태가 먼저 닿았다.
        store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(nowMs: nowMs + 2000, startMs: nowMs + 6000, meSeq: 3, round: 2,
                                                                  results: ["me"])).state))
        #expect(store.lastReportedBeats == -1)
        gate.open()
        try await trWait("판 1 보고 응답") { !store.reportInFlight }
        #expect(store.lastReportedBeats == -1 && store.match?.roundNo == 2, "앞 판 응답은 판 2 의 셈 · 상태를 건드리지 않는다")
    }

    @Test("끝: 세 판 승부의 결과 · 루비(이기면 +판돈 · 비기면 0) · 미션 꼬리 한 번")
    func finished() throws {
        let (store, _) = trMake("finish") { _, _, _ in nil }
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        store.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(nowMs: 1, startMs: 0, meSeq: 2, round: 3, results: ["me", "op"])).state))
        let draw = try #require(try trDecode(TugActionResponse.self,
                                              json: trState(status: "finished", nowMs: 2, startMs: 0, meSeq: 4, round: 3,
                                                            results: ["me", "op", "draw"], result: "draw", reason: "rounds",
                                                            finalPos: 0)).state)
        store.applyState(draw)
        #expect(store.match?.outcome == .draw && store.match?.rubyDelta == 0 && store.match?.endReason == .rounds && finished == 1)
        #expect(store.match?.roundResults == [.win, .loss, .draw] && store.snapshot(at: store.uptime()).screen == .finished)

        let (other, _) = trMake("finish-win") { _, _, _ in nil }
        other.applyState(try #require(try trDecode(TugActionResponse.self,
                                                    json: trState(status: "finished", nowMs: 2, startMs: 0, meSeq: 4, round: 2,
                                                                  results: ["me", "me"], result: "challenger_win", winner: trMe,
                                                                  reason: "rounds", finalPos: 15)).state))
        #expect(other.match?.outcome == .win && other.match?.rubyDelta == 5 && other.match?.myRoundWins == 2)
    }

    @Test("연습판도 세 판: 두 판을 먼저 이기면 끝(사유 rounds) · 판 사이 4초 쉼 · 안 누르면 두 판 내리 진다")
    func practice() {
        let (store, _) = trMake("practice") { _, _, _ in nil }
        var up: TimeInterval = 10
        store.uptime = { up }
        store.practiceSeed = { 7 }
        store.practiceLevel = .easy
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        store.startPractice()
        #expect(store.match?.rounds == 3 && store.match?.roundNo == 1)
        var roundsPlayed = 0
        while store.match?.isFinished == false, roundsPlayed < 3 {
            let round = store.match?.roundNo ?? 0
            let start = store.startUptime ?? 0
            for k in 0..<TugRules.beats {
                up = start + Double(TugRules.beatTimes[k]) / 1000
                _ = store.press()
                up += 0.3
                store.tick()
                if store.match?.isFinished == true || store.match?.roundNo != round { break }
            }
            roundsPlayed += 1
            if store.match?.isFinished == false {
                #expect(store.startUptime == up + Double(TugRules.roundBreakMs) / 1000, "다음 판은 4초 쉼 뒤")
                #expect(store.snapshot(at: up).isRoundBreak && store.snapshot(at: up).lastRoundOutcome == .win)
                #expect(store.pressLog == TugPressLog() && store.practicePresses != TugBot.presses(level: .easy, seed: 7),
                        "장부를 비우고 컴퓨터 누름은 판마다 새로")
            }
        }
        #expect(roundsPlayed == 2 && store.match?.outcome == .win && store.match?.endReason == .rounds)
        #expect(store.match?.roundResults == [.win, .win] && finished == 0, "연습판은 미션 · 전적이 없다")

        store.practiceLevel = .hard
        store.startPractice()
        up += 3 + 21
        store.tick()
        #expect(store.match?.isFinished == false && store.match?.roundResults == [.loss] && store.match?.roundNo == 2)
        up += 4 + 21
        store.tick()
        #expect(store.match?.outcome == .loss && store.match?.roundResults == [.loss, .loss], "안 누르면 두 판 내리 진다")
    }
}

/// 스텁 응답을 시험이 열 때까지 붙잡는 문(다른 스레드에서 기다린다).
private final class TRGate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    func wait() { _ = semaphore.wait(timeout: .now() + 5) }
    func open() { semaphore.signal() }
}
