import Foundation

// 그룹 개편 공용 원자(설계 정본 checkcore-group-layer.md §3-1) — 시각 · 커서 · 열린 낱말(모르는 값을 지우지 않고 들고 다님) · 사람 줄.
// 디코더는 SupabaseWorkService 의 `.convertFromSnakeCase` 를 그대로 쓴다 → Swift 칸 이름 = JSON 키의 카멜형.
// ⚠️ 약어는 꼬리만 대문자로 쓰지 않는다: `avatar_url` → `avatarUrl`(avatarURL 이면 영원히 nil), `groups_ui` → `groupsUi`.
// ⚠️ 숫자 앞 밑줄은 사라진다: `age_14` → `age14`(디코드). 인코드는 반대로 `age14` → "age14" 라 CodingKeys 로 박는다.
// 응답 모델의 칸은 전부 옵셔널이다(계약 판 1 안에서도 칸이 늘고, 옛 서버는 칸이 없다). 모르는 키는 합성 Decodable 이 버린다.

// MARK: - 시각 · 커서

/// 서버 timestamptz(ISO 문자열) 한 칸. **원문을 그대로 들고** 날짜는 필요할 때 푼다.
/// 소수초 있는 꼴("…25.498+00:00" · 마이크로초)과 없는 꼴 둘 다 읽는다 — `SupabaseWorkService.parseDate` 와 같은 규칙
/// (기본 ISO8601DateFormatter 는 소수초 꼴을 nil 로 돌린다).
package struct ServerInstant: Codable, Hashable, Sendable {
    package let raw: String

    package init(raw: String) { self.raw = raw }

    package init(from decoder: Decoder) throws {
        raw = try decoder.singleValueContainer().decode(String.self)
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }

    package var date: Date? { Self.parse(raw) }

    nonisolated(unsafe) private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()

    package static func parse(_ text: String) -> Date? {
        fractional.date(from: text) ?? plain.date(from: text)
    }
}

/// 목록 함수의 `next`(불투명 커서). `team_public_list` 는 text, `team_chat_page` 는 bigint 로 적혀 있다 —
/// **어느 꼴이 와도** 받고(문자열·정수), 다시 넘길 때 받은 꼴 그대로 싣는다. 클라는 뜻을 풀지 않는다.
package enum ServerCursor: Codable, Hashable, Sendable {
    case text(String)
    case number(Int64)

    package init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int64.self) {
            self = .number(number)
            return
        }
        self = .text(try container.decode(String.self))
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .number(let number): try container.encode(number)
        }
    }

    /// 대화방 `p_before`(bigint)로 넘길 값. 문자열로 왔으면 정수로 읽어 본다.
    package var int64: Int64? {
        switch self {
        case .number(let number): return number
        case .text(let text): return Int64(text)
        }
    }
}

// MARK: - 열린 낱말 (서버 어휘)

/// 서버가 보내는 낱말 한 칸. **모르는 값이 와도 디코드가 깨지지 않고 원문을 들고 있다** — 계약 §0-4 '새 상태값은 group 모드에서만'.
/// 화면은 아는 값만 가르고, 모르는 값은 각 판정 함수가 '실패/안전한 쪽'으로 접는다. Kotlin 은 `String` 그대로 받으면 같다.
package protocol ServerWord: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral where RawValue == String {
    init(rawValue: String)
}

extension ServerWord {
    /// `status == "ok"` 처럼 글자로 비교해 온 호출 자리가 그대로 컴파일되게.
    package init(stringLiteral value: String) { self.init(rawValue: value) }
    // Codable 은 표준 라이브러리의 `RawRepresentable where RawValue == String` 기본 구현이 맡는다(글자 하나로 읽고 쓴다).
    // init(rawValue:) 가 실패하지 않으므로 모르는 값도 디코드된다.
}

/// RPC 응답 봉투의 `status`. 공통 값 + 함수별 값을 한 어휘로 둔다(계약 §3 공통 규칙 · 함수별 상태 열).
package struct RPCStatus: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }

    // 공통(계약 l.363)
    package static let ok = Self(rawValue: "ok")
    package static let unauthorized = Self(rawValue: "unauthorized")
    package static let invalid = Self(rawValue: "invalid")
    package static let notEnabled = Self(rawValue: "not_enabled")
    package static let suspended = Self(rawValue: "suspended")
    package static let forbidden = Self(rawValue: "forbidden")
    package static let notMember = Self(rawValue: "not_member")
    package static let flood = Self(rawValue: "flood")
    package static let blackout = Self(rawValue: "blackout")
    package static let tooLong = Self(rawValue: "too_long")
    package static let notText = Self(rawValue: "not_text")
    package static let forbiddenWord = Self(rawValue: "forbidden_word")
    /// 그룹 대화방 한 글에 부른 사람이 10명을 넘음(멘션 계약 §1 · `max_mentions: 10`).
    package static let tooManyMentions = Self(rawValue: "too_many_mentions")
    // 그룹 들어가기·만들기·관리(§3-2)
    package static let requested = Self(rawValue: "requested")
    package static let alreadyMember = Self(rawValue: "already_member")
    package static let notFound = Self(rawValue: "not_found")
    package static let expired = Self(rawValue: "expired")
    package static let usedUp = Self(rawValue: "used_up")
    package static let full = Self(rawValue: "full")
    package static let limitTeams = Self(rawValue: "limit_teams")
    package static let limitCreated = Self(rawValue: "limit_created")
    package static let limitDaily = Self(rawValue: "limit_daily")
    package static let nameInvalid = Self(rawValue: "name_invalid")
    package static let notAllowed = Self(rawValue: "not_allowed")
    package static let ownerMustTransfer = Self(rawValue: "owner_must_transfer")
    // 계정(§3-1)
    package static let taken = Self(rawValue: "taken")
    package static let impersonation = Self(rawValue: "impersonation")
    package static let ageRequired = Self(rawValue: "age_required")
    package static let termsRequired = Self(rawValue: "terms_required")
    package static let denied = Self(rawValue: "denied")
    package static let unknownPlatform = Self(rawValue: "unknown_platform")
    // 대화방(§3-6)
    package static let invalidPhoto = Self(rawValue: "invalid_photo")
    // 그룹 사진(그룹 사진 계약 §2-2 — `team_photo_begin` 만, `retry_after_seconds` 와 함께). 낱말 끝의 `d` 까지 서버 글자 그대로다.
    package static let rateLimited = Self(rawValue: "rate_limited")
    // 대화방 그룹장 가리기(12-06 A46 · REACTIONS-HIDE-contract §2-6) — 가리기: 운영자가 문제없다고 푼 글 / 풀기: 운영자가 가린 글.
    package static let adminDecided = Self(rawValue: "admin_decided")
    package static let adminHidden = Self(rawValue: "admin_hidden")

    package var isOK: Bool { self == .ok }
}

