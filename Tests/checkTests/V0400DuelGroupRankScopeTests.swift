// 그룹 개편 대결 묶음 ② 순위 범위 · '켜면 보여요' · 대결 순위 스위치 — 계약 §3-9 `*_ranking(…, p_scope, p_team_id)` · §2-1 rank__visible ·
// §3-1 `set_rank_visibility(p_board 'duel', p_scope, p_on)` · 결정 RK-01 · RK-02.
// 없으면 어떤 결함이 초록으로 통과하는가:
//  · legacy 본문에 `p_scope:null` 같은 키가 실리면 PostgREST 가 다른 함수를 고르거나(옛 한 인자 판) 404 → `legacyBodyIsTodaysBody`.
//  · 운영 디코더(.convertFromSnakeCase)에서 `need_opt_in` 을 못 읽으면 빈 전체 순위를 '아무도 없음'으로 그린다 → `needOptInBothDecoders`.
//  · 스토어가 범위를 바꿔도 본문에 안 실으면 그룹 탭 · 전체 탭이 같은 목록 → `gomokuStoreSendsScopeAndReadsOptIn`.
//  · 판 1 서버는 need_opt_in 을 안 준다(§13-6 H) — 클라가 내 스위치로 판단하지 않으면 빈 전체 순위가 '아무도 없음' → `gomokuStoreJudgesOptInFromMySwitch`.
import Foundation
import Testing
@testable import check
@testable import CheckCore

private func sorted(_ value: some Encodable) throws -> [String: Any] {
    let data = try JSONEncoder().encode(value)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func rankText(_ object: [String: Any]) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
}

private let me = "00000000-0000-0000-0000-0000000000a1"
private let teamID = "AAAAAAAA-0000-0000-0000-00000000000B"
/// §13-7 `set_rank_visibility` 응답 — 판마다 그룹 · 전체 한 쌍.
private let switchedOn = #"{"status":"ok","rank":{"token":{"group":true,"global":false},"minigame":{"group":true,"global":false},"duel":{"group":true,"global":true}}}"#

private func okRanking(needOptIn: Bool?) -> [String: Any] {
    var body: [String: Any] = [
        "status": "ok", "server_now_ms": Date().timeIntervalSince1970 * 1000,
        "record_since_ms": NSNull(), "me": NSNull(), "rows": [] as [Any]
    ]
    if let needOptIn { body["need_opt_in"] = needOptIn }
    return body
}

@MainActor
private enum ScopeRetention { static var stores: [WorkTimerStore] = [] }

@MainActor
private func stubService(_ label: String, handler: @escaping GomokuStubProtocol.Handler) -> (SupabaseWorkService, String) {
    let host = "v0400-rank-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
    return (service, host)
}

@Suite("그룹 개편 · 순위 범위")
struct V0400DuelGroupRankScopeTests {
    @Test("legacy 본문은 지금 본문 그대로 {p_protocol} — 범위 키를 싣지 않는다")
    func legacyBodyIsTodaysBody() throws {
        let legacy = try sorted(DuelRankingRequest(protocolVersion: 2, query: .legacy))
        #expect(legacy.count == 1 && legacy["p_protocol"] as? Int == 2)
        let group = try sorted(DuelRankingRequest(protocolVersion: 1, query: .group(teamID: teamID)))
        #expect(group["p_scope"] as? String == "group" && group["p_team_id"] as? String == teamID.lowercased())
        let mine = try sorted(DuelRankingRequest(protocolVersion: 1, query: .group()))
        #expect(mine["p_scope"] as? String == "group" && mine["p_team_id"] == nil, "내 그룹 전부 = p_team_id 없음")
        let global = try sorted(DuelRankingRequest(protocolVersion: 1, query: DuelRankQuery(scope: .global, teamID: teamID)))
        #expect(global["p_scope"] as? String == "global" && global["p_team_id"] == nil, "전체 순위에는 그룹 id 가 뜻이 없다")
        #expect(DuelRankQuery.legacy.isLegacy && !DuelRankQuery.global.isLegacy)
    }

