import Foundation
import Testing
@testable import CheckCore

// 아잉 윷놀이 와이어 · 스토어 시험. 서버 응답은 `Fixtures/yut-rpc/*.json` — 서버 초안을 하네스에 올려 **실제로 받은 원문**이다
// (yut/server/tests/t_90_fixtures.sql). 옵셔널 칸은 키가 한 글자만 어긋나도 조용히 nil 이 되므로 값까지 잰다.

private let ysFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/yut-rpc")

private func ysText(_ name: String) throws -> String {
    try String(contentsOf: ysFolder.appendingPathComponent("\(name).json"), encoding: .utf8)
}

private func ysDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(try ysText(name).utf8))
}

private func ysKeys<T: Encodable>(_ body: T) throws -> Set<String> {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    let object = try JSONSerialization.jsonObject(with: try encoder.encode(body)) as? [String: Any] ?? [:]
    return Set(object.keys)
}

private struct YSError: Error {}

@MainActor
private final class YSHost: GomokuStoreHost {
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
        guard let session else { throw YSError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum YSRetention { static var hosts: [YSHost] = [] }

@MainActor
private func ysMake(_ label: String, userID: String, replies: [String: String], delay: TimeInterval = 0) -> (YutStore, String) {
    let host = "yut-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        replies[rpc].map { GomokuStubProtocol.Reply(status: 200, body: $0, delay: delay) }
    }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = YSHost(service: service, userID: userID)
    YSRetention.hosts.append(owner)
    let store = YutStore()
    store.attach(host: owner)
    store.pollStepSeconds = 3_600
    store.practiceDelaySeconds = 3_600
    return (store, host)
}

@Suite("아잉 윷놀이 와이어 — 서버 원문을 앱 디코더로")
struct V03xxYutWireTests {
    @Test("로비: 받은 초대 · 공개 방 · 초대할 사람 · 전적이 값까지 읽힌다")
    func lobbyDecodes() throws {
        let lobby = try ysDecode(YutLobbyResponse.self, "lobby")
        #expect(lobby.status == .ok)
        let invite = try #require(lobby.invites?.first)
        #expect(invite.host?.displayName == "abto.app" && invite.seatsMax == 2 && invite.isPublic == false)
        #expect(invite.members?.contains { $0.state == "invited" } == true)
        let room = try #require(lobby.publicRooms?.first)
        #expect(room.isPublic == true && room.seatsMax == 2 && room.teams == false && room.joinedCount == 1)
        #expect((lobby.users ?? []).contains { $0.userId != nil && $0.capable == true })
        #expect(lobby.me?.record?.games != nil)
        #expect(lobby.decisionMs == 15_000 && lobby.piecesPerSide == 4)
    }

    @Test("방 state: forming · 멤버(방장 + 부른 사람) · 판 칸은 비었다")
    func formingDecodes() throws {
        let r = try ysDecode(YutActionResponse.self, "state_forming")
        let s = try #require(r.state)
        #expect(r.status == .ok && s.isForming && s.gameState == nil)
        #expect(s.members?.count == 2 && s.members?.first?.isHost == true)
    }

    @Test("판 state(내 차례 · 고르기): 줄 [모, 걸] · legal 둘 · 앱 규칙 모양으로 옮겨진다")
    func moveStateDecodes() throws {
        let r = try ysDecode(YutActionResponse.self, "state_move_mine")
        let s = try #require(r.state)
        #expect(s.isActive && s.isMyTurn && s.phase == "move")
        #expect(s.pending == [5, 3] && s.legal?.count == 2)
        let g = try #require(s.gameState)
        #expect(g.phase == .moving && g.pending == [.mo, .geol] && g.setup.players == 2 && g.pieces.count == 2)
        // 앱 규칙이 같은 판에서 같은 움직임을 낸다(서버 legal ↔ YutGameState.legalMoves).
        let local = Set(g.legalMoves().map { "\($0.result.rawValue)/\($0.piece)/\($0.to)" })
        let server = Set((s.legal ?? []).map { "\($0.result)/\($0.piece)/\($0.to)" })
        #expect(local == server)
        let theirs = try #require(try ysDecode(YutActionResponse.self, "state_move_theirs").state)
        #expect(!theirs.isMyTurn && (theirs.legal ?? []).isEmpty)
        let table = YutStore.table(match: s, game: g)
        #expect(table.isMyTurn && table.legal.count == 2 && table.dueAtMs != nil)
    }

