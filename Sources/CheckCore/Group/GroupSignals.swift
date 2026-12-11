import Foundation

// 실시간 새 이벤트 셋의 페이로드(계약 판 1 §5-1 — 새 채널 없이 개인 채널 `poke:<uid>` 에 이벤트를 더한다).
// 이름 · 효과는 RealtimeLink.swift(`RealtimeLinkConstants.teamChatBroadcastEvent` · `.teamSignal` 등)에 있다.
//
// 지금 전송 층(`RealtimeLink.Event.broadcast(event:)`)은 **이름만** 넘긴다 — 페이로드를 믿지 않고 다시 읽는 원칙 그대로라
// 이 모델 없이도 동작한다. 방 하나만 다시 읽고 싶을 때(team_id) · 안드로이드가 페이로드를 읽을 때를 위해 모양을 적어 둔다.
// 페이로드에는 **`id` 키가 없다**(서버 `realtime.send` 가 id 를 덧붙이므로 계약이 금지). 모르는 키는 버린다.

/// `team_chat` — 대화방 새 글 `{v:1, team_id, message_id, at}`. 그 방이 열려 있으면 `team_chat_page`, 아니면 `team_chat_unread`.
package struct TeamChatSignal: Decodable, Equatable, Sendable {
    package var v: Int?
    package var teamId: String?
    /// 대화방 글 id 는 bigint(1:1 메시지의 uuid 와 다르다).
    package var messageId: Int64?
    /// 형식은 계약에 아직 없다(맥 Q34 — '고정 뒤 더함'으로 답이 온다). 글자 그대로 들고 있는다.
    package var at: String?
}

/// `team` — 들어옴 · 나감 · 내보냄 · 역할 · 요청 · 승인 · 거절 · 해산 · 설정 `{v:1, team_id, change, user_id?}`.
/// 받는 쪽은 `team_mine`(+ 보고 있는 현황)을 다시 읽기만 한다 — change 로 가르지 않아도 된다.
package struct TeamChangeSignal: Decodable, Equatable, Sendable {
    package var v: Int?
    package var teamId: String?
    package var change: TeamChange?
    package var userId: String?
}

/// `team` 이벤트의 change 어휘 — **계약에 목록이 아직 없다**(맥 Q34). 아래 이름은 계약 문장을 옮긴 추정이라 열린 낱말로 받는다
/// (모르는 값도 원문을 들고 디코드된다). 화면은 '다시 읽기'만 하고, 내보냄 · 해산만 한 줄 안내를 고려한다.
package struct TeamChange: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let joined = Self(rawValue: "joined")
    package static let left = Self(rawValue: "left")
    package static let kicked = Self(rawValue: "kicked")
    package static let role = Self(rawValue: "role")
    package static let request = Self(rawValue: "request")
    package static let approved = Self(rawValue: "approved")
    package static let rejected = Self(rawValue: "rejected")
    package static let disbanded = Self(rawValue: "disbanded")
    package static let settings = Self(rawValue: "settings")
}

extension TeamChangeSignal {
    /// 〔1.0.24 · B43〕 개인 채널 프레임 한 장에서 `team` 신호 본문을 꺼낸다 — 우리 채널의 `team` 브로드캐스트가 아니거나 본문이 깨졌으면 nil.
    /// 서버가 덧붙이는 `id` 등 모르는 키는 버린다. 초인종 경로(`RealtimeFrame.decode` → `.broadcast(event:)`)는 그대로 이름만 넘기고,
    /// 내보냄 · 해산을 가르려는 쪽만 이것을 쓴다(`LiveRealtimeTransport.onTeamChange`).
    package static func decode(frame text: String, channel: String) -> TeamChangeSignal? {
        guard let broadcast = RealtimeFrame.decodeBroadcastPayload(text: text, channel: channel),
              broadcast.event == RealtimeLinkConstants.teamBroadcastEvent,
              JSONSerialization.isValidJSONObject(broadcast.payload),
              let data = try? JSONSerialization.data(withJSONObject: broadcast.payload) else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(TeamChangeSignal.self, from: data)
    }
}

/// `app_config` — 켜는 날 · 되돌리는 날 운영자 방송 `{v:1, mode, gate}`. 받으면 `app_bootstrap` 을 다시 읽어 문 · 막기를 다시 판정한다.
package struct AppConfigSignal: Decodable, Equatable, Sendable {
    package var v: Int?
    package var mode: ServerMode?
    package var gate: GateMode?
}
