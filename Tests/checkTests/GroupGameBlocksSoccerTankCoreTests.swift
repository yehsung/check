import Foundation
import Testing
@testable import CheckCore

// 〔GGL · 박치기 축구 · 탱크〕 공용 코어 두 게임 몫 — 임시 자리(GroupGameBlock · GroupGameBlockTank)를 진짜 GGL 코어
// (`GameBlockKey.bumpSoccer` · `GameBlockKey.tank` · `GameBlockText` · `GameBlocks` · `GameBlockHook`)로 바꾼 뒤의 값을 잰다.
// 대표 결재 #d_ln8ChyZNC6hy(두 게임을 언덕처럼 세 판에 같이). 계약 CONTRACT-GGL §2 키 · §4-1 거절 두 이름 · §4-3 하던 판 · §6-1 로비.
// 언덕 몫(GroupGameBlocksHillCoreTests)과 같은 꼴. 서버 값 칸 이름은 축구 서버 초안(20261206125530_bump_soccer.sql) 그대로.
//
// ★ 이 파일은 **혼자 선다** — 맥 0.4.6 이 이 커밋을 cherry-pick 하므로 맥 축구 가지에도 있는 도우미(V04xxBumpSoccerDuelSupport)만 쓴다.
// ★ 기권 단추 규칙(12-08 · 세 기기 같은 식): 다시 켠 앱이 `lost_state` 기권 답을 기다리는 동안 · `final_sent` 로 결과를 기다리는 동안
//   [기권]은 꺼진다(`canResign` 거짓 — 가운데 카드 '결과 확인 중…'과 같은 값 `BumpSoccerDuelText.awaitsResult`).

