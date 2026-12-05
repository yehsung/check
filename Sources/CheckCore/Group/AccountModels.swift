import Foundation

// 계약 §3-1 계정·가입 · §3-10 순위 스위치 · §3-11 신고 · §3-12 공지(설계 §3-2), 판 1 고정(§13-6 · §13-7)에 맞춤. 응답 칸은 전부 옵셔널.
// 서비스 함수는 Group/AccountService.swift — 전부 `optionalRPC`(없는 함수 = nil).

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
/// invalid 면 `reason`(empty · too_long) · `max_length`(12)가 붙는다(G06 `profile__name_check`). 없으면 nil.
package struct DisplayNameCheckResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var reason: String?
    package var maxLength: Int?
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
    /// 순위 스위치 여섯의 지금 값(계약 §13-7 — `my_account.rank` · `set_rank_visibility` 응답과 같은 모양).
    /// 전체 순위 '켜면 보여요'(`ScopedBoard.needOptIn`)는 이 값으로 판단한다(§13-6 H).
    package var rank: RankVisibility?
    /// 내가 동의한 약관 판. 정본은 `app_bootstrap.me.terms_version`(§13-7)이고, 이 칸은 서버가 실어 주면 읽는 자리다.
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

/// 판마다 그룹·전체 한 쌍 — `{token:{group,global}, minigame:{…}, duel:{…}}`(모두 bool, 계약 §13-7).
/// group = 옛 `token_usage_public` · `minigame_public` · `duel_rank_group` 와 같은 값.
package struct RankVisibility: Codable, Equatable, Sendable {
    package var token: RankSwitchPair?
    package var minigame: RankSwitchPair?
    package var duel: RankSwitchPair?

    package init(token: RankSwitchPair? = nil, minigame: RankSwitchPair? = nil, duel: RankSwitchPair? = nil) {
        self.token = token
        self.minigame = minigame
        self.duel = duel
    }

    /// 그 판의 스위치 한 쌍(모르는 판 = nil).
    package func pair(for board: RankBoardKind) -> RankSwitchPair? {
        switch board {
        case .token: token
        case .minigame: minigame
        case .duel: duel
        default: nil
        }
    }
}

package struct RankSwitchPair: Codable, Equatable, Sendable {
    package var group: Bool?
    package var global: Bool?

    package init(group: Bool? = nil, global: Bool? = nil) {
        self.group = group
        self.global = global
    }
}

/// `set_rank_visibility(p_board, p_scope, p_on)` → `{status, rank}`(계약 §13-7). status: ok·invalid. legacy 에서도 ok(전체를 켜 둘 수 있으나 legacy 순위엔 효과 없음).
package struct SetRankVisibilityResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var rank: RankVisibility?
}

package struct SetRankVisibilityRequest: Encodable, Sendable {
    package let pBoard: RankBoardKind
    package let pScope: RankScope
    package let pOn: Bool
}

/// 범위가 붙은 순위 한 판(계약 §13-6 H). 배열로 돌려주는 옛 순위 함수(`token_usage_board` · `minigame_board` ·
/// `minigame_alltime_board` · `minigame_yesterday_winner`)는 **반환 모양을 바꾸지 않는다** — group 모드에서 보는 사람이 그 판
/// '전체 순위 공개'를 안 켰으면 scope global 은 빈 배열이 온다. 그래서 `needOptIn`('켜면 보여요')은 **클라가 자기 스위치로** 세운다
/// (`my_account.rank.<판>.global`). 봉투 `{status, items|rows, need_opt_in}` 도 읽어 둔다(새 jsonb 순위 함수가 생겨도 같은 값으로 접힘).
package struct ScopedBoard<Row> {
    package var rows: [Row]
    package var needOptIn: Bool

    package init(rows: [Row], needOptIn: Bool) {
        self.rows = rows
        self.needOptIn = needOptIn
    }

    /// 배열로 받은 줄 + 내가 고른 범위 + 내 전체 스위치 → 한 판. 전체 범위인데 내 스위치가 꺼져 있으면(false — 모름 nil 은 아님)
    /// '켜면 보여요'를 띄운다. 그룹 범위·범위 없음(옛 바이트)은 늘 false.
    package static func resolved(rows: [Row], scope: RankScope?, myGlobalSwitchOn: Bool?) -> ScopedBoard<Row> {
        ScopedBoard(rows: rows, needOptIn: scope == .global && myGlobalSwitchOn == false)
    }
}

extension ScopedBoard: Equatable where Row: Equatable {}
extension ScopedBoard: Sendable where Row: Sendable {}

extension ScopedBoard where Row: Decodable {
    /// 배열 → 봉투 순서로 읽는다. 둘 다 아니면 throw(실패로 그린다).
    package static func decode(from data: Data, decoder: JSONDecoder) throws -> ScopedBoard<Row> {
        if let rows = try? decoder.decode([Row].self, from: data) {
            return ScopedBoard(rows: rows, needOptIn: false)
        }
        let envelope = try decoder.decode(ScopedBoardEnvelope<Row>.self, from: data)
        return ScopedBoard(rows: envelope.items ?? envelope.rows ?? [], needOptIn: envelope.needOptIn ?? false)
    }
}

private struct ScopedBoardEnvelope<Row: Decodable>: Decodable {
    var status: RPCStatus?
    var items: [Row]?
    var rows: [Row]?
    var needOptIn: Bool?
}

// MARK: - 신고 · 공지

/// `report_target(p_kind, …)` 의 kind(계약 §3-11). 서명은 §13-6 J.
package struct ReportTargetKind: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let teamChat = Self(rawValue: "team_chat")
    package static let teamName = Self(rawValue: "team_name")
    package static let profile = Self(rawValue: "profile")
    package static let duelMatch = Self(rawValue: "duel_match")
    package static let duelRoom = Self(rawValue: "duel_room")
    /// 그룹 사진 신고(그룹 사진 계약 §4). 인자는 `team_name` 과 같다(`p_team_id` · `p_reason` · `p_detail`).
    package static let teamPhoto = Self(rawValue: "team_photo")
}

/// `report_target(p_kind text, p_reason text, p_target_user uuid default null, p_ref text default null,
/// p_team_id uuid default null, p_detail text default null)`(계약 §13-6 J). 이름 붙은 인자라 키 순서는 상관없다.
/// nil 칸은 키가 빠진다 = 서버 기본값(§13-6 F '새 키는 값이 있을 때만').
package struct ReportTargetRequest: Encodable, Sendable {
    package let pKind: ReportTargetKind
    package let pReason: String
    package var pTargetUser: String?
    /// kind 별 뜻·상한은 G05·G07 때 계약에 더해진다(§13-6 J) — 지금은 호출부가 정한 글자를 그대로 싣는다.
    package var pRef: String?
    package var pTeamId: String?
    package var pDetail: String?
}

/// `{status, report_id}`(§13-6 J). status 는 `report_content` 와 같은 어휘 + `invalid`.
package struct ReportTargetResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var reportId: String?
}

/// `app_notice_feed(p_platform)` → `{status, items:[{v, id, title, body, link_url, link_label, team_ids}]}`(계약 §13-7).
/// 인자는 `macos`·`ios`·`android`(저장 값 `mac` 과는 서버가 짝을 맞춘다). legacy 에서도 ok.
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
