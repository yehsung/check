import Foundation
import Testing
@testable import CheckCore

// 〔GGL §6-1 · 12-08〕 아잉 윷놀이 · 줄다리기 로비의 '이 게임 못 함' 사람 — 공용(CheckCore) 몫.
// 정본: `.claude/group-game-limit-1207/android-ggl-done.md` 끝 절 '12-08 윷놀이 · 줄다리기'(안드로이드 `TugYutGroupBlockTest` 로비 둘).
//  ① 줄다리기 · 윷놀이 `visibleUsers` — 못 하는 사람은 빼지 않고 맨 뒤(나머지 차례는 서버 그대로) · 차단한 사람은 그대로 뺀다.
//  ② 윷놀이 `canBeInvited` — 못 하는 사람 · 대결 중 · 업데이트 필요는 [부르기] 꺼짐, 칸이 없으면(꺼짐 · 옛 서버) 막지 않는다.
//  ③ 줄다리기 `canBeChallenged` 도 못 하는 사람을 막는다(이미 있던 판정 — 기준선과 함께 잰다).

@MainActor
@Suite struct YutTugGameBlocksCoreTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    private static func tugUser(_ id: String, blocked: Bool?) -> String {
        let flag = blocked.map { #","game_blocked":\#($0)"# } ?? ""
        return #"{"id":"\#(id)","display_name":"\#(id)","capable":true,"in_match":false,"focus_mode":false\#(flag)}"#
    }

    private static func yutUser(_ id: String, blocked: Bool?) -> String {
        let flag = blocked.map { #","game_blocked":\#($0)"# } ?? ""
        return #"{"user_id":"\#(id)","display_name":"\#(id)","capable":true,"in_match":false\#(flag)}"#
    }

    @Test("줄다리기 로비: 못 하는 사람은 맨 뒤(빼지 않음) · 나머지 차례는 서버 그대로 · 차단한 사람은 뺀다 · 신청 꺼짐")
    func tugBlockedLast() throws {
        let store = TugStore()
        let users = [Self.tugUser("a", blocked: true), Self.tugUser("b", blocked: nil), Self.tugUser("c", blocked: true),
                     Self.tugUser("d", blocked: false), Self.tugUser("e", blocked: nil)].joined(separator: ",")
        store.lobby = try Self.decode(TugLobbyResponse.self, #"{"status":"ok","users":[\#(users)]}"#)
        #expect(store.visibleUsers.map(\.id) == ["b", "d", "e", "a", "c"], "못 하는 사람이 맨 뒤가 아니거나 차례가 바뀌었다")
        store.hiddenPeerIDs = ["c", "b"]
        #expect(store.visibleUsers.map(\.id) == ["d", "e", "a"], "차단한 사람은 여전히 뺀다")
        let blocked = try #require(store.visibleUsers.last)
        #expect(blocked.gameBlocked == true && !blocked.canBeChallenged)
        #expect(store.visibleUsers.first?.canBeChallenged == true, "기준선: 칸이 false 면 신청할 수 있다")
        let legacy = try Self.decode(TugUserRow.self, Self.tugUser("x", blocked: nil))
        #expect(legacy.gameBlocked == nil && legacy.canBeChallenged, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
    }

    @Test("윷놀이 부르기 목록: 못 하는 사람은 맨 뒤 · 차단한 사람은 뺀다 · canBeInvited 는 못 함 · 대결 중 · 업데이트 필요에서 꺼진다")
    func yutBlockedLastAndInvite() throws {
        let store = YutStore()
        let users = [Self.yutUser("a", blocked: true), Self.yutUser("b", blocked: nil), Self.yutUser("c", blocked: false)].joined(separator: ",")
        store.lobby = try Self.decode(YutLobbyResponse.self, #"{"status":"ok","users":[\#(users)]}"#)
        #expect(store.visibleUsers.map(\.userId) == ["b", "c", "a"])
        store.hiddenPeerIDs = ["b"]
        #expect(store.visibleUsers.map(\.userId) == ["c", "a"])
        let blocked = try #require(store.visibleUsers.last)
        #expect(blocked.gameBlocked == true && !blocked.canBeInvited, "막힌 사람의 [부르기]가 켜져 있다")
        #expect(store.visibleUsers.first?.canBeInvited == true, "기준선: 막지 않은 사람은 부를 수 있다")
        var person = YutPerson(userId: "p", displayName: "p")
        #expect(person.canBeInvited, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
        person.inMatch = true
        #expect(!person.canBeInvited, "대결 중인 사람")
        person.inMatch = false
        person.capable = false
        #expect(!person.canBeInvited, "업데이트가 필요한 사람")
    }
}
