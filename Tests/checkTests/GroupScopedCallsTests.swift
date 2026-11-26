import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 공용 층 — 확성기 · 순위에 더한 그룹 인자(계약 판 1 §3-8 · §3-10 · §13-6 F·H, 설계 정본 §3-7 · §4-5).
// 지키는 것: **새 키는 값이 있을 때만 싣는다**(§13-6 F — 옛 서명은 drop 되고 새 서명 하나만 남는다). 그래서 teamID · scope 가
// nil 이면 지금(0.3.88 · 1.0.19)과 **같은 바이트**가 나가야 하고, 값이 있으면 그 키가 실린다. 순위 함수는 배열 그대로다(§13-6 H).

private let gsEncoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    encoder.outputFormatting = .sortedKeys
    return encoder
}()

private let gsDecoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}()

private func gsBytes<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try gsEncoder.encode(value), as: UTF8.self)
}

private func gsService(_ host: String) -> SupabaseWorkService {
    SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon", session: GomokuStubProtocol.session(),
                        clientIdentity: nil)
}

private let gsMissing = GomokuStubProtocol.Reply(
    status: 404,
    body: #"{"code":"PGRST202","message":"Could not find the function public.x in the schema cache","details":null,"hint":null}"#
)

@Suite struct GroupScopedCallsTests {
    // MARK: - 1. 요청 본문 바이트 — nil 이면 지금 바이트

    @Test("확성기 본문 — p_team_id 는 값이 있을 때만 · 지난 글 앞 두 키는 null 도 싣는다")
    func megaphoneBodies() throws {
        #expect(try gsBytes(SendMegaphoneRequest(pBody: "a", pRequestId: "r")) == #"{"p_body":"a","p_request_id":"r"}"#, "teamID nil = 지금 바이트")
        #expect(try gsBytes(SendMegaphoneRequest(pBody: "a", pRequestId: "r", pTeamId: "t"))
                == #"{"p_body":"a","p_request_id":"r","p_team_id":"t"}"#)
        #expect(try gsBytes(MegaphoneInfoRequest(pTeamId: nil)) == "{}", "megaphone_info 인자 없음 = 지금 {}")
        #expect(try gsBytes(MegaphoneInfoRequest(pTeamId: "t")) == #"{"p_team_id":"t"}"#)
        #expect(try gsBytes(MegaphoneFeedRequest(pBeforeUs: nil, pLimit: 30)) == #"{"p_before_us":null,"p_limit":30}"#)
        #expect(try gsBytes(MegaphoneFeedRequest(pBeforeUs: 5, pLimit: 30, pTeamId: "t")) == #"{"p_before_us":5,"p_limit":30,"p_team_id":"t"}"#)
        #expect(try gsBytes(GroupMegaphoneHideRequest(pMegaphoneId: "m")) == #"{"p_megaphone_id":"m"}"#)
    }

    @Test("순위 본문 — p_scope · p_team_id 는 값이 있을 때만(넷 다)")
    func boardBodies() throws {
        #expect(try gsBytes(TokenBoardRequest(pMonth: "2026-12")) == #"{"p_month":"2026-12"}"#)
        #expect(try gsBytes(TokenBoardRequest(pMonth: "2026-12", pScope: .global)) == #"{"p_month":"2026-12","p_scope":"global"}"#)
        #expect(try gsBytes(TokenBoardRequest(pMonth: "2026-12", pScope: .group, pTeamId: "t"))
                == #"{"p_month":"2026-12","p_scope":"group","p_team_id":"t"}"#)
        #expect(try gsBytes(MiniGameBoardRequest(pGame: "flappy")) == #"{"p_game":"flappy"}"#)
        #expect(try gsBytes(MiniGameBoardRequest(pGame: "flappy", pDay: "2026-12-01", pScope: .global))
                == #"{"p_day":"2026-12-01","p_game":"flappy","p_scope":"global"}"#)
        #expect(try gsBytes(MiniGameWinnerRequest(pGame: "flappy")) == #"{"p_game":"flappy"}"#)
        #expect(try gsBytes(MiniGameWinnerRequest(pGame: "flappy", pScope: .group, pTeamId: "t"))
                == #"{"p_game":"flappy","p_scope":"group","p_team_id":"t"}"#)
        #expect(try gsBytes(MiniGameAllTimeBoardRequest(pGame: "flappy")) == #"{"p_game":"flappy"}"#)
        #expect(try gsBytes(MiniGameAllTimeBoardRequest(pGame: "flappy", pScope: .global)) == #"{"p_game":"flappy","p_scope":"global"}"#)
    }