    @Test("던지기 · 움직이기 응답 · 끝난 판 · 낡은 seq · 순위")
    func actionResponsesDecode() throws {
        let again = try ysDecode(YutActionResponse.self, "throw_again")
        #expect(again.result == 5 && again.state?.phase == "throw")
        let move = try ysDecode(YutActionResponse.self, "move")
        #expect(move.move?.result == 5 && move.move?.to == 5 && move.move?.group == [0])
        let finished = try #require(try ysDecode(YutActionResponse.self, "state_finished").state)
        #expect(finished.isFinished && finished.endReason == "won" && finished.winnerSide != nil)
        #expect(finished.seats?.contains { $0.isWinner == true && $0.finalRank == 1 } == true)
        #expect((finished.events ?? []).contains { $0.kind == "end" && $0.pub?.winnerSide == finished.winnerSide })
        let stale = try ysDecode(YutActionResponse.self, "stale")
        #expect(stale.status == .notActive || stale.status == .stale)
        let ranking = try ysDecode(YutRankingResponse.self, "ranking")
        #expect(ranking.status == .ok && (ranking.rows ?? []).allSatisfy { $0.wins <= $0.games })
        #expect(ranking.me?.rank != nil && ranking.me?.games ?? 0 > 0, "순위 응답의 내 등수")
    }

    @Test("모르는 상태값은 unknown(디코드가 통째로 실패하지 않는다)")
    func unknownStatus() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let r = try decoder.decode(YutActionResponse.self, from: Data(#"{"status":"brand_new_value"}"#.utf8))
        #expect(r.status == .unknown)
    }

    @Test("요청 본문 키 = 서버 인자 이름")
    func requestKeysMatchSQL() throws {
        #expect(try ysKeys(YutCreateRequest(pPublic: true)) == ["p_protocol", "p_public"])
        #expect(try ysKeys(YutInviteRequest(pMatchId: "m", pUserId: "u")) == ["p_protocol", "p_match_id", "p_user_id"])
        #expect(try ysKeys(YutStateRequest(pMatchId: "m", pSinceSeq: 0)) == ["p_protocol", "p_match_id", "p_since_seq"])
        #expect(try ysKeys(YutThrowRequest(pMatchId: "m", pSeq: 3)) == ["p_protocol", "p_match_id", "p_seq"])
        #expect(try ysKeys(YutMoveRequest(pMatchId: "m", pSeq: 3, pResult: 2, pPiece: 0))
                == ["p_protocol", "p_match_id", "p_seq", "p_result", "p_piece"])
        #expect(try ysKeys(YutReactRequest(pMatchId: "m", pKey: "joy")) == ["p_protocol", "p_match_id", "p_key"])
        // 계약 §13-6 G · F — 범위 · 그룹은 값이 있을 때만 싣는다.
        #expect(try ysKeys(YutRankingRequest()) == ["p_protocol"])
        #expect(try ysKeys(YutRankingRequest(scope: "global")) == ["p_protocol", "p_scope"])
        #expect(try ysKeys(YutRankingRequest(scope: "group", teamID: "t1")) == ["p_protocol", "p_scope", "p_team_id"])
        #expect(YutWire.RPC.allCases.count == 13 && YutWire.RPC.allCases.allSatisfy { $0.rawValue.hasPrefix("yut_") })
    }
}

@MainActor
@Suite("아잉 윷놀이 스토어 — 연습판 끝까지 · 서버 방 → 판", .serialized)
struct V03xxYutStoreTests {
    @Test("연습판(컴퓨터와 1:1)이 끝까지 간다 — 내 차례는 손수, 컴퓨터 차례는 컴퓨터가")
    func practiceRunsToTheEnd() throws {
        for round in 1...3 {
            let store = YutStore()
            store.practiceDelaySeconds = 3_600
            var seed: UInt64 = UInt64(round) * 977
            store.practiceRoll = {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Int((seed >> 33) % 16)
            }
            store.startPractice()
            #expect(store.screen == .playing && store.isPractice && store.table?.isPractice == true)
            #expect(store.table?.game.setup.players == 2 && store.table?.game.setup.teams == false, "연습판은 1:1 만")
            var guardSteps = 0
            while let practice = store.practice, practice.game.winnerSide == nil {
                guardSteps += 1
                if guardSteps > 20_000 { Issue.record("연습판이 끝나지 않는다"); break }
                if practice.game.turnSeat == practice.mySeat {
                    if practice.game.phase == .throwing {
                        store.practiceThrow()
                    } else {
                        let move = try #require(store.table?.legal.first, "내 차례 고르기인데 legal 이 비었다")
                        store.practiceMove(move)
                    }
                } else {
                    store.practiceBotStep()
                }
            }
            #expect(store.screen == .finished)
            let table = try #require(store.table)
            #expect(table.isFinished && table.ranks.count == 2 && table.ranks.values.contains(1))
            #expect(YutNoticeText.turnLine(table: table) == YutNoticeText.youWon || YutNoticeText.turnLine(table: table) == YutNoticeText.youLost)
            store.leavePractice()
            #expect(store.screen == .lobby)
        }
    }

