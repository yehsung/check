import Foundation
import Testing
@testable import CheckCore
@testable import CheckMobileKit

// 〔GGL · 언덕 드라이브〕 공용 코어 언덕 몫 — 거절 어휘 둘 · 글표 · 거절 고리 · 로비 사람 값(맨 뒤 · 신청 판정) · 그룹 범위 순위 blocked ·
// 받은 신청 수락이 막힘이면 그 카드 까닭. 585fb668 · c6d0dff8 이 다른 1:1 스토어에 한 꼴 그대로(맥 0.4.6 도 이 커밋을 가져간다).
// 서버 값은 언덕 서버 초안(20261206125522_hill_duel.sql — hill_duel_challenge · respond · lobby · ranking)의 칸 이름 그대로 손으로 쓴 견본.

// ★ 이 파일은 **혼자 선다** — 맥 0.4.6 이 이 커밋만 cherry-pick 하므로 폰 언덕 시험 도우미(V1024HillDuelSupport)에 기대지 않는다.
//   쓰는 것은 두 줄기에 다 있는 GamesStubServer · BaseStub · MobileStubURLProtocol 뿐.

private let hgbMe = "00000000-0000-4000-8000-000000000001"
private let hgbPeer = "00000000-0000-4000-8000-000000000002"
private let hgbOther = "00000000-0000-4000-8000-000000000003"
private let hgbThird = "00000000-0000-4000-8000-000000000004"
private let hgbInvite = "dddddddd-0000-4000-8000-0000000000dd"

private func hgbDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

private func hgbAction(_ status: String) -> String { #"{"status": "\#(status)", "server_now_ms": 1800000000000}"# }

/// 시험 호스트(코어 `HillDuelStoreHost` = `GomokuStoreHost`).
@MainActor
private final class HGBHost: GomokuStoreHost {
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

@MainActor private enum HGBRetention { static var hosts: [HGBHost] = [] }

/// 스텁 서버 + 진짜 코어 스토어(시계 · 주기는 멈춰 둔다 — 시험이 부르는 것만 나간다).
@MainActor
private func hgbMake(_ label: String) -> (HillDuelStore, GamesStubServer) {
    let server = GamesStubServer(label: "hill-ggl-\(label)")
    let owner = HGBHost(service: BaseStub.makeService(host: server.host), userID: hgbMe)
    HGBRetention.hosts.append(owner)
    let store = HillDuelStore()
    store.attach(host: owner)
    store.clock = { Date(timeIntervalSince1970: 1_800_000_000) }
    store.uptime = { 5_000 }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.doorRPCName = HillDuelWire.iosDoorRPC
    store.appBuild = { 1 }
    store.makeFrameChannel = { nil }
    return (store, server)
}

private func hgbUsersLobby(blockedField: String? = nil) -> String {
    // 셋째 사람(가운데)만 `game_blocked` 칸을 받는다 — nil 이면 칸 자체가 없다(스위치 꺼짐 · 옛 서버 = 지금 바이트).
    let mark = blockedField.map { ", \"game_blocked\": \($0)" } ?? ""
    return """
    {"status": "ok", "server_now_ms": 1800000000000, "stakes": [3, 5, 10], "goal_m": 1000, "limit_s": 180,
     "terrain_version": 2, "physics_version": 2,
     "me": {"ruby_balance": 50, "wins": 1, "losses": 0, "draws": 0, "active_match_id": null, "incoming": [], "outgoing": null},
     "users": [
       {"id": "\(hgbPeer)", "display_name": "구름빵", "capable": true, "in_match": false, "focus_mode": false},
       {"id": "\(hgbOther)", "display_name": "소금빵", "capable": true, "in_match": false, "focus_mode": false\(mark)},
       {"id": "\(hgbThird)", "display_name": "초코칩", "capable": true, "in_match": false, "focus_mode": false}]}
    """
}

private func hgbSoma() -> GameBlocks {
    .of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.hill])])
}

