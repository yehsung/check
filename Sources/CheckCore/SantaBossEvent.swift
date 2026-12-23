import Foundation

// MARK: - 산타 보스전(12-21 · 대표 #d_xIXSZZGqxebN 3D 영화 화풍 → #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기")
//
// 산타 아잉이를 눈덩이로 잡으면 내 캐릭터가 되는 기간 행사(나오는 날부터 2주 — #d_DpwmR6IZAUPr). 게임은 세 기기가 **같은 HTML 한 벌**
// (`santa-boss.html` — 그림 내장 · 외부 요청 0)을 웹뷰로 띄우고, 서버 호출 · 표(token)는 앱이 쥔다. 약속 전문은
// `.claude/xmas-game-1221/santa-web/BRIDGE.md`, 서버는 `xmas-aing/santa-boss-1221/README-1221.md` '앱 약속'.
//
// 이 파일(공용 코어 — 맥 · 아이폰)이 지키는 것:
//  ① RPC 셋 — `event_boss_state` · `event_boss_start` · `event_boss_clear`(모두 p_key · p_protocol). 응답은 너그럽게 읽는다(모르는 낱말 = net).
//  ② 입구 판정 — state 'open' ∧ off false ∧ needs_update false ∧ 게임 스위치에 `santa_boss` 없음.
//  ③ 다리 글(웹 ↔ 앱 JSON) — 순수 함수. 웹은 표를 모른다.
//  ④ 'M월 D일까지' — ends_at 을 KST 로(00:00 정각이면 하루 앞 날짜).

/// 세 기기 같은 글자(바꾸면 세 기기를 같이 바꾼다).
package enum SantaBossCopy {
    package static let title = "산타 보스전"
    package static let subtitle = "잡으면 내 캐릭터가 돼요"
    package static let subtitleOwned = "이미 잡았어요"
    package static let play = "도전"
    /// 맥 팝오버 오른쪽 줄의 칸 이름(64pt 칸이라 짧게).
    package static let railLabel = "산타"
    /// 잠긴 산타 칸(능력 번호 15 — 상점 · 고르기) 자물쇠 옆 짧은 줄 · 누를 때 안내.
    package static let lockedCaption = "산타 보스전"
    package static let lockedHint = "산타 보스를 잡으면 받아요"
    /// 잡은 뒤 안내줄(맥 미션 안내줄 · 폰 토스트).
    package static func received(name: String) -> String { "\(name)를 잡았어요! 이제 내 캐릭터예요" }
}

package enum SantaBoss {
    /// 서버 행사 키(`event_boss_defs.key`).
    package static let eventKey = "xmas2026_santa"
    /// 잡으면 받는 캐릭터.
    package static let characterID = CharacterCatalog.santaAingID
    /// 앱 번들 안 게임 파일 이름(확장자 html).
    package static let resourceName = "santa-boss"
    /// 웹 → 앱 메시지 통로 이름(맥 · 아이폰 `WKScriptMessageHandler`).
    package static let messageHandlerName = "santa"
    /// 잡기 망 오류 때 같은 표로 다시 보내는 간격(초) — 두 번.
    package static let clearRetryDelays: [Double] = [1, 3]
}

/// `event_boss_state` · `start` · `clear` 응답의 상태 부분.
package struct SantaBossState: Equatable, Sendable {
    package enum Phase: String, Sendable { case none, soon, open, ended }
    package var phase: Phase
    package var off: Bool
    package var characterID: String
    package var startsAt: Date?
    package var endsAt: Date?
    package var owned: Bool
    package var tries: Int
    package var needsUpdate: Bool
    package var serverNow: Date?

    package init(phase: Phase, off: Bool = false, characterID: String = SantaBoss.characterID, startsAt: Date? = nil, endsAt: Date? = nil,
                 owned: Bool = false, tries: Int = 0, needsUpdate: Bool = false, serverNow: Date? = nil) {
        self.phase = phase
        self.off = off
        self.characterID = characterID
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.owned = owned
        self.tries = tries
        self.needsUpdate = needsUpdate
        self.serverNow = serverNow
    }

    /// 입구를 세우는가(서버 상태만 — 게임 스위치는 `isEntryOpen(switchOff:)`).
    package var isOpen: Bool { phase == .open && !off && !needsUpdate }

    /// 입구 판정(BRIDGE §4-3): 서버 상태 open ∧ off 아님 ∧ 업데이트 필요 아님 ∧ 게임 스위치에 santa_boss 없음.
    package func isEntryOpen(switchOff: Set<GameSwitchKey>) -> Bool {
        isOpen && !switchOff.contains(.santaBoss)
    }
}