/// `app_bootstrap.mode` · `client_release.mode` · `team_mine.mode`. **모르는 값·없음 = legacy**(지금 화면 그대로가 안전한 쪽).
package struct ServerMode: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let legacy = Self(rawValue: "legacy")
    package static let group = Self(rawValue: "group")
    package var isGroup: Bool { self == .group }
}

/// 옛 판 문지기 상태(`off`·`probe`·`block`, 계약 판 1 §13-2 ◇30·◇42). 클라 판정에는 쓰지 않는다(표시·로그용) —
/// 새 판은 `probe`(머리글 `x-aing-gate-probe: 1` 요청만 시험으로 막는 운영 확인 단계)를 `off` 로 본다.
package struct GateMode: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let off = Self(rawValue: "off")
    package static let probe = Self(rawValue: "probe")
    package static let block = Self(rawValue: "block")
    /// 사람(사용자)에게 실제로 막기가 켜졌는가 — `block` 만 참(`probe` 는 꺼진 것으로 본다).
    package var blocksUsers: Bool { self == .block }
}

/// 그룹 안 역할. `deputy` 는 group 모드에서만 생긴다. **모르는 값 = 그룹원**(단추를 숨기는 쪽, 판정은 서버 `forbidden`).
package struct GroupRole: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let owner = Self(rawValue: "owner")
    package static let deputy = Self(rawValue: "deputy")
    package static let member = Self(rawValue: "member")

    package var canEditGoal: Bool { self == .owner || self == .deputy }
    /// 그룹 사진 바꾸기 · 지우기(그룹 사진 계약 §4). **`adminManaged` 를 보지 않는다**(#d_juIw4xHqPWH9) — 판정은 서버 `forbidden`.
    package var canEditGroupPhoto: Bool { self == .owner || self == .deputy }
    package var canManageRequests: Bool { self == .owner || self == .deputy }
    package var canEditSettings: Bool { self == .owner }
}

package struct GroupVisibility: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let `public` = Self(rawValue: "public")
    package static let `private` = Self(rawValue: "private")
}

package struct GroupJoinPolicy: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let open = Self(rawValue: "open")
    package static let approval = Self(rawValue: "approval")
}

/// 순위 범위(`p_scope`). nil(키 안 실음) = legacy 규칙.
package struct RankScope: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let group = Self(rawValue: "group")
    package static let global = Self(rawValue: "global")
}

/// `set_rank_visibility(p_board)` 의 판.
package struct RankBoardKind: ServerWord {
    package let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
    package static let token = Self(rawValue: "token")
    package static let minigame = Self(rawValue: "minigame")
    package static let duel = Self(rawValue: "duel")
}

// MARK: - 사람 줄 (person__card)

/// 사람 한 줄의 보여 줄 칸(계약 §2-1 `person__card`). **그룹 밖이면 별명·캐릭터만** 오고 나머지는 null —
/// 화면은 사진·상태메시지·집중이 nil 인 줄을 늘 그릴 수 있어야 한다. `center` 는 둘 다 소마일 때만, 운영자면 `badge = "operator"`.
/// ⚠️ 키 이름은 계약에 고정돼 있지 않다(질문 Q7). `team_status_board` 예의 펼친 키를 따른다.
/// 게임 추가 팀장의 상대 줄도 같은 타입을 쓴다(모델은 우리 파일 — 칸을 바꾸면 미리 알린다).
package struct PersonCard: Codable, Hashable, Sendable {
    package let userId: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var statusMessage: String?
    package var focusMode: Bool?
    package var center: String?
    package var badge: String?

    package init(userId: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil,
                 statusMessage: String? = nil, focusMode: Bool? = nil, center: String? = nil, badge: String? = nil) {
        self.userId = userId
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.statusMessage = statusMessage
        self.focusMode = focusMode
        self.center = center
        self.badge = badge
    }

    package var isOperator: Bool { badge == "operator" }
}

/// 정지(`suspended`) 칸. null = 정지 아님. `until` null 의 뜻(무기한?)은 질문 Q29.
package struct Suspension: Codable, Hashable, Sendable {
    package var until: ServerInstant?
    package var reason: String?

    package init(until: ServerInstant? = nil, reason: String? = nil) {
        self.until = until
        self.reason = reason
    }
}

/// `{status}` 하나만 오는 응답(confirm_age · team_request_cancel · team_kick … 공용).
package struct RPCStatusResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?

    package init(status: RPCStatus?) { self.status = status }

    package var isOK: Bool { status?.isOK == true }
}