    @Test("방 만들기 → 방 화면 · 시작 → 판 화면 · 서버 판 id 로 연습판이 덮이지 않는다")
    func serverRoomToMatch() async throws {
        let create = try ysText("create"), start = try ysText("start"), lobby = try ysText("lobby")
        let me = "267a3495-643c-40cc-b1a7-14967166eae1"
        let (store, host) = ysMake("room", userID: me, replies: [
            "yut_create": create, "yut_lobby": lobby, "yut_start": start,
            "yut_state": try ysText("state_forming"), "yut_ranking": try ysText("ranking"),
        ])
        await store.createRoom(isPublic: false)
        #expect(store.screen == .room && store.isHostOfRoom)
        let body = try #require(GomokuStubProtocol.calls(host: host, rpc: "yut_create").first).json
        #expect(body["p_public"] as? Bool == false && body["p_protocol"] as? Int == 1 && body["p_seats"] == nil && body["p_teams"] == nil)
        await store.start()
        #expect(store.screen == .playing)
        let table = try #require(store.table)
        #expect(!table.isPractice && table.game.setup.players == 2 && table.seatNames.count == 2)
        // 연습판 id 의 state 는 받지 않는다(칸 나눔).
        var fake = try #require(store.match)
        fake.id = "ai-1"
        #expect(store.applyState(fake) == .ignored)
        // 같은 판의 낮은 seq 는 버린다.
        var older = try #require(store.match)
        older.seq -= 1
        #expect(store.applyState(older) == .ignored)
    }

