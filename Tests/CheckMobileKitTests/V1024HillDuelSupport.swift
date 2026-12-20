import Foundation
import Testing
@testable import CheckCore
@testable import CheckMobileKit

// 아잉 언덕 드라이브 1:1 — 폰 시험 공용(견본 JSON · 시험 호스트 · 시계 · 방송 엿보개).
// 서버 응답은 계약(CONTRACT-hill-duel.md §4 · §5)과 서버 초안 `hill_duel__state` 의 칸 이름 그대로 **손으로 쓴 견본**이다(맥 0e7a0174 의
// `hdwStateJSON` · `hdwLobbyJSON` 과 같은 모양 — 시험 DB 는 쓰지 않는다). 사람 번호는 지어낸 값(00000000-0000-4000-8000-…)이다.

let hdpMe = "00000000-0000-4000-8000-000000000001"
let hdpPeer = "00000000-0000-4000-8000-000000000002"
let hdpMatch = "aaaaaaaa-0000-4000-8000-0000000000aa"

func hdpDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 계약 §5 의 `state` 한 장(내 시점). 시각은 서버 ms.
func hdpStateJSON(status: String = "active", nowMs: Double = 1_800_000_000_000, startMs: Double? = nil, stake: Int = 3,
                  seed: String = "20261206", meReady: Bool = true, opReady: Bool = true, meSeq: Int = 1, meDist: Int = 0,
                  opDist: Int = 0, meGoalMs: Double? = nil, meOutMs: Double? = nil, opGoalMs: Double? = nil, opOutMs: Double? = nil,
                  result: String? = nil, winner: String? = nil,
                  reason: String? = nil, finalMe: Int? = nil, finalOp: Int? = nil, myDevice: String? = "this", frames: Bool = true,
                  matchID: String = hdpMatch, ruby: Int = 47, goalM: Int = 1_000, limitS: Int = 180, me: String = hdpMe,
                  opponentCharacter: String = "aing_busan", finishedMs: Double? = nil) -> String {
    func num(_ v: Double?) -> String { v.map { String(format: "%.0f", $0) } ?? "null" }
    func str(_ v: String?) -> String { v.map { "\"\($0)\"" } ?? "null" }
    let accepted = nowMs - 5_000
    let end = startMs.map { $0 + Double(limitS) * 1_000 }
    let final = (finalMe != nil || finalOp != nil) ? "{\"me_m\": \(finalMe ?? 0), \"opponent_m\": \(finalOp ?? 0)}" : "null"
    let framesJSON = frames ? "{\"on\": true, \"topic\": \"hill_duel:\(matchID)\"}" : "null"
    return """
    {"match_id": "\(matchID)", "status": "\(status)", "stake": \(stake), "seed": \(seed), "terrain_version": 2,
     "physics_version": 2, "goal_m": \(goalM), "limit_s": \(limitS), "server_now_ms": \(num(nowMs)), "accepted_at_ms": \(num(accepted)),
     "ready_deadline_ms": \(num(accepted + 30_000)), "start_at_ms": \(num(startMs)), "end_at_ms": \(num(end)),
     "grace_end_ms": \(num(end.map { $0 + 3_000 })), "finished_at_ms": \(status == "finished" ? num(finishedMs ?? nowMs) : "null"),
     "report_ms": 1000, "checkpoint_ms": 3000, "silence_ms": 15000, "countdown_ms": 3000, "frame_ms": 200,
     "me": {"id": "\(me)", "display_name": "시험사용자1", "avatar_url": null, "character": "aing", "ready": \(meReady),
            "seq": \(meSeq), "dist_m": \(meDist), "goal_at_ms": \(num(meGoalMs)), "out_at_ms": \(num(meOutMs)), "last_seen_ms": \(num(nowMs))},
     "opponent": {"id": "\(hdpPeer)", "display_name": "구름빵", "avatar_url": null, "character": "\(opponentCharacter)",
            "ready": \(opReady), "seq": 4, "dist_m": \(opDist), "goal_at_ms": \(num(opGoalMs)), "out_at_ms": \(num(opOutMs)),
            "last_seen_ms": \(num(nowMs))},
     "result": \(str(result)), "winner": \(str(winner)), "end_reason": \(str(reason)), "final": \(final),
     "my_device": \(str(myDevice)), "frames": \(framesJSON), "ruby_balance": \(ruby)}
    """
}

func hdpAction(_ status: String = "ok", state: String? = nil) -> String {
    let body = state.map { "\"state\": \($0)" } ?? "\"server_now_ms\": 1800000000000"
    return "{\"status\": \"\(status)\", \(body)}"
}