    @Test("need_opt_in — 원문 키 · 운영 디코더(카멜) · 없음(옛 서버) 셋 다")
    func needOptInBothDecoders() throws {
        let json = Data(rankText(okRanking(needOptIn: true)).utf8)
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        let viaService = try snake.decode(DuelScopedRanking<GomokuRankingResponse>.self, from: json)
        #expect(viaService.needOptIn == true && viaService.base.status == .ok)
        let plain = try JSONDecoder().decode(DuelScopedRanking<DuelQuickPhrasesResponse>.self, from: json)
        #expect(plain.needOptIn == true, "평범한 디코더 — 원문 키")
        let old = try snake.decode(DuelScopedRanking<GomokuRankingResponse>.self, from: Data(rankText(okRanking(needOptIn: nil)).utf8))
        #expect(old.needOptIn == nil, "옛 서버는 칸이 없다")
        let alk = try snake.decode(AlkkagiResponse.self, from: Data(#"{"status":"ok","protocol":2,"server_now_ms":1,"rows":[],"me":null,"need_opt_in":true}"#.utf8))
        #expect(alk.needOptIn == true && alk.ranking?.entries.isEmpty == true)
    }

    @MainActor
    @Test("일곱 게임 서비스 — legacy 는 지금 본문, 범위는 p_scope · p_team_id")
    func sevenGamesSendScope() async throws {
        let (service, host) = stubService("seven") { _, _, _ in
            GomokuStubProtocol.Reply(body: rankText(okRanking(needOptIn: true)))
        }
        _ = try await service.gomokuRanking(query: .legacy, accessToken: "t")
        _ = try await service.gomokuRanking(query: .global, accessToken: "t")
        _ = try await service.chessRanking(query: .group(teamID: teamID), accessToken: "t")
        _ = try await service.tetrisRanking(query: .global, accessToken: "t")
        _ = try await service.reversiRanking(query: .global, accessToken: "t")
        _ = try await service.crossyDuelRanking(query: .global, accessToken: "t")
        _ = try await service.rummyRanking(query: .group(), accessToken: "t")
        let mahjong = try await service.mahjongRanking(query: .global, accessToken: "t")
        #expect(mahjong.needOptIn == true)

        let gomoku = GomokuStubProtocol.calls(host: host, rpc: "gomoku_ranking").map(\.json)
        #expect(gomoku.count == 2)
        #expect(gomoku.first?.keys.sorted() == ["p_protocol"], "legacy = 옛 함수 그대로")
        #expect(gomoku.last?["p_scope"] as? String == "global")
        #expect(GomokuStubProtocol.calls(host: host, rpc: "chess_ranking").first?.json["p_team_id"] as? String == teamID.lowercased())
        for rpc in ["tetris_ranking", "reversi_ranking", "crossy_duel_ranking", "mahjong_ranking"] {
            let body = GomokuStubProtocol.calls(host: host, rpc: rpc).first?.json
            #expect(body?["p_scope"] as? String == "global" && body?["p_protocol"] as? Int == 1, "\(rpc)")
        }
        let rummy = GomokuStubProtocol.calls(host: host, rpc: "rummy_ranking").first?.json
        #expect(rummy?["p_scope"] as? String == "group" && rummy?["p_team_id"] == nil)
    }

    @Test("알까기 — .ranking 은 지금 본문, .rankingIn 은 범위 키를 더한다")
    func alkkagiParameters() throws {
        let legacy = try sorted(AlkkagiCall.ranking.parameters)
        #expect(legacy.keys.sorted() == ["p_protocol"])
        let scoped = try sorted(AlkkagiCall.rankingIn(.group(teamID: teamID)).parameters)
        #expect(scoped["p_scope"] as? String == "group" && scoped["p_team_id"] as? String == teamID.lowercased())
        #expect(AlkkagiCall.rankingIn(.global).rpcName == "alkkagi_ranking")
    }

    @MainActor
    @Test("오목 스토어 — 범위를 바꾸면 다시 읽고 need_opt_in 을 '켜면 보여요'로 든다", .gomokuDefaultsCleanup)
    func gomokuStoreSendsScopeAndReadsOptIn() async throws {
        let host = "v0400-rank-store-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { rpc, body, _ in
            guard rpc == "gomoku_ranking" else { return GomokuStubProtocol.Reply(body: "[]") }
            let optIn: Bool? = body.contains("global") ? true : nil
            return GomokuStubProtocol.Reply(body: rankText(okRanking(needOptIn: optIn)))
        }
        let service = SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
        let store = WorkTimerStore(
            service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
            defaults: GomokuTestDefaults.make("v0400-rank"), workspaceNotifications: nil)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: me)
        ScopeRetention.stores.append(store)
        let gomoku = store.gomoku
        gomoku.spectatorFeaturesEnabled = true
        gomoku.pollStepSeconds = 3_600

        await gomoku.loadRanking()
        #expect(!gomoku.needsRankOptIn)
        await gomoku.selectRankQuery(.global)
        #expect(gomoku.needsRankOptIn, "서버가 need_opt_in 을 실으면(더하기만) 그것도 본다 → 빈 목록 + 켜면 보여요")
        #expect(gomoku.ranking?.entries.isEmpty == true)
        await gomoku.selectRankQuery(.global)
        await gomoku.selectRankQuery(.group())
        #expect(!gomoku.needsRankOptIn)
        let bodies = GomokuStubProtocol.calls(host: host, rpc: "gomoku_ranking").map(\.json)
        #expect(bodies.count == 3, "같은 범위를 다시 고르면 다시 읽지 않는다")
        #expect(bodies.map { $0["p_scope"] as? String } == [nil, "global", "group"])
    }