    @Test("던지기 · 고르기 요청에 지금 seq · 결과 · 말 번호가 실린다")
    func throwAndMoveSendSeq() async throws {
        let mine = try ysDecode(YutActionResponse.self, "state_move_mine")
        let userID = try #require(mine.state?.seats?.first { $0.seatNo == mine.state?.mySeat }?.user?.userId)
        let (store, host) = ysMake("act", userID: userID, replies: [
            "yut_state": try ysText("state_move_mine"), "yut_move": try ysText("move"), "yut_lobby": try ysText("lobby"),
        ])
        await store.refreshState(matchID: try #require(mine.state?.id))
        let table = try #require(store.table)
        #expect(table.isMyTurn && table.game.phase == .moving)
        let pick = try #require(table.legal.first { $0.result == .mo })
        await store.choose(pick)
        let call = try #require(GomokuStubProtocol.calls(host: host, rpc: "yut_move").first).json
        #expect(call["p_seq"] as? Int == mine.state?.seq && call["p_result"] as? Int == 5 && call["p_piece"] as? Int == 0)
        // 내 차례가 아닐 때는 던지기를 보내지 않는다.
        await store.throwSticks()
        #expect(GomokuStubProtocol.calls(host: host, rpc: "yut_throw").isEmpty)
    }

    @Test("초인종: 조회 전에 겹친 신호는 한 번으로 · 조회 도중 온 신호는 끝난 뒤 정확히 한 번 더")
    func signalsCoalesce() async throws {
        let (store, host) = ysMake("signal", userID: "267a3495-643c-40cc-b1a7-14967166eae1",
                                   replies: ["yut_lobby": try ysText("lobby")], delay: 0.2)
        func lobbyCalls() -> Int { GomokuStubProtocol.calls(host: host, rpc: "yut_lobby").count }
        // ① 조회가 아직 안 나갔을 때 셋 → 한 번.
        store.handleSignal()
        store.handleSignal()
        store.handleSignal()
        for _ in 0..<400 where lobbyCalls() < 1 { try? await Task.sleep(for: .milliseconds(5)) }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(lobbyCalls() == 1, "조회 전 신호 셋 → 조회 하나, 실제 \(lobbyCalls())")
        #expect(store.hasIncomingInvite)
        // ② 조회가 도는 중(응답 0.2초)에 둘 → 끝난 뒤 한 번 더(모두 둘).
        store.handleSignal()
        for _ in 0..<400 where lobbyCalls() < 2 { try? await Task.sleep(for: .milliseconds(5)) }
        store.handleSignal()
        store.handleSignal()
        for _ in 0..<400 where lobbyCalls() < 3 { try? await Task.sleep(for: .milliseconds(5)) }
        try? await Task.sleep(for: .milliseconds(500))
        #expect(lobbyCalls() == 3, "도는 중 신호 둘 → 뒤따르는 조회 하나, 실제 \(lobbyCalls())")
    }
}

// MARK: - 이모지: 누름 → 상대 화면

/// 두 사람이 함께 보는 흉내 서버(yut_state · yut_react 만). 규칙은 서버 원문과 같다 — 2초 안의 두 번째는 too_fast · state 는 최근 10초를 싣는다.
final class YutReactionServer: @unchecked Sendable {
    let matchID: String
    private let lock = NSLock()
    private var rows: [(seat: Int, key: String, at: Double)] = []
    private var failing = false
    private var stateDown = false
    private var reactDelay: TimeInterval = 0
    private let base: [[String: Any]]

    init() throws {
        // 같은 판을 자리 0 · 자리 1 이 본 원문.
        base = try ["state_move_mine", "state_move_theirs"].map {
            try #require(try JSONSerialization.jsonObject(with: Data(try ysText($0).utf8)) as? [String: Any])
        }
        matchID = try #require((base[0]["state"] as? [String: Any])?["id"] as? String)
    }

    static func nowMs() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() }
    func setFailing(_ on: Bool) { lock.withLock { failing = on } }
    func setStateDown(_ on: Bool) { lock.withLock { stateDown = on } }
    /// 다음 이모지 하나만 늦게 닿는다.
    func delayNextReact(_ seconds: TimeInterval) { lock.withLock { reactDelay = seconds } }
    func insert(seat: Int, key: String, at: Double) { lock.withLock { rows.append((seat, key, at)) } }
    var keys: [String] { lock.withLock { rows.map(\.key) } }