@Suite("그룹 게임 잠그기 — 언덕 드라이브 공용 코어(어휘 · 로비 · 순위 선)")
struct GroupGameBlocksHillWireTests {
    @Test("거절 어휘 둘 — unknown 바로 앞 · 글표는 GameBlockText(모르는 값은 그대로 unknown)")
    func statusVocabulary() throws {
        let all = HillDuelRPCStatus.allCases
        // 〔게임 스위치 12-12〕 `game_off` 가 GGL 둘 뒤 · unknown 앞에 들어왔다(계약 CONTRACT-game-switch §4 — 서버도 game_off 를 game_blocked 보다 먼저 본다).
        #expect(Array(all.suffix(4)) == [.gameBlocked, .targetGameBlocked, .gameOff, .unknown])
        #expect(try hgbDecode(HillDuelActionResponse.self, #"{"status":"game_blocked"}"#).status == .gameBlocked)
        #expect(try hgbDecode(HillDuelActionResponse.self, #"{"status":"target_game_blocked"}"#).status == .targetGameBlocked)
        #expect(try hgbDecode(HillDuelActionResponse.self, #"{"status":"team_game_nope"}"#).status == .unknown)
        #expect(HillDuelNoticeText.status(.gameBlocked) == GameBlockText.blockedFallback)
        #expect(HillDuelNoticeText.status(.targetGameBlocked) == GameBlockText.targetBlocked)
        #expect(HillDuelNoticeText.status(.gameBlocked) == "같은 그룹 사람끼리는 할 수 없는 게임이에요", "v2 — 쌍 판정 글 하나")
    }

    @Test("로비 사람 값 — 칸 없음 = 막지 않음(지금과 같다) · 참이면 신청 판정에서 뺌 · 이상한 값은 그 칸만 버림")
    func lobbyUserDecode() throws {
        let off = try hgbDecode(HillDuelLobbyResponse.self, hgbUsersLobby())
        #expect(off.users?.map(\.gameBlocked) == [nil, nil, nil])
        #expect(off.users?.allSatisfy { $0.canBeChallenged } == true, "꺼짐(칸 없음)은 지금과 같다")
        let on = try hgbDecode(HillDuelLobbyResponse.self, hgbUsersLobby(blockedField: "true"))
        #expect(on.users?.map(\.isGameBlocked) == [false, true, false])
        #expect(on.users?.map(\.canBeChallenged) == [true, false, true])
        let odd = try hgbDecode(HillDuelLobbyResponse.self, hgbUsersLobby(blockedField: "\"yes\""))
        #expect(odd.users?.count == 3, "이상한 칸 하나로 로비 전체를 버렸다")
        #expect(odd.users?[1].gameBlocked == nil && odd.users?[1].canBeChallenged == true)
        #expect(odd.users?[1].displayName == "소금빵" && odd.users?[1].capable == true, "다른 칸은 전과 같이 읽는다")
    }

