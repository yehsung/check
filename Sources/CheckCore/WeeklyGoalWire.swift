import Foundation

// MARK: - A48 내 주간 목표 시간(12-08 · 대표 #d_cE8xEARbAKGx "지금 하기" · 운영 #d_cT61l3wPIo3I "지금 넣고, 세 기기 새 판이 다 나온 날 한꺼번에 켜기")
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/A48-personal-weekly-goal-contract.md` · 화면 · 글은 안드로이드 판 14
// (`android-v14-a48-done.md`). **맥 · 아이폰이 같이 쓰는 몫은 전부 이 파일에 있다**: 경로 · 본문 · 응답 · 판정(`WeeklyGoalRules`) · 글.
//
// ── 한 줄 ──
// 서버 스위치(`app_config.personal_weekly_goal_on`)는 **꺼져 있다**. 꺼진 동안 출시 빌드는 **지금과 한 점도 다르지 않다** —
// 설정 줄이 없고, 고리는 응답을 아예 쓰지 않고 지금 규칙으로 그린다(안드로이드 판단 — 계약 7절의 '고리는 늘 effective' 보다 좁다:
// 꺼진 동안 서버 `effective` 에 결함이 있어도 나가 있는 앱 그림이 안 바뀌고, 그룹을 막 바꾼 뒤 다시 읽기 전 잠깐도 같다).
// 디버그 빌드만 꺼져 있어도 설정 줄과 '켠 뒤 미리 보기'(`effective_when_on`)가 보인다 — 출시 빌드는 `effective_when_on` 을 쓰지 않는다.
//
// ── 지키는 것 ──
// ① 디코더는 `convertFromSnakeCase` — 응답 모델은 낙타 표기.
// ② `my_weekly_goal_set` 은 **`p_hours` 키를 늘 싣는다**(비우기도 키 + JSON null — 빼면 404 PGRST202).
// ③ `my_weekly_goal` 은 고른 그룹이 있을 때만 `p_team_id` 키를 싣는다(없으면 `{}`).
// ④ 60 · 1 로 채우지 않는다 — 목표가 없으면 고리를 그리지 않는다(F10 · F42).
// ⑤ 404 · PGRST202(되돌린 서버)는 던진다 — 호출부가 '함수 없음'으로 접어 설정 줄을 숨기고 지금 규칙으로 그린다.

package enum WeeklyGoalWire {
    package static let readPath = "/rest/v1/rpc/my_weekly_goal"
    package static let setPath = "/rest/v1/rpc/my_weekly_goal_set"
    /// 그룹 목표와 같은 범위 · 같은 단위(정수 시간).
    package static let hoursRange = 1...168
}

// MARK: - 본문

/// `my_weekly_goal(p_team_id)` 본문 — 고른 그룹이 없으면 `{}`(③).
package struct MyWeeklyGoalRequest: Encodable, Equatable, Sendable {
    package let pTeamId: String?

    package init(teamID: String?) {
        let trimmed = teamID?.trimmingCharacters(in: .whitespacesAndNewlines)
        pTeamId = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    private enum CodingKeys: String, CodingKey { case pTeamId }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(pTeamId, forKey: .pTeamId)
    }
}

/// `my_weekly_goal_set(p_hours)` 본문 — 키를 **늘** 싣는다(②).
package struct MyWeeklyGoalSetRequest: Encodable, Equatable, Sendable {
    package let pHours: Int?

    package init(hours: Int?) {
        pHours = hours
    }

    private enum CodingKeys: String, CodingKey { case pHours }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let pHours {
            try container.encode(pHours, forKey: .pHours)
        } else {
            try container.encodeNil(forKey: .pHours)
        }
    }
}

// MARK: - 응답

package struct MyWeeklyGoalResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let enabled: Bool?
    package let goalHours: Int?
    package let goalUpdatedAt: String?
    package let effective: WeeklyGoalChoiceRow?
    package let effectiveWhenOn: WeeklyGoalChoiceRow?
    package let groups: [WeeklyGoalGroupRow]?
    package let weekStart: String?
    package let weekSeconds: Int?
    package let todaySeconds: Int?
    package let isWorking: Bool?
    package let workingSince: String?
    package let stale: Bool?
    package let serverNow: String?
}

package struct WeeklyGoalChoiceRow: Decodable, Equatable, Sendable {
    package let source: String?
    package let goalHours: Int?
    package let teamId: String?
    package let teamName: String?
    package let nameHidden: Bool?
}

package struct WeeklyGoalGroupRow: Decodable, Equatable, Sendable {
    package let teamId: String?
    package let name: String?
    package let nameHidden: Bool?
    package let role: String?
    package let weeklyGoalHours: Int?
    package let joinedAt: String?
}

package struct MyWeeklyGoalSetResponse: Decodable, Equatable, Sendable {
    package let status: String?
    package let goalHours: Int?
    package let updatedAt: String?
}

// MARK: - 값

/// 고리 · 위젯이 쓸 목표의 출처. 이 셋뿐이다 — 모르는 값은 `none`.
package enum WeeklyGoalSource: String, Equatable, Sendable {
    case personal
    case group
    case none

    package init(raw: String?) {
        self = raw.flatMap(WeeklyGoalSource.init(rawValue:)) ?? .none
    }
}

/// `effective` · `effective_when_on` 한 칸.
package struct WeeklyGoalChoice: Equatable, Sendable {
    package let source: WeeklyGoalSource
    /// 쓸 시간. `none` 이거나 범위(1~168) 밖이면 nil.
    package let hours: Int?
    package let teamID: String?
    package let teamName: String?
    package let nameHidden: Bool

    package init(source: WeeklyGoalSource, hours: Int?, teamID: String? = nil, teamName: String? = nil, nameHidden: Bool = false) {
        self.source = source
        self.hours = hours
        self.teamID = teamID
        self.teamName = teamName
        self.nameHidden = nameHidden
    }

    package static let none = WeeklyGoalChoice(source: .none, hours: nil)
}

/// `my_weekly_goal` 한 번의 결과(쓰는 칸만).
package struct PersonalWeeklyGoal: Equatable, Sendable {
    /// 서버 스위치 — 거짓이면 출시 빌드는 설정 줄을 숨기고 응답을 고리에 쓰지 않는다.
    package var enabled: Bool
    /// 내 목표(없으면 nil). 스위치와 상관없이 내려온다 — 설정 화면은 이 값을 그린다.
    package var goalHours: Int?
    package var goalUpdatedAt: Date?
    package var effective: WeeklyGoalChoice
    package var effectiveWhenOn: WeeklyGoalChoice
    package var groupCount: Int

    package init(enabled: Bool, goalHours: Int?, goalUpdatedAt: Date? = nil, effective: WeeklyGoalChoice,
                 effectiveWhenOn: WeeklyGoalChoice, groupCount: Int = 0) {
        self.enabled = enabled
        self.goalHours = goalHours
        self.goalUpdatedAt = goalUpdatedAt
        self.effective = effective
        self.effectiveWhenOn = effectiveWhenOn
        self.groupCount = groupCount
    }
}

package enum MyWeeklyGoalFetch: Equatable, Sendable {
    case loaded(PersonalWeeklyGoal)
    /// 로그인 없음 · 모르는 status — 받아 둔 값을 둔다.
    case unusable
}

package enum WeeklyGoalSetOutcome: Equatable, Sendable {
    /// 저장됨(nil = 비움).
    case saved(hours: Int?)
    /// 0 이하 · 169 이상.
    case invalid
    /// 로그인 없음 · 모르는 값.
    case unusable
}

/// 고리 목표(세 기기 같은 표 — 안드로이드 `WeeklyGoalRules.ringGoal`).
package enum WeeklyGoalRing: Equatable, Sendable {
    /// 응답을 쓰지 않는다 — **지금 규칙**(고른 그룹 1인당 목표, 그룹 없으면 고리 없음).
    case current
    /// 내 목표 N시간.
    case personal(hours: Int)
    /// 그룹 목표 N시간(소속 값 우선 — 그룹 연필로 막 고친 값이 먼저 보이게).
    case group(hours: Int)
    /// 고리 없음(퍼센트 · '목표의 N%' 없음 — 60 · 1 로 채우지 않는다).
    case none
}

// MARK: - 응답 → 값

extension WeeklyGoalWire {
    package static func validHours(_ hours: Int?) -> Int? {
        guard let hours, hoursRange.contains(hours) else { return nil }
        return hours
    }

    package static func choice(_ row: WeeklyGoalChoiceRow?) -> WeeklyGoalChoice {
        guard let row else { return .none }
        let source = WeeklyGoalSource(raw: row.source)
        guard source != .none else { return .none }
        let team = row.teamId?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WeeklyGoalChoice(
            source: source,
            hours: validHours(row.goalHours),
            teamID: (team?.isEmpty ?? true) ? nil : team,
            teamName: row.teamName,
            nameHidden: row.nameHidden ?? false
        )
    }

    package static func fetch(_ response: MyWeeklyGoalResponse, parseDate: (String) -> Date?) -> MyWeeklyGoalFetch {
        guard response.status == "ok" else { return .unusable }
        let effective = choice(response.effective)
        return .loaded(PersonalWeeklyGoal(
            enabled: response.enabled ?? false,
            goalHours: validHours(response.goalHours),
            goalUpdatedAt: response.goalUpdatedAt.flatMap(parseDate),
            effective: effective,
            // 칸이 없는 옛 응답이면 켠 뒤 모습도 지금 것과 같다고 본다.
            effectiveWhenOn: response.effectiveWhenOn == nil ? effective : choice(response.effectiveWhenOn),
            groupCount: response.groups?.count ?? 0
        ))
    }

    package static func outcome(_ response: MyWeeklyGoalSetResponse) -> WeeklyGoalSetOutcome {
        switch response.status {
        case "ok": return .saved(hours: validHours(response.goalHours))
        case "invalid": return .invalid
        default: return .unusable
        }
    }
}

// MARK: - 판정

package enum WeeklyGoalRules {
    /// 고리 목표.
    /// - Parameters:
    ///   - goal: 받아 둔 응답(못 받음 · 함수 없음 · 실패면 nil).
    ///   - preview: 디버그 빌드의 '켠 뒤 미리 보기'. 출시 빌드는 늘 거짓.
    ///   - groupGoalHours: 소속(고른 그룹)이 아는 그룹 목표. 모르면 nil.
    package static func ringGoal(_ goal: PersonalWeeklyGoal?, preview: Bool, groupGoalHours: Int?) -> WeeklyGoalRing {
        guard let goal else { return .current }
        guard goal.enabled || preview else { return .current }
        // 미리 보기는 꺼진 동안만 `effective_when_on` 을 쓴다(켜지면 둘이 같다).
        let chosen = goal.enabled ? goal.effective : goal.effectiveWhenOn
        switch chosen.source {
        case .personal:
            return chosen.hours.map { .personal(hours: $0) } ?? .none
        case .group:
            return (WeeklyGoalWire.validHours(groupGoalHours) ?? chosen.hours).map { .group(hours: $0) } ?? .none
        case .none:
            return .none
        }
    }

    /// 설정 '내 주간 목표' 줄(절)이 서나 — 응답을 받았고 함수가 있고 **켜짐 또는 미리 보기**.
    package static func settingsRowShown(_ goal: PersonalWeeklyGoal?, missing: Bool, preview: Bool) -> Bool {
        guard let goal, !missing else { return false }
        return goal.enabled || preview
    }

    /// 화면 맨 위 미리 보기 안내 한 줄 — 미리 보기 **그리고** 꺼짐일 때만.
    package static func previewNoticeShown(_ goal: PersonalWeeklyGoal?, preview: Bool) -> Bool {
        preview && goal?.enabled == false
    }

    /// 고르개에 처음 놓는 값 — 내 목표 → 없으면 고리의 그룹 목표 → 그것도 없으면 40. **[저장] 전엔 서버에 쓰지 않는다.**
    package static func suggestedHours(_ goal: PersonalWeeklyGoal?) -> Int {
        if let mine = goal?.goalHours { return mine }
        if let goal, goal.effective.source == .group, let hours = goal.effective.hours { return hours }
        return 40
    }

    /// [저장]을 누를 수 있나 — 범위 안 · 지금 내 목표와 다름 · 저장 중 아님.
    package static func canSave(_ hours: Int, goal: PersonalWeeklyGoal?, saving: Bool) -> Bool {
        !saving && WeeklyGoalWire.hoursRange.contains(hours) && hours != goal?.goalHours
    }

    package static func clamped(_ hours: Int) -> Int {
        min(WeeklyGoalWire.hoursRange.upperBound, max(WeeklyGoalWire.hoursRange.lowerBound, hours))
    }
}

// MARK: - 글(세 기기 같은 글 — 안드로이드 판 14)

package enum WeeklyGoalText {
    package static let section = "주간 목표"
    package static let row = "내 주간 목표"
    package static func rowValue(_ hours: Int?) -> String { hours.map { "주 \($0)시간" } ?? "없음" }
    package static let previewNotice = "디버그 빌드 미리 보기 — 서버 스위치가 꺼져 있어 사용자에게는 아직 안 보여요."
    package static let description = "그룹 목표와 따로 한 주에 일할 시간을 정해요. 정하면 '지금' 탭 고리가 이 목표를 따라요. 다른 사람에게는 보이지 않아요."
    package static let perWeek = "한 주에"
    package static func hours(_ hours: Int) -> String { "\(hours)시간" }
    package static let noGoalLine = "지금은 내 목표가 없어요. 그룹 목표가 있으면 그 목표로 고리를 그려요."
    package static let save = "저장"
    package static let clear = "내 목표 없애기"
    package static let saved = "저장했어요."
    package static let cleared = "내 목표를 없앴어요."
    package static let invalid = "1시간에서 168시간 사이로 정해 주세요."
    package static let failed = "목표를 저장하지 못했어요. 잠시 뒤 다시 해 주세요."
    /// 고리 머리(내 목표일 때).
    package static func personalCaption(_ hours: Int) -> String { "내 목표 · 주 \(hours)시간" }
}

// MARK: - 서비스

extension SupabaseWorkService {
    /// 내 목표 · 고리 목표 · 이번 주를 한 번에 읽는다. 30초 틱마다 부르지 않는다(서버 셈 함수가 하루씩 일곱 번 돈다).
    package func fetchMyWeeklyGoal(accessToken: String, teamID: String?) async throws -> MyWeeklyGoalFetch {
        let data = try await send(
            path: WeeklyGoalWire.readPath,
            method: "POST",
            body: MyWeeklyGoalRequest(teamID: teamID),
            accessToken: accessToken,
            prefer: nil
        )
        return WeeklyGoalWire.fetch(try decoder.decode(MyWeeklyGoalResponse.self, from: data)) { parseDate($0) }
    }

    /// 내 목표를 정하거나(1~168) 비운다(nil). 범위 밖은 호출부가 보내지 않는다.
    package func setMyWeeklyGoal(accessToken: String, hours: Int?) async throws -> WeeklyGoalSetOutcome {
        let data = try await send(
            path: WeeklyGoalWire.setPath,
            method: "POST",
            body: MyWeeklyGoalSetRequest(hours: hours),
            accessToken: accessToken,
            prefer: nil
        )
        return WeeklyGoalWire.outcome(try decoder.decode(MyWeeklyGoalSetResponse.self, from: data))
    }
}