    func reply(rpc: String, body: String, seat: Int) -> GomokuStubProtocol.Reply? {
        if rpc == "yut_react" {
            let wait = lock.withLock { () -> TimeInterval in defer { reactDelay = 0 }; return reactDelay }
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }
        lock.lock()
        defer { lock.unlock() }
        let now = Self.nowMs()
        var out: [String: Any]
        switch rpc {
        case "yut_react":
            if failing { return .init(status: 500, body: "{}") }
            let key = GomokuStubProtocol.Call(rpc: rpc, body: body).json["p_key"] as? String ?? ""
            let fast = rows.contains { $0.seat == seat && now - $0.at < 2000 }
            if !fast { rows.append((seat, key, now)) }
            out = ["status": fast ? "too_fast" : "ok"]
        case "yut_state":
            if stateDown { return .init(status: 500, body: "{}") }
            out = base[seat]
            out["server_now_ms"] = now
            var state = out["state"] as? [String: Any] ?? [:]
            state["reactions"] = rows.filter { now - $0.at < 10_000 }.map { ["seat_no": $0.seat, "key": $0.key, "at_ms": $0.at] as [String: Any] }
            out["state"] = state
        case "yut_lobby", "yut_ranking":
            return (try? ysText(String(rpc.dropFirst(4)))).map { .init(status: 200, body: $0) }
        default: return nil
        }
        guard let data = try? JSONSerialization.data(withJSONObject: out) else { return nil }
        return .init(status: 200, body: String(decoding: data, as: UTF8.self))
    }

    /// 이 서버에 붙은 앱 하나(자리 0 또는 1) — 판까지 받아 둔다.
    @MainActor
    func join(seat: Int) async -> (store: YutStore, host: String) {
        let host = "yut-react-\(seat)-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { rpc, body, _ in self.reply(rpc: rpc, body: body, seat: seat) }
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: GomokuStubProtocol.session())
        let seats = (base[seat]["state"] as? [String: Any])?["seats"] as? [[String: Any]] ?? []
        let user = seats.first { $0["seat_no"] as? Int == seat }?["user"] as? [String: Any]
        let owner = YSHost(service: service, userID: user?["user_id"] as? String ?? "")
        YSRetention.hosts.append(owner)
        let store = YutStore()
        store.attach(host: owner)
        store.pollStepSeconds = 3_600
        store.practiceDelaySeconds = 3_600
        await store.refreshState(matchID: matchID)
        return (store, host)
    }
}

@MainActor
func yutBubble(_ store: YutStore, seat: Int) -> String? {
    store.table.flatMap { store.reactionBubble(side: seat, in: $0) }?.face
}

@MainActor
private func ysUntil(_ done: @MainActor () -> Bool) async {
    for _ in 0..<300 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
}

@Suite("아잉 윷놀이 이모지 — 누르면 상대 화면에 뜬다")
@MainActor
struct V0412YutReactionTests {
    @Test("누르면 내 화면에 바로, 상대 화면에는 다음 조회에 누른 사람 자리로 뜬다 · 걷힌 뒤 다시 안 뜬다")
    func reachesTheOpponent() async throws {
        let server = try YutReactionServer()
        let me = await server.join(seat: 0).store, other = await server.join(seat: 1).store
        #expect(me.table != nil && other.table != nil)
        other.reactionShowSeconds = 0.4
        let sending = Task { await me.react("joy") }
        await ysUntil { yutBubble(me, seat: 0) != nil }
        #expect(yutBubble(me, seat: 0) == "😄" && !me.isWorking, "내 화면에 바로 안 떴거나 던지기가 막혔다")
        await sending.value
        #expect(yutBubble(other, seat: 0) == nil)
        other.handleSignal()
        await ysUntil { yutBubble(other, seat: 0) != nil }
        #expect(yutBubble(other, seat: 0) == "😄", "상대 화면에 안 떴다")
        #expect(yutBubble(other, seat: 1) == nil, "내 자리에 떴다")
        await ysUntil { yutBubble(other, seat: 0) == nil }
        #expect(yutBubble(other, seat: 0) == nil, "안 걷혔다")
        await other.refreshState()
        #expect(yutBubble(other, seat: 0) == nil, "본 것이 또 떴다")
        // 내 것은 서버 메아리로 다시 뜨지 않는다(하나뿐이다).
        let shown = me.table.flatMap { me.reactionBubble(side: 0, in: $0) }
        await me.refreshState()
        #expect(me.table.flatMap { me.reactionBubble(side: 0, in: $0) } == shown)
        // 반대쪽도.
        await other.react("angry")
        await me.refreshState()
        #expect(yutBubble(me, seat: 1) == "😠")
    }