    @Test("그룹 범위 순위 — blocked 칸이 있으면 읽고(빈 줄) · 없으면 nil(지금과 같다)")
    func rankingBlocked() throws {
        let blocked = try hgbDecode(HillDuelRankingResponse.self,
                                    #"{"blocked": true, "status": "ok", "server_now_ms": 1, "rows": [], "me": {"rank": null, "wins": 1}}"#)
        #expect(blocked.blocked == true && blocked.rows == [])
        let open = try hgbDecode(HillDuelRankingResponse.self, #"{"status": "ok", "server_now_ms": 1, "rows": []}"#)
        #expect(open.blocked == nil)
    }
}

@MainActor
@Suite("그룹 게임 잠그기 — 언덕 1:1 스토어(고리 · 맨 뒤 · 받은 신청 까닭)", .serialized)
struct GroupGameBlocksHillStoreTests {
    @Test("로비 — 막힌 사람은 빼지 않고 맨 뒤 · 나머지 차례는 서버 그대로 · 꺼짐이면 서버 차례 그대로")
    func lobbyOrder() async throws {
        let (store, server) = hgbMake("ggl-order")
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        await store.applyLobby(try hgbDecode(HillDuelLobbyResponse.self, hgbUsersLobby()), users: true)
        #expect(store.visibleUsers.map(\.id) == [hgbPeer, hgbOther, hgbThird], "꺼짐은 지금과 같다")
        await store.applyLobby(try hgbDecode(HillDuelLobbyResponse.self, hgbUsersLobby(blockedField: "true")), users: true)
        #expect(store.visibleUsers.map(\.id) == [hgbPeer, hgbThird, hgbOther])
        #expect(store.visibleUsers.last?.canBeChallenged == false)
        store.hiddenPeerIDs = [hgbOther]
        #expect(store.visibleUsers.map(\.id) == [hgbPeer, hgbThird], "차단한 사람은 여전히 뺀다")
    }

    @Test("거절 고리 — 신청이 game_blocked(같은 그룹 사람끼리)면 그룹 이름 까닭 + team_mine 다시 읽기 · 옛 target 도 같은 글 · 고리 없으면 이름 없는 글")
    func challengeRefusals() async throws {
        let (store, server) = hgbMake("ggl-challenge")
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_challenge", json: hgbAction("game_blocked"))
        await store.challenge(userID: hgbPeer)
        #expect(store.notice == GameBlockText.blockedFallback, "고리가 없으면 이름 없는 글 그대로(꺼짐 · 맥 조립 전)")

        var reloads = 0
        store.gameBlockHook = GameBlockHook(blocks: { hgbSoma() }, onRefusal: { reloads += 1 })
        await store.challenge(userID: hgbPeer)
        #expect(store.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(reloads == 1, "거절을 받고 team_mine 을 다시 읽지 않았다")

        // v2 서버는 target_game_blocked 를 보내지 않는다 — 와도 같은 쌍 판정 글(이름 붙음).
        server.setDefault("hill_duel_challenge", json: hgbAction("target_game_blocked"))
        await store.challenge(userID: hgbPeer)
        #expect(store.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(reloads == 2)

        server.setDefault("hill_duel_challenge", json: hgbAction("busy"))
        await store.challenge(userID: hgbPeer)
        #expect(store.notice == "지금 다른 대결 중이에요", "다른 글은 그대로")
        #expect(reloads == 2)
    }

    @Test("받은 신청 — 수락이 game_blocked 면 그 카드에 까닭(거절만) · 거절 · 다른 신청 · 옛 target 은 카드에 안 남김 · 로그아웃이면 지움")
    func incomingAcceptBlocked() async throws {
        let (store, server) = hgbMake("ggl-incoming")
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_lobby", json: hgbUsersLobby())
        server.setDefault("hill_duel_respond", json: hgbAction("target_game_blocked"))
        await store.respond(matchID: hgbInvite, accept: true)
        #expect(store.inviteBlockReason(hgbInvite) == nil, "상대 막힘은 카드에 남기지 않는다(안내줄 한 줄)")
        #expect(store.notice == GameBlockText.targetBlocked)

        server.setDefault("hill_duel_respond", json: hgbAction("game_blocked"))
        await store.respond(matchID: hgbInvite, accept: false)
        #expect(store.inviteBlockReason(hgbInvite) == nil, "거절은 수락이 아니다")
        await store.respond(matchID: hgbInvite.uppercased(), accept: true)
        #expect(store.inviteBlockReason(hgbInvite) == GameBlockText.blockedFallback, "고리 없으면 이름 없는 글")
        #expect(store.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ee") == nil, "다른 신청까지 막았다")

        var reloads = 0
        store.gameBlockHook = GameBlockHook(blocks: { hgbSoma() }, onRefusal: { reloads += 1 })
        #expect(store.inviteBlockReason(hgbInvite) == "소마 그룹 사람끼리는 할 수 없는 게임이에요", "team_mine 을 읽은 뒤엔 이름 붙은 까닭")
        #expect(reloads == 0, "카드 글을 읽는 것은 다시 읽기가 아니다")
        store.reset()
        #expect(store.inviteBlockReason(hgbInvite) == nil, "로그아웃 뒤 남았다")
    }

    @Test("꺼짐 — 칸 · 거절이 없으면 받은 신청 카드 · 로비 · 안내줄이 지금과 같다")
    func switchOffSameAsNow() async throws {
        let (store, server) = hgbMake("ggl-off")
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        var reloads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onRefusal: { reloads += 1 })
        server.setDefault("hill_duel_lobby", json: hgbUsersLobby())
        server.setDefault("hill_duel_respond", json: hgbAction("expired"))
        await store.respond(matchID: hgbInvite, accept: true)
        #expect(store.notice == "신청이 만료됐어요")
        #expect(store.inviteBlockReason(hgbInvite) == nil)
        #expect(store.blockedInviteIDs.isEmpty)
        #expect(store.visibleUsers.map(\.id) == [hgbPeer, hgbOther, hgbThird])
        #expect(store.visibleUsers.allSatisfy { $0.canBeChallenged })
        #expect(reloads == 0, "꺼짐인데 team_mine 을 다시 읽었다")
    }
}