private func sgbDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 로비 견본 — 사람 넷(가운데 둘이 막힘일 수 있다). `blockedField` = nil 이면 칸 없음(스위치 꺼짐 · 옛 서버).
private func sgbLobby(blockedField: String?) -> String {
    let field = blockedField.map { #", "game_blocked": \#($0)"# } ?? ""
    return #"""
    {"status": "ok", "server_now_ms": 1800000000000, "stakes": [0], "engine_version": 1, "net_protocol": 1,
     "me": {"ruby_balance": 50, "wins": 0, "losses": 0, "draws": 0, "incoming": [], "outgoing": null, "dispute_hold": false},
     "users": [
       {"id": "u1", "display_name": "하나", "capable": true, "in_match": false},
       {"id": "u2", "display_name": "둘", "capable": true, "in_match": false\#(field)},
       {"id": "u3", "display_name": "셋", "capable": true, "in_match": false\#(field)},
       {"id": "u4", "display_name": "넷", "capable": true, "in_match": false}
     ]}
    """#
}

private func sgbSoma(_ key: String = GameBlockKey.bumpSoccer) -> GameBlocks {
    GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [key])])
}

@MainActor
@Suite("GGL × 박치기 축구 · 탱크 — 공용 코어", .serialized)
struct GroupGameBlocksSoccerTankCoreTests {
    @Test("글표 — game_blocked 는 공용 이름 없는 글 · 상대 막힘 · 로비 '이 게임 못 함' · 대기방 room_gone 사유도 같은 글(새 글 없음)")
    func textTable() {
        #expect(BumpSoccerDuelStatus(rawValue: "game_blocked") == .gameBlocked)
        #expect(BumpSoccerDuelStatus(rawValue: "target_game_blocked") == .targetGameBlocked)
        #expect(BumpSoccerDuelText.status(.gameBlocked) == GameBlockText.blockedFallback)
        #expect(BumpSoccerDuelText.status(.targetGameBlocked) == GameBlockText.targetBlocked)
        #expect(BumpSoccerDuelText.targetGameBlocked == GameBlockText.targetBlocked)
        #expect(BumpSoccerDuelText.cannotPlay == GameBlockText.lobbyUserBlocked)
        #expect(BumpSoccerDuelText.roomGoneReason("game_blocked") == GameBlockText.blockedFallback)
        #expect(BumpSoccerDuelText.roomGoneReason("target_game_blocked") == GameBlockText.targetBlocked)
        // 키(§2 — 영문 고정): 판 · 방 · 미션 이름이 접혀 같은 키가 된다.
        #expect(GameBlockKey.bumpSoccer == "bump_soccer")
        #expect(DuelRoomGame.bumpSoccer.rawValue == GameBlockKey.bumpSoccer)
        #expect(MiniGameKind.hill.rawValue == GameBlockKey.hill)
        #expect(GameBlockKey.keyOf("daily_bump_soccer") == GameBlockKey.bumpSoccer)
        #expect(GameBlockKey.name(GameBlockKey.bumpSoccer) == "박치기 축구")
        // 12-18: 탱크 1:1 이 생겨 고를 수 있는 키(#d_n2D4WxXkAbNo).
        #expect(GameBlockKey.name(MiniGameKind.tank.rawValue) == "아잉 탱크")
    }

    @Test("로비 사람 값 — 칸 없음 = 막지 않음(지금과 같다) · 참이면 신청 판정에서 뺌 · 이상한 값은 그 칸만 버림")
    func lobbyUserDecode() throws {
        let off = try sgbDecode(BumpSoccerDuelUserRow.self, #"{"id": "u1", "capable": true, "in_match": false}"#)
        #expect(off.gameBlocked == nil && !off.isGameBlocked && off.canBeChallenged)
        let on = try sgbDecode(BumpSoccerDuelUserRow.self, #"{"id": "u1", "capable": true, "platform": "ios", "game_blocked": true}"#)
        #expect(on.isGameBlocked && !on.canBeChallenged && on.platform == "ios")
        let odd = try sgbDecode(BumpSoccerDuelUserRow.self, #"{"id": "u1", "display_name": "하나", "capable": true, "game_blocked": "yes"}"#)
        #expect(odd.gameBlocked == nil && odd.canBeChallenged && odd.displayName == "하나", "이상한 game_blocked 값이 사람 줄을 버렸다")
        let lobby = try sgbDecode(BumpSoccerDuelLobbyResponse.self, sgbLobby(blockedField: #""yes""#))
        #expect(lobby.users?.count == 4, "이상한 game_blocked 값 하나가 로비 전체를 버렸다")
    }

    @Test("로비 — 막힌 사람은 빼지 않고 맨 뒤 · 나머지 차례는 서버 그대로 · 꺼짐(칸 없음)이면 서버 차례 그대로")
    func lobbyOrder() throws {
        let store = BumpSoccerDuelStore()
        store.lobby = try sgbDecode(BumpSoccerDuelLobbyResponse.self, sgbLobby(blockedField: nil))
        #expect(store.visibleUsers.map(\.id) == ["u1", "u2", "u3", "u4"], "꺼짐인데 차례가 바뀌었다")
        #expect(store.visibleUsers.allSatisfy { $0.canBeChallenged })
        store.lobby = try sgbDecode(BumpSoccerDuelLobbyResponse.self, sgbLobby(blockedField: "true"))
        #expect(store.visibleUsers.map(\.id) == ["u1", "u4", "u2", "u3"], "막힌 사람이 맨 뒤가 아니다 — \(store.visibleUsers.map(\.id))")
        #expect(store.visibleUsers.filter(\.canBeChallenged).map(\.id) == ["u1", "u4"])
        store.hiddenPeerIDs = ["u2"]
        #expect(store.visibleUsers.map(\.id) == ["u1", "u4", "u3"], "차단 거르기가 사라졌다")
    }

    @Test("거절 고리 — 신청 game_blocked(같은 그룹 사람끼리) → 그룹 이름 까닭 + team_mine 다시 읽기 · 옛 target 도 같은 글 · 고리 없으면 이름 없는 글")
    func challengeRefusals() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserA, label: "sgb-ch")
        await a.refreshDoor(force: true)
        server.setChallengeRefusal("game_blocked")
        await a.challenge(userID: bsdUserB)
        #expect(a.notice == GameBlockText.blockedFallback, "고리 없는 배선의 글 — \(a.notice ?? "nil")")
        let rereads = BSDBox(0)
        a.gameBlockHook = GameBlockHook(blocks: { sgbSoma() }, onRefusal: { rereads.value += 1 })
        await a.challenge(userID: bsdUserB)
        #expect(a.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요" && rereads.value == 1, "\(a.notice ?? "nil") · 다시 읽기 \(rereads.value)")
        server.setChallengeRefusal("target_game_blocked")
        await a.challenge(userID: bsdUserB)
        #expect(a.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요" && rereads.value == 2, "v2 — 옛 이름도 같은 쌍 판정 글")
        a.reset()
    }

    @Test("받은 신청 — 수락이 game_blocked 면 그 카드에 까닭(거절만) · 거절 · 다른 신청 · 옛 target 은 카드에 안 남김 · 로그아웃이면 지움")
    func incomingAcceptBlocked() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserA, label: "sgb-ia")
        let (b, _, hostB) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserB, label: "sgb-ib")
        await a.refreshDoor(force: true)
        await b.refreshDoor(force: true)
        await a.loadLobby(users: true)
        await a.challenge(userID: bsdUserB)
        await b.loadLobby(users: true)
        let invite = try #require(b.visibleInvites.first, "B 에게 받은 신청이 안 섰다")
        #expect(b.inviteBlockReason(invite.matchId) == nil, "★ 기준선: 수락 전에는 까닭이 없다")
        let refusal = BSDBox("target_game_blocked")
        GomokuStubProtocol.register(host: hostB) { [server] rpc, body, _ in
            if rpc == "bump_soccer_respond" {
                return GomokuStubProtocol.Reply(body: #"{"status": "\#(refusal.value)", "server_now_ms": 1800000000000}"#)
            }
            return server.handle(caller: bsdUserB, rpc: rpc, body: body)
        }
        b.gameBlockHook = GameBlockHook(blocks: { sgbSoma() })
        await b.respond(matchID: invite.matchId, accept: true)
        #expect(b.inviteBlockReason(invite.matchId) == nil && b.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요",
                "옛 target 이름은 카드를 잠그지 않는다(안내줄 한 줄)")
        refusal.value = "game_blocked"
        await b.respond(matchID: invite.matchId, accept: false)
        #expect(b.inviteBlockReason(invite.matchId) == nil, "거절인데 카드를 잠갔다")
        await b.respond(matchID: invite.matchId.uppercased(), accept: true)
        #expect(b.inviteBlockReason(invite.matchId) == "소마 그룹 사람끼리는 할 수 없는 게임이에요", "\(b.inviteBlockReason(invite.matchId) ?? "nil")")
        #expect(b.notice == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(b.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ee") == nil, "다른 신청까지 잠갔다")
        b.gameBlockHook = nil
        #expect(b.inviteBlockReason(invite.matchId) == GameBlockText.blockedFallback, "고리가 없으면 이름 없는 글")
        b.reset()
        #expect(b.blockedInviteIDs.isEmpty, "로그아웃 뒤에도 앞 계정의 막힌 신청이 남았다")
        a.reset()
    }

    @Test("탱크 · 혼자뿐인 게임은 v2 에서 막지 않는다 — tank 만 고른 그룹은 막은 것 없는 그룹(정규화에서 빠짐)")
    func tankNotBlockable() {
        #expect(GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [MiniGameKind.tank.rawValue])]) != .none, "12-18: 탱크 1:1 이 생겨 tank 는 막을 수 있는 키")
        #expect(GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: ["flappy", "timing_bar"])]) == .none)
        #expect(sgbSoma().blockingGroupNames(MiniGameKind.tank.rawValue).isEmpty, "축구 막힘이 탱크에 번졌다")
    }

    @Test("기권 단추 — lost_state 기권 답을 기다리는 동안 · final_sent 로 결과를 기다리는 동안 꺼짐(가운데 카드와 같은 값) · 기준선: 진행 판은 켜짐")
    func resignButtonWhileAwaitingResult() {
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "5ccee000-0000-4000-8000-00000000b0b0")
        m.opponentName = "받는사람"
        store.match = m
        #expect(store.canResign, "★ 기준선: 진행 판에 기권 단추가 없다")
        #expect(BumpSoccerDuelText.waitingLine(store.match) != BumpSoccerDuelText.resultChecking)
        // 다시 켠 앱이 lost_state 기권을 냈다(답 전).
        store.match?.lostStateResignSent = true
        #expect(BumpSoccerDuelText.waitingLine(store.match) == BumpSoccerDuelText.resultChecking)
        #expect(BumpSoccerDuelText.waitingSubline(store.match) == BumpSoccerDuelText.resultSoon)
        #expect(!store.canResign, "'결과 확인 중…' 카드 아래 [기권]이 켜져 있다")
        // 기권 답이 final_sent — 결과 폴링 동안.
        store.match?.lostStateResignSent = false
        store.match?.meFinalSent = true
        #expect(BumpSoccerDuelText.waitingLine(store.match) == BumpSoccerDuelText.resultChecking && !store.canResign)
        // 끝난 판 · 다른 기기 판은 전과 같이 꺼짐.
        store.match?.meFinalSent = false
        store.match?.otherDevice = true
        #expect(!store.canResign)
        store.match?.otherDevice = false
        #expect(store.canResign)
        store.match?.isFinished = true
        #expect(!store.canResign)
    }

    @Test("꺼짐 — 칸 · 거절이 없으면 로비 차례 · 신청 판정 · 받은 신청 카드가 지금과 같다(고리가 꺼짐 값을 읽어도)")
    func switchOffSameAsNow() throws {
        let store = BumpSoccerDuelStore()
        store.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: false, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.bumpSoccer])])
        })
        store.lobby = try sgbDecode(BumpSoccerDuelLobbyResponse.self, sgbLobby(blockedField: nil))
        #expect(store.visibleUsers.map(\.id) == ["u1", "u2", "u3", "u4"] && store.visibleUsers.allSatisfy { $0.canBeChallenged })
        #expect(store.blockedInviteIDs.isEmpty && store.inviteBlockReason("x") == nil)
        #expect(store.statusNotice(.invalid) == BumpSoccerDuelText.status(.invalid), "다른 거절 글이 고리에서 바뀌었다")
        #expect(store.statusNotice(.ok) == nil)
    }
}