    @Test("잇달아 누르면 쉬는 동안은 단추가 꺼져 한 번만 가고, 다시 켜지면 새것으로 바뀐다")
    func cooldown() async throws {
        let server = try YutReactionServer()
        let (me, host) = await server.join(seat: 0)
        let other = await server.join(seat: 1).store
        me.reactionShowSeconds = 30; other.reactionShowSeconds = 30
        await me.react("joy")
        #expect(!me.canReact)
        await me.react("sad")
        #expect(GomokuStubProtocol.count(host: host, rpc: "yut_react") == 1 && yutBubble(me, seat: 0) == "😄")
        await ysUntil { me.canReact }
        #expect(me.canReact)
        await me.react("sad")
        #expect(server.keys == ["joy", "sad"], "단추가 켜졌는데 서버가 버렸다")
        await other.refreshState()
        #expect(yutBubble(me, seat: 0) == "😢" && yutBubble(other, seat: 0) == "😢")
    }

    @Test("첫 이모지가 늦게 닿아도, 단추가 다시 켜진 뒤의 두 번째는 서버가 받는다")
    func slowFirst() async throws {
        let server = try YutReactionServer()
        let me = await server.join(seat: 0).store
        server.delayNextReact(1)
        let first = Task { await me.react("joy") }
        await ysUntil { !me.canReact }
        for _ in 0..<500 where !me.canReact { try await Task.sleep(for: .milliseconds(10)) }
        await first.value
        await me.react("sad")
        #expect(server.keys == ["joy", "sad"], "단추가 켜졌는데 서버가 버렸다")
    }

    @Test("판 조회가 한 번 끊겨 켜진 안내는, 연결이 돌아오면 저절로 꺼진다")
    func connectionNoticeClears() async throws {
        let server = try YutReactionServer()
        let me = await server.join(seat: 0).store
        server.setStateDown(true)
        await me.refreshState()
        #expect(me.notice == YutNoticeText.checkConnection, "끊긴 것을 안 알린다")
        server.setStateDown(false)
        await me.refreshState()
        #expect(me.notice != nil, "읽을 새 없이 꺼졌다")
        try await Task.sleep(for: .milliseconds(1_600))
        await me.refreshState()
        #expect(me.notice == nil, "연결이 돌아왔는데 안내가 차례 글을 계속 덮는다")
    }

    @Test("안 갔으면 내 화면에서도 걷고 까닭을 알린다 · 지난 것 · 모르는 글쇠 · 연습판은 안 띄운다")
    func failuresAndStale() async throws {
        let server = try YutReactionServer()
        let me = await server.join(seat: 0).store
        server.setFailing(true)
        me.reactionShowSeconds = 0.3
        await me.react("joy")
        #expect(yutBubble(me, seat: 0) == nil && me.notice == YutNoticeText.checkConnection)
        await ysUntil { me.notice == nil }
        #expect(me.notice == nil, "안내가 차례 글을 계속 덮는다")
        me.reactionShowSeconds = 30
        server.insert(seat: 1, key: "joy", at: YutReactionServer.nowMs() - 7_000)
        server.insert(seat: 1, key: "nope", at: YutReactionServer.nowMs())
        await me.refreshState()
        #expect(yutBubble(me, seat: 1) == nil)
        server.insert(seat: 1, key: "heart", at: YutReactionServer.nowMs())
        await me.refreshState()
        #expect(yutBubble(me, seat: 1) == "❤️")
        me.reset()
        #expect(me.canReact)
        me.startPractice()
        #expect(yutBubble(me, seat: 1) == nil && me.table?.isPractice == true)
    }
}