/// 응답 한 통(상태 + 이 호출의 결과 낱말 + 시작 표).
package struct SantaBossResponse: Equatable, Sendable {
    package var status: String
    package var state: SantaBossState
    package var token: String?
    package var claimedCharacterIDs: [String]

    package init(status: String, state: SantaBossState, token: String? = nil, claimedCharacterIDs: [String] = []) {
        self.status = status
        self.state = state
        self.token = token
        self.claimedCharacterIDs = claimedCharacterIDs
    }
}

package enum SantaBossWire {
    /// 서버 응답 JSON(최상위 객체)을 읽는다. 객체가 아니면 nil. 칸이 없거나 모양이 틀리면 안전한 쪽(없음 · 꺼짐 아님 · 0)으로.
    package static func parse(_ data: Data) -> SantaBossResponse? {
        guard let object = try? JSONSerialization.jsonObject(with: data), let o = object as? [String: Any] else { return nil }
        return parse(object: o)
    }

    package static func parse(object o: [String: Any]) -> SantaBossResponse {
        let phase = (o["state"] as? String).flatMap(SantaBossState.Phase.init(rawValue:)) ?? .none
        let state = SantaBossState(
            phase: phase,
            off: (o["off"] as? Bool) ?? false,
            characterID: (o["character_id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? SantaBoss.characterID,
            startsAt: date(o["starts_at"] as? String),
            endsAt: date(o["ends_at"] as? String),
            owned: (o["owned"] as? Bool) ?? false,
            tries: int(o["tries"]) ?? 0,
            needsUpdate: (o["needs_update"] as? Bool) ?? false,
            serverNow: date(o["server_now"] as? String)
        )
        let claimed = (o["claimed_now"] as? [[String: Any]] ?? []).compactMap { $0["character_id"] as? String }.filter { !$0.isEmpty }
        let token = (o["token"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return SantaBossResponse(status: (o["status"] as? String) ?? "", state: state, token: token, claimedCharacterIDs: claimed)
    }

    static func int(_ any: Any?) -> Int? {
        if let n = any as? Int { return n }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    /// "2026-12-24T18:00:00+09:00" · "…T18:00:00.123+09:00" 둘 다.
    package static func date(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let parsed = plain.date(from: raw) { return parsed }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: raw)
    }

    /// 시작 실패 낱말 → 웹에 넘길 낱말(웹이 아는 넷 + net). 모르는 낱말은 net.
    package static func startFailureStatus(_ status: String) -> String {
        ["not_open", "closed", "game_off", "needs_update"].contains(status) ? status : "net"
    }

    /// 잡기 낱말 → 웹에 넘길 낱말(서버 낱말 그대로 · 빈 글은 net).
    package static func clearStatus(_ status: String) -> String {
        let known = ["ok", "already", "bad_token", "too_fast", "expired", "closed", "hidden", "not_open", "needs_update"]
        return known.contains(status) ? status : "net"
    }

    /// 'M월 D일까지'(KST). 끝 시각이 00:00 정각이면 그 앞날까지다(1월 5일 00:00 → '1월 4일까지').
    package static func untilLabel(endsAt: Date?) -> String {
        guard let endsAt else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        let parts = calendar.dateComponents([.hour, .minute, .second], from: endsAt)
        let midnight = parts.hour == 0 && parts.minute == 0 && parts.second == 0
        let day = midnight ? endsAt.addingTimeInterval(-1) : endsAt
        let md = calendar.dateComponents([.month, .day], from: day)
        guard let m = md.month, let d = md.day else { return "" }
        return "\(m)월 \(d)일까지"
    }
}

// MARK: - 다리(웹 ↔ 앱) — BRIDGE.md §3

package enum SantaBossBridge {
    /// 웹 → 앱.
    package enum Inbound: Equatable, Sendable {
        case ready
        case start(req: Int)
        case clear(stats: [String: Int])
        case close
    }

    /// 웹이 보낸 글 한 줄 → 메시지. 모르는 글은 nil(무시).
    package static func parse(_ text: String) -> Inbound? {
        guard let data = text.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let t = o["t"] as? String else { return nil }
        switch t {
        case "ready": return .ready
        case "close": return .close
        case "start": return .start(req: SantaBossWire.int(o["req"]) ?? 0)
        case "clear":
            var stats: [String: Int] = [:]
            for (k, v) in (o["stats"] as? [String: Any]) ?? [:] where ["hits", "shots", "hearts", "client_ms"].contains(k) {
                if let n = SantaBossWire.int(v) { stats[k] = max(0, min(n, 100_000_000)) }
            }
            return .clear(stats: stats)
        default: return nil
        }
    }

    package static func boot(platform: String, touch: Bool, owned: Bool, tries: Int, until: String) -> String {
        json(["t": "boot", "platform": platform, "touch": touch, "owned": owned, "tries": tries, "until": until])
    }

    package static func started(req: Int, ok: Bool, status: String?, tries: Int?, owned: Bool?) -> String {
        var o: [String: Any] = ["t": "started", "req": req, "ok": ok]
        if let status, !ok { o["status"] = status }
        if let tries { o["tries"] = tries }
        if let owned { o["owned"] = owned }
        return json(o)
    }

    package static func cleared(status: String, owned: Bool) -> String {
        json(["t": "cleared", "status": status, "owned": owned])
    }

    package static let pause = #"{"t":"pause"}"#

    /// 앱 → 웹 한 줄 스크립트(`SantaBoss.onHost(<JSON>)`). JSON 은 JS 식으로 그대로 들어간다.
    package static func script(_ message: String) -> String { "window.SantaBoss&&window.SantaBoss.onHost(\(message));" }

    static func json(_ o: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }
}

// MARK: - 서버 호출(RPC 셋)

/// `event_boss_state(p_key, p_protocol)` · `event_boss_start(p_key, p_protocol)` 본문. 인코더가 `.convertToSnakeCase`.
package struct SantaBossRequest: Encodable, Equatable, Sendable {
    package let pKey: String
    package let pProtocol: Int
    package init(protocolNumber: Int, key: String = SantaBoss.eventKey) {
        pKey = key
        pProtocol = protocolNumber
    }
}

/// `event_boss_clear(p_key, p_token, p_protocol, p_stats)` 본문. 통계 키는 이미 스네이크(client_ms) — 변환해도 그대로다.
package struct SantaBossClearRequest: Encodable, Equatable, Sendable {
    package let pKey: String
    package let pToken: String
    package let pProtocol: Int
    package let pStats: [String: Int]
    package init(token: String, protocolNumber: Int, stats: [String: Int], key: String = SantaBoss.eventKey) {
        pKey = key
        pToken = token
        pProtocol = protocolNumber
        pStats = stats
    }
}

extension SupabaseWorkService {
    package nonisolated static let santaBossStatePath = "/rest/v1/rpc/event_boss_state"
    package nonisolated static let santaBossStartPath = "/rest/v1/rpc/event_boss_start"
    package nonisolated static let santaBossClearPath = "/rest/v1/rpc/event_boss_clear"

    package func santaBossState(accessToken: String, protocolNumber: Int) async throws -> SantaBossResponse {
        try await santaBossCall(Self.santaBossStatePath, body: SantaBossRequest(protocolNumber: protocolNumber), accessToken: accessToken)
    }

    package func santaBossStart(accessToken: String, protocolNumber: Int) async throws -> SantaBossResponse {
        try await santaBossCall(Self.santaBossStartPath, body: SantaBossRequest(protocolNumber: protocolNumber), accessToken: accessToken)
    }

    package func santaBossClear(accessToken: String, token: String, protocolNumber: Int, stats: [String: Int]) async throws -> SantaBossResponse {
        try await santaBossCall(Self.santaBossClearPath,
                                body: SantaBossClearRequest(token: token, protocolNumber: protocolNumber, stats: stats),
                                accessToken: accessToken)
    }

    private func santaBossCall<Body: Encodable>(_ path: String, body: Body, accessToken: String) async throws -> SantaBossResponse {
        let data = try await send(path: path, method: "POST", body: body, accessToken: accessToken, prefer: nil)
        guard let response = SantaBossWire.parse(data) else { throw SantaBossError.badResponse }
        return response
    }
}

package enum SantaBossError: Error, Equatable { case badResponse }