    // MARK: - 2. 디코드 — 새 칸

    @Test("확성기 줄 새 칸 — inbox quiet(없으면 꺼짐 아님) · 지난 글 from_deleted · 쿨다운 'team'")
    func megaphoneNewFields() throws {
        let rows = try gsDecoder.decode([MegaphoneInboxItem].self, from: Data("""
        [{"message_id":"m1","megaphone_id":"g1","sender_id":"s","body":"안녕","created_epoch":1800000000,"quiet":true},
         {"message_id":"m2","megaphone_id":"g2","sender_id":"s","body":"안녕","created_epoch":1800000000}]
        """.utf8))
        #expect(rows[0].quiet == true && rows[1].quiet == nil)
        let banners = rows.compactMap { $0.banner(parsingDate: { _ in nil }) }
        #expect(banners.map(\.quiet) == [true, false], "quiet 가 배너까지 안 간다")

        let feed = try gsDecoder.decode(MegaphoneFeedRow.self, from: Data(#"{"megaphone_id":"g","sender_id":null,"from_deleted":true}"#.utf8))
        #expect(feed.fromDeleted == true)

        #expect(MegaphoneCooldownScope(serverValue: "team") == .team)
        #expect(MegaphoneCooldownScope(serverValue: "global") == .global)
        #expect(MegaphoneCooldownScope(serverValue: "self") == .personal)
        #expect(MegaphoneCooldownScope(serverValue: nil) == .personal, "옛 서버 = 사람당")
        #expect(MegaphoneCooldownScope.team.isShared && MegaphoneCooldownScope.global.isShared && !MegaphoneCooldownScope.personal.isShared)
        let cooldown = MegaphoneSendResponse(status: "cooldown", retryAfterSeconds: 120, scope: "team")
        #expect(MegaphoneSendOutcome(response: cooldown) == .cooldown(retryAfterSeconds: 120, scope: .team))
    }

    // MARK: - 3. 서비스 — 나가는 키

    @Test("확성기 서비스 — teamID nil 은 지금 키 집합, 값이 있으면 p_team_id · 그룹 내리기 · 없는 함수 nil")
    func megaphoneService() async throws {
        let host = "gs-megaphone"
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            switch rpc {
            case "send_megaphone": .init(body: #"{"status":"ok","recipients":3}"#)
            case "megaphone_info": .init(body: #"{"status":"ok","price":30,"recipients":3}"#)
            case "megaphone_feed": .init(body: "[]")
            default: .init(body: #"{"status":"forbidden"}"#)
            }
        }
        let service = gsService(host)
        _ = try await service.sendMegaphone(accessToken: "t", body: "안녕", requestID: "r1")
        _ = try await service.sendMegaphone(accessToken: "t", body: "안녕", requestID: "r2", teamID: "team-1")
        _ = try await service.megaphoneInfo(accessToken: "t")
        _ = try await service.megaphoneInfo(accessToken: "t", teamID: "team-1")
        _ = try await service.fetchMegaphoneFeed(accessToken: "t", beforeUs: nil, limit: 30, me: nil)
        _ = try await service.fetchMegaphoneFeed(accessToken: "t", beforeUs: nil, limit: 30, me: nil, teamID: "team-1")
        #expect(try await service.hideGroupMegaphone(accessToken: "t", megaphoneID: "g1")?.status == .forbidden)

        let sends = GomokuStubProtocol.calls(host: host, rpc: "send_megaphone")
        #expect(Set(sends[0].json.keys) == ["p_body", "p_request_id"])
        #expect(Set(sends[1].json.keys) == ["p_body", "p_request_id", "p_team_id"] && sends[1].json["p_team_id"] as? String == "team-1")
        let infos = GomokuStubProtocol.calls(host: host, rpc: "megaphone_info")
        #expect(infos[0].body == "{}" && infos[1].json["p_team_id"] as? String == "team-1")
        let feeds = GomokuStubProtocol.calls(host: host, rpc: "megaphone_feed")
        #expect(Set(feeds[0].json.keys) == ["p_before_us", "p_limit"] && feeds[1].json["p_team_id"] as? String == "team-1")
        let hide = try #require(GomokuStubProtocol.calls(host: host, rpc: "team_megaphone_hide").first)
        #expect(hide.json["p_megaphone_id"] as? String == "g1")

        let missing = "gs-megaphone-missing"
        GomokuStubProtocol.register(host: missing) { _, _, _ in gsMissing }
        #expect(try await gsService(missing).hideGroupMegaphone(accessToken: "t", megaphoneID: "g1") == nil, "없는 함수 → 단추 숨김(nil)")
    }

    @Test("순위 서비스 — 지금 서명은 지금 키 · 범위 서명은 p_scope/p_team_id · 배열 그대로 · '켜면 보여요'는 내 스위치로")
    func boardService() async throws {
        let host = "gs-boards"
        GomokuStubProtocol.register(host: host) { _, _, _ in .init(body: "[]") }
        let service = gsService(host)
        _ = try await service.fetchTokenBoard(accessToken: "t", month: "2026-12")
        let global = try await service.fetchTokenBoard(accessToken: "t", month: "2026-12", scope: .global, teamID: nil, myGlobalSwitchOn: false)
        #expect(global.rows.isEmpty && global.needOptIn, "전체 범위 · 내 스위치 꺼짐 = '켜면 보여요'")
        let group = try await service.fetchTokenBoard(accessToken: "t", month: "2026-12", scope: .group, teamID: "team-1", myGlobalSwitchOn: false)
        #expect(!group.needOptIn)
        let tokens = GomokuStubProtocol.calls(host: host, rpc: "token_usage_board")
        #expect(tokens.map { Set($0.json.keys) } == [["p_month"], ["p_month", "p_scope"], ["p_month", "p_scope", "p_team_id"]])

        _ = try await service.fetchMiniGameBoard(accessToken: "t", kind: .flappy)
        let mini = try await service.fetchMiniGameBoard(accessToken: "t", kind: .flappy, scope: .global, teamID: nil, myGlobalSwitchOn: true)
        #expect(!mini.needOptIn)
        _ = try await service.fetchMiniGameYesterdayWinner(accessToken: "t", kind: .flappy)
        _ = try await service.fetchMiniGameYesterdayWinner(accessToken: "t", kind: .flappy, scope: .group, teamID: "team-1")
        _ = try await service.fetchMiniGameAllTimeBoard(accessToken: "t", kind: .flappy)
        let allTime = try await service.fetchMiniGameAllTimeBoard(accessToken: "t", kind: .flappy, scope: .global, teamID: nil, myGlobalSwitchOn: false)
        #expect(allTime.needOptIn)
        #expect(GomokuStubProtocol.calls(host: host, rpc: "minigame_board").map { Set($0.json.keys) } == [["p_game"], ["p_game", "p_scope"]])
        #expect(GomokuStubProtocol.calls(host: host, rpc: "minigame_yesterday_winner").map { Set($0.json.keys) }
                == [["p_game"], ["p_game", "p_scope", "p_team_id"]])
        #expect(GomokuStubProtocol.calls(host: host, rpc: "minigame_alltime_board").map { Set($0.json.keys) } == [["p_game"], ["p_game", "p_scope"]])
    }
}
