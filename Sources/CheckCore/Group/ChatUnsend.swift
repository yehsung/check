import Foundation

// 〔A06 · 대표 #d_x50CopV21vH0 "보낸 뒤 10분 안에로" · 서버 계약 `feature-survey-1218/deferred/server/A06-chat-unsend-contract.md`〕
// 보낸 글 · 사진을 10분 안에 지운다 — 자리에 '지운 글이에요'가 남고, 상대가 읽은 글도 지운다. 확성기 · 운영자 글은 빼고, 이미 간 알림은 남는다.
// 스위치 `app_config.chat_unsend_on` → `app__features.chat_unsend`(group 모드 ∧ 켬). 앱은 참일 때만 [지우기]를 보인다.
// 읽기 함수는 바뀌지 않는다 — 지운 글은 본문이 정확히 '지운 글이에요'이고 사진이 없는 보통 글로 온다(옛 앱은 그 글을 그대로 보인다).
// 세 기기 같은 규칙 · 같은 글(맥 · 안드로이드가 이 판정을 그대로 옮긴다).

/// `message_unsend` · `team_chat_unsend` 응답(둘이 같은 모양). 모르는 status · 이상한 칸도 디코드된다(그 칸만 nil).
package struct ChatUnsendResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    /// ok 일 때 — 이미 지운 글이면 false.
    package var changed: Bool?
    /// too_late 일 때 — 서버의 창(분).
    package var minutes: Int?

    package init(status: RPCStatus?, changed: Bool? = nil, minutes: Int? = nil) {
        self.status = status
        self.changed = changed
        self.minutes = minutes
    }

    private enum CodingKeys: String, CodingKey { case status, changed, minutes }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(RPCStatus.self, forKey: .status)) ?? nil
        changed = (try? c.decodeIfPresent(Bool.self, forKey: .changed)) ?? nil
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? nil
    }
}

package struct MessageUnsendRequest: Encodable, Sendable {
    package let pMessageId: String
}

package struct TeamChatUnsendRequest: Encodable, Sendable {
    package let pTeamId: String
    package let pMessageId: Int64
}

extension RPCStatus {
    /// 〔A06〕 보낸 지 10분이 지났다(`{minutes: 10}`).
    package static let tooLate = Self(rawValue: "too_late")
}

extension SupabaseWorkService {
    /// `message_unsend(p_message_id)` — 1:1 글 지우기. nil = 이 서버에 함수가 없음(되돌림 — [지우기]를 숨긴다).
    package func unsendMessage(accessToken: String, messageID: String) async throws -> ChatUnsendResponse? {
        try await optionalRPC("message_unsend", body: MessageUnsendRequest(pMessageId: messageID), accessToken: accessToken)
    }

    /// `team_chat_unsend(p_team_id, p_message_id)` — 그룹 대화방 글 지우기. nil = 함수 없음.
    package func unsendGroupChatMessage(accessToken: String, teamID: String, messageID: Int64) async throws -> ChatUnsendResponse? {
        try await optionalRPC("team_chat_unsend", body: TeamChatUnsendRequest(pTeamId: teamID, pMessageId: messageID), accessToken: accessToken)
    }
}

/// 지우기 결과(세 기기 같은 갈래).
package enum ChatUnsendOutcome: Equatable, Sendable {
    /// 지웠다(이미 지운 글이어도) — 그 말풍선을 바로 자리표로.
    case done
    /// 보낸 지 10분이 지났다 — '보낸 지 10분이 지나 지울 수 없어요'.
    case tooLate
    /// 내 글이 아니거나 · 확성기 · 운영자 글 · 가린 글 · 없는 글(`not_found`) · 그룹원이 아님(`not_member`) — 메뉴를 거두고 다시 읽는다.
    case gone
    /// 스위치가 꺼졌다(`not_enabled`) · 함수가 없다 — [지우기]를 숨긴다(이번 로그인 동안).
    case closed
    /// 로그인 없음 · 아주 옛 글(`unauthorized` · `invalid`) · 모르는 답 · 망 실패 — 일반 실패 한 줄.
    case failed
}

/// 〔A06〕 판정(순수 — 세 기기 같다).
package enum ChatUnsendRules {
    /// 지운 글 자리표의 본문(서버 `chat_unsent_text()` 와 한 글자도 다르지 않다).
    package static let placeholder = "지운 글이에요"
    /// 지울 수 있는 창(서버 `chat_unsend_minutes()` = 10분).
    package static let window: TimeInterval = 10 * 60
    /// 앱 시계가 서버보다 조금 빨라도 [지우기]가 먼저 사라지지 않게 넉넉히 보인다 — 경계는 서버가 판정한다(`too_late` 를 받아도 된다 · 계약 §2).
    package static let grace: TimeInterval = 30

    /// 자리표로 그릴 글 — 본문이 **정확히** '지운 글이에요'이고 사진이 없다(계약 §3). 사람이 직접 그렇게 쓴 글도 자리표가 된다(드묾 · 받아들임).
    package static func isPlaceholder(body: String, hasPhoto: Bool) -> Bool {
        !hasPhoto && body == placeholder
    }

    /// [지우기]를 보일 글: 문이 열렸다 · 내 글 · 서버에 닿은 글 · 아직 자리표가 아니다 · 보낸 지 10분 안(+ 넉넉함).
    /// 확성기 · 운영자 글 · 가린 글은 부르는 쪽이 넘기지 않는다(1:1 이력엔 없고, 그룹은 가린 글이 자리표 갈래다).
    package static func canUnsend(gateOpen: Bool, isMine: Bool, delivered: Bool, isPlaceholder: Bool, sentAt: Date, now: Date) -> Bool {
        guard gateOpen, isMine, delivered, !isPlaceholder else { return false }
        return now < sentAt.addingTimeInterval(window + grace)
    }

    /// 서버 답 → 갈래. 바깥 nil = 망 · 세대 바뀜(실패) · 안쪽 nil = 함수 없음(닫힘).
    package static func outcome(_ answer: ChatUnsendResponse??) -> ChatUnsendOutcome {
        guard let reached = answer else { return .failed }
        guard let response = reached else { return .closed }
        switch response.status {
        case .ok?: return .done
        case .tooLate?: return .tooLate
        case .notFound?, .notMember?: return .gone
        case .notEnabled?: return .closed
        default: return .failed
        }
    }
}

/// 〔A06〕 글(세 기기 같은 글 — 인계 HANDOFF-pics-1218 A06 '글' 표).
package enum ChatUnsendText {
    package static let action = "지우기"
    package static let symbol = "trash"
    package static let confirmTitle = "이 글을 지울까요?"
    package static let confirmBodyDirect = "상대 화면에도 ‘지운 글이에요’로 바뀌어요. 이미 간 알림은 남아요."
    package static let confirmBodyGroup = "그룹원 모두에게 ‘지운 글이에요’로 보여요. 이미 간 알림은 남아요."
    package static let cancel = "취소"
    package static let tooLate = "보낸 지 10분이 지나 지울 수 없어요"
    /// 그 밖의 실패 — 앱의 일반 실패 한 줄(그룹 화면 `GroupsText.retryLater` 와 같은 글).
    package static let failed = "잠시 뒤 다시 시도해 주세요"

    /// 결과 → 한 줄(nil = 말없이 — 지웠음 · 사라진 글은 다시 읽어 자리를 고친다 · 닫힘은 메뉴만 숨긴다).
    package static func notice(_ outcome: ChatUnsendOutcome) -> String? {
        switch outcome {
        case .done, .gone, .closed: return nil
        case .tooLate: return tooLate
        case .failed: return failed
        }
    }
}