    @MainActor
    @Test("오목 스토어 — 서버는 need_opt_in 을 안 준다(§13-6 H): 내 대결 전체 스위치로 '켜면 보여요' · 이 세션에서 켜면 사라진다",
          .gomokuDefaultsCleanup)
    func gomokuStoreJudgesOptInFromMySwitch() async throws {
        let host = "v0400-rank-judge-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            switch rpc {
            case "gomoku_ranking": return GomokuStubProtocol.Reply(body: rankText(okRanking(needOptIn: nil)))
            case "set_rank_visibility": return GomokuStubProtocol.Reply(body: switchedOn)
            default: return GomokuStubProtocol.Reply(body: "[]")
            }
        }
        let service = SupabaseWorkService(
            projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
        let store = WorkTimerStore(
            service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
            defaults: GomokuTestDefaults.make("v0400-rank-judge"), workspaceNotifications: nil)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: me)
        ScopeRetention.stores.append(store)
        let gomoku = store.gomoku
        gomoku.spectatorFeaturesEnabled = true
        gomoku.pollStepSeconds = 3_600
        gomoku.duelGroup.accountRank = { RankVisibility(duel: RankSwitchPair(group: true, global: false)) }

        await gomoku.selectRankQuery(.group())
        #expect(!gomoku.needsRankOptIn, "그룹 범위는 전체 스위치와 상관없다")
        await gomoku.selectRankQuery(.global)
        #expect(gomoku.needsRankOptIn, "전체 범위 + 내 전체 스위치 꺼짐 → 빈 목록을 '아무도 없음' 이 아니라 '켜면 보여요' 로")
        let response = try await DuelRankVisibility.set(scope: .global, on: true, host: store, noting: [gomoku.duelGroup])
        #expect(response.rank?.duel?.global == true)
        #expect(!gomoku.needsRankOptIn, "이 세션에서 켠 값이 계정 값보다 먼저다")
        let sent = GomokuStubProtocol.calls(host: host, rpc: "set_rank_visibility").first?.json
        #expect(sent?["p_board"] as? String == "duel" && sent?["p_scope"] as? String == "global" && sent?["p_on"] as? Bool == true)

        // 스위치를 모르면(옛 서버 · my_account 를 아직 안 읽음) 서버 칸만 본다 — 없으면 '켜면 보여요' 를 지어내지 않는다.
        let unknown = DuelGroupState()
        unknown.setRankQuery(.global)
        #expect(!unknown.needsRankOptIn)
    }

    @Test("대결 순위 스위치 — 공용 SetRankVisibilityRequest(p_board 'duel') · 응답은 §13-7 rank.duel 만 읽는다")
    @MainActor
    func rankVisibilityWire() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = try #require(try JSONSerialization.jsonObject(
            with: encoder.encode(SetRankVisibilityRequest(pBoard: .duel, pScope: .global, pOn: true))) as? [String: Any])
        #expect(body["p_board"] as? String == "duel" && body["p_scope"] as? String == "global" && body["p_on"] as? Bool == true)
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        let now = try snake.decode(SetRankVisibilityResponse.self, from: Data(switchedOn.utf8))
        #expect(now.status == .ok && now.rank?.duel == RankSwitchPair(group: true, global: true))
        let flat = try snake.decode(SetRankVisibilityResponse.self, from: Data(#"{"status":"ok","duel_rank_global":true}"#.utf8))
        #expect(flat.rank == nil, "평평한 옛 초안 꼴은 계약(§13-7)이 아니다")
        let state = DuelGroupState()
        state.noteRankVisibility(flat)
        #expect(state.duelRankSwitch == nil, "모르는 꼴이면 아무것도 바꾸지 않는다")
        state.noteRankVisibility(now)
        #expect(state.duelRankSwitch?.global == true)
    }

    @MainActor
    @Test("대결 순위 스위치 — 서비스 본문")
    func rankVisibilityService() async throws {
        let (service, host) = stubService("vis") { _, _, _ in
            GomokuStubProtocol.Reply(body: switchedOn)
        }
        let response = try await service.setDuelRankVisibility(scope: .global, on: true, accessToken: "t")
        #expect(response.status == .ok && response.rank?.duel?.global == true)
        let sent = GomokuStubProtocol.calls(host: host, rpc: "set_rank_visibility").first?.json
        #expect(sent?["p_board"] as? String == "duel" && sent?["p_on"] as? Bool == true)
    }
}
