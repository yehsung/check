import Foundation

// 계약 §3-1 계정·가입 · §3-10 순위 스위치 · §3-11 신고 · §3-12 공지(설계 §3-2). 응답 칸은 전부 옵셔널.

// MARK: - 가입 (GoTrue signup 메타)

/// GoTrue `/auth/v1/signup` 본문의 `data`. **center 를 싣지 않는다**(G06 부터 서버가 버림, 계약 l.373).
/// ⚠️ `age_14` 는 CodingKeys 로 박는다 — 서비스 인코더의 `.convertToSnakeCase` 는 `age14` 를 "age14" 로 둔다(숫자 앞에 밑줄을 넣지 않음).
/// 이미 스네이크인 키는 전략이 그대로 지난다.
package struct SignUpMetadata: Encodable, Equatable, Sendable {
    package let displayName: String
    package let age14: Bool
    package let termsVersion: String

    package init(displayName: String, age14: Bool = true, termsVersion: String) {
        self.displayName = displayName
        self.age14 = age14
        self.termsVersion = termsVersion
    }

    private enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case age14 = "age_14"
        case termsVersion = "terms_version"
    }
}

package struct SignUpWithTermsRequest: Encodable, Sendable {
    package let email: String
    package let password: String
    package let data: SignUpMetadata
}

// MARK: - 별명·나이·약관·계정

/// `check_display_name(p_name)`(anon·허용 경로). status: ok·taken·forbidden_word·impersonation·invalid. 디바운스 뒤 한 번.
package struct DisplayNameCheckResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
}

/// `complete_profile(p_display_name, p_age_confirmed, p_terms_version)`. status: ok·taken·forbidden_word·impersonation·invalid·age_required·terms_required.
package struct CompleteProfileResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var displayName: String?
}

package struct CompleteProfileRequest: Encodable, Sendable {
    package let pDisplayName: String
    package let pAgeConfirmed: Bool
    package let pTermsVersion: String
}

package struct ConfirmAgeRequest: Encodable, Sendable {
    package var pTermsVersion: String?
}

package struct DisplayNameRequest: Encodable, Sendable {
    package let pName: String
}

/// `my_account()`. 계정 화면·삭제 안내·그룹 만들기 입구.
package struct MyAccount: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var userId: String?
    package var displayName: String?
    package var displayNamePending: Bool?
    /// `email`·`google`·`apple`(auth.identities.provider 로 봄 — 값 목록은 계약에 없음).
    package var providers: [String]?
    package var createdAt: ServerInstant?
    package var ageConfirmed: Bool?
    package var canCreateTeam: Bool?
    package var suspended: Suspension?
    package var isAdmin: Bool?
    /// 제안 칸(질문 Q19 · Q23) — 순위 스위치 여섯의 지금 값 · 내가 동의한 약관 판.
    package var rank: RankVisibility?
    package var termsVersion: String?

    package var signedInWithApple: Bool { providers?.contains("apple") == true }
}

/// `set_focus_mode(p_on)` — **폰만**(맥은 지금처럼 PATCH profiles). status: ok·denied.
package struct FocusModeResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var focusMode: Bool?
}

package struct OnOffRequest: Encodable, Sendable {
    package let pOn: Bool
}

// MARK: - 순위 스위치 · 범위

/// 판마다 그룹·전체 한 쌍. 모양은 질문 Q19 의 제안(`{token:{group,global}, minigame:{…}, duel:{…}}`).
package struct RankVisibility: Codable, Equatable, Sendable {
    package var token: RankSwitchPair?
    package var minigame: RankSwitchPair?
    package var duel: RankSwitchPair?
}

package struct RankSwitchPair: Codable, Equatable, Sendable {
    package var group: Bool?
    package var global: Bool?
}

/// `set_rank_visibility(p_board, p_scope, p_on)`. status: ok·invalid. 반환 '…현재 값' 모양 미정(Q19) — `rank` 로 받아 본다.
package struct SetRankVisibilityResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var rank: RankVisibility?
}

package struct SetRankVisibilityRequest: Encodable, Sendable {
    package let pBoard: RankBoardKind
    package let pScope: RankScope
    package let pOn: Bool
}

/// 범위가 붙은 순위 한 판. 지금 순위 함수는 **배열**을 돌려줘 `need_opt_in` 을 실을 곳이 없다(질문 Q6).
/// 배열(지금 모양)과 봉투 `{status, items|rows, need_opt_in}`(바뀔 수 있는 모양)을 **둘 다** 읽어 이 값으로 접는다.
/// 배열로 왔고 scope == global 인데 내 전체 스위치가 꺼져 있으면 호출부가 `needOptIn = true` 로 세운다(서버는 빈 목록을 줌).
package struct ScopedBoard<Row: Decodable & Equatable & Sendable>: Equatable, Sendable {
    package var rows: [Row]
    package var needOptIn: Bool

    package init(rows: [Row], needOptIn: Bool) {
        self.rows = rows
        self.needOptIn = needOptIn
    }

    private struct Envelope: Decodable {
        var status: RPCStatus?
        var items: [Row]?
        var rows: [Row]?
        var needOptIn: Bool?
    }

    /// 배열 → 봉투 순서로 읽는다. 둘 다 아니면 throw(실패로 그린다).
    package static func decode(from data: Data, decoder: JSONDecoder) throws -> ScopedBoard<Row> {
        if let rows = try? decoder.decode([Row].self, from: data) {
            return ScopedBoard(rows: rows, needOptIn: false)
        }
        let envelope = try decoder.decode(Envelope.self, from: data)
        return ScopedBoard(rows: envelope.items ?? envelope.rows ?? [], needOptIn: envelope.needOptIn ?? false)
    }
}

// MARK: - 신고 · 공지

/// `report_target(p_kind, …)` 의 kind. 서명이 그대로는 만들 수 없게 적혀 있다(질문 Q8) — 인자 순서는 고정 뒤 맞춘다.
package struct ReportTargetKind: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let teamChat = Self(rawValue: "team_chat")
    package static let teamName = Self(rawValue: "team_name")
    package static let profile = Self(rawValue: "profile")
    package static let duelMatch = Self(rawValue: "duel_match")
    package static let duelRoom = Self(rawValue: "duel_room")
}

/// 본문 키 이름(`p_kind`·`p_reason`·…)은 계약 서명 그대로. nil 칸은 키가 빠진다 = 서버 기본값.
package struct ReportTargetRequest: Encodable, Sendable {
    package let pKind: ReportTargetKind
    package var pTargetUser: String?
    /// kind 별 뜻(team_chat = message_id 글자? duel_match = match_id?) — 질문 Q8.
    package var pRef: String?
    package var pTeamId: String?
    package let pReason: String
    package var pDetail: String?
}

/// status 는 `report_content` 와 같은 어휘로 봄(ok·invalid·invalid_reason·too_long·rate_limit·unauthorized) — 질문 Q8.
package struct ReportTargetResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
}

/// `app_notice_feed(p_platform)`. **반환 모양 미정**(질문 Q32) — 옛 공지 카드 한 장의 `items` 배열로 본다.
package struct AppNoticeFeed: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var items: [AppNoticeItem]?
}

/// 지금 `AppNotice` 와 같은 칸 + 그룹 대상.
package struct AppNoticeItem: Decodable, Equatable, Sendable {
    package var v: Int?
    package var id: String?
    package var title: String?
    package var body: String?
    package var linkUrl: String?
    package var linkLabel: String?
    package var teamIds: [String]?
}

package struct PlatformRequest: Encodable, Sendable {
    package let pPlatform: String
}