/// 로비 한 장. `incoming` 은 받은 신청(만료 서버 ms · 판돈 `incomingStake`).
func hdpLobbyJSON(nowMs: Double = 1_800_000_000_000, users: Bool = true, incoming: [(id: String, from: String, name: String, expires: Double)] = [],
                  outgoing: (id: String, to: String, expires: Double)? = nil, active: String? = nil, incomingStake: Int = 5) -> String {
    let inc = incoming.map { row in
        """
        {"match_id": "\(row.id)", "from": {"id": "\(row.from)", "display_name": "\(row.name)", "character": "aing_busan"}, "stake": \(incomingStake),
         "expires_at_ms": \(String(format: "%.0f", row.expires)), "terrain_version": 2, "physics_version": 2}
        """
    }.joined(separator: ",")
    let out = outgoing.map { row in
        """
        {"match_id": "\(row.id)", "to": {"id": "\(row.to)", "display_name": "초코칩", "character": "aing"}, "stake": 3,
         "expires_at_ms": \(String(format: "%.0f", row.expires)), "terrain_version": 2, "physics_version": 2}
        """
    } ?? "null"
    let people = users ? """
    [{"id": "\(hdpPeer)", "display_name": "구름빵", "avatar_url": null, "character": "aing_busan", "is_working": true,
      "in_match": false, "capable": true, "focus_mode": false}]
    """ : "[]"
    let record = users ? "\"wins\": 4, \"losses\": 2, \"draws\": 1" : "\"wins\": null, \"losses\": null, \"draws\": null"
    return """
    {"status": "ok", "server_now_ms": \(String(format: "%.0f", nowMs)), "stakes": [3, 5, 10], "goal_m": 1000, "limit_s": 180,
     "terrain_version": 2, "physics_version": 2,
     "me": {"ruby_balance": 50, \(record), "active_match_id": \(active.map { "\"\($0)\"" } ?? "null"),
            "incoming": [\(inc)], "outgoing": \(out)},
     "users": \(people)}
    """
}

/// 몸에서 정수 · 참거짓 칸 하나.
func hdpInt(_ body: String, _ key: String) -> Int? {
    let object = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    return (object?[key] as? NSNumber)?.intValue
}

func hdpBool(_ body: String, _ key: String) -> Bool? {
    let object = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    return object?[key] as? Bool
}

/// 시험 호스트(코어 `HillDuelStoreHost` = `GomokuStoreHost`). 세션 토큰을 시험이 바꾼다(규칙 8).
@MainActor
final class HDPHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService, userID: String) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token-1", refreshToken: nil, userID: userID)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw URLError(.userAuthenticationRequired) }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 시험이 쥔 두 시계(벽시계 · 단조 시계, 초). 스텁 처리기가 다른 스레드에서 읽어도 되게 잠근다.
final class HDPClock: @unchecked Sendable {
    private let lock = NSLock()
    private var wallSeconds: Double = 1_800_000_000
    private var upSeconds: Double = 5_000
    var wall: Double { lock.lock(); defer { lock.unlock() }; return wallSeconds }
    var up: Double { lock.lock(); defer { lock.unlock() }; return upSeconds }
    var wallMs: Double { wall * 1_000 }
    func advance(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        wallSeconds += seconds
        upSeconds += seconds
    }
}

/// 방송 채널 엿보개 — 연 토픽 · 닫은 수 · 밀어 넣은 토큰 · 보낸 장 수만 센다(소켓 없음).
@MainActor
final class HDPSpyChannel: HillDuelFrameChannel {
    var onEvent: ((HillDuelFrameChannelEvent) -> Void)?
    private(set) var connects: [(topic: String, token: String)] = []
    private(set) var disconnects = 0
    private(set) var pushedTokens: [String] = []
    private(set) var sent = 0
    func connect(url: URL, apiKey: String, accessToken: String, topic: String) { connects.append((topic, accessToken)) }
    func send(event: String, payload: [String: Any]) { sent += 1 }
    func pushAccessToken(_ token: String) { pushedTokens.append(token) }
    func disconnect() { disconnects += 1 }
}

@MainActor
enum HDPRetention { static var hosts: [HDPHost] = [] }

/// 스텁 서버 + 진짜 코어 스토어(폰 시험 스택 — `MobileStubURLProtocol` · 붙잡기 `BaseHold` 가 서는 세션).
@MainActor
func hdpMake(_ label: String, clock: HDPClock, build: Int? = 1, userID: String = hdpMe) -> (HillDuelStore, GamesStubServer, HDPHost) {
    let server = GamesStubServer(label: "hill-duel-\(label)")
    let owner = HDPHost(service: BaseStub.makeService(host: server.host), userID: userID)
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
    store.doorRPCName = HillDuelWire.iosDoorRPC
    store.appBuild = { build }
    store.makeFrameChannel = { nil }
    return (store, server, owner)
}

/// 스텁 서버의 작은 장부(보고가 남긴 마지막 값). 스텁 처리기는 다른 스레드에서 불린다.
final class HDPBook: @unchecked Sendable {
    private let lock = NSLock()
    private var seq = 0, dist = 0, goal = false
    private var calls: [String: Int] = [:]
    func note(seq: Int, dist: Int, goalM: Int) {
        lock.lock(); defer { lock.unlock() }
        guard !goal else { return }
        self.seq = max(self.seq, seq)
        self.dist = max(self.dist, min(dist, goalM))
        goal = self.dist >= goalM
    }
    /// 이 RPC 의 몇 번째 부름인가(0 부터).
    func index(_ rpc: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        let n = calls[rpc, default: 0]
        calls[rpc] = n + 1
        return n
    }
    func snapshot() -> (seq: Int, dist: Int, goal: Bool) {
        lock.lock(); defer { lock.unlock() }
        return (seq, dist, goal)
    }
}

/// 상대 방송 한 장(걸음 · x 는 걸음에 비례 — 보간 결과를 손으로 셀 수 있게).
func hdpFrame(seq: Int, tick: Int, status: HillGame.DuelStatus = .running, distance: Int? = nil) -> HillDuelFrame {
    HillDuelFrame(seq: seq, tick: tick, xCentimeters: tick * 10, yCentimeters: 0, angle4096: 0, distance: distance ?? tick / 10,
                  status: status)
}
