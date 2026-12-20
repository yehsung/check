import Foundation

// 〔A11 · 대표 #d_tovf0RgIypgx · 서버 계약 `feature-survey-1218/deferred/server/A11-focus-schedule-contract.md`〕
// 정한 시간에 집중 모드를 저절로 켜기(손으로 켠 집중 모드와 같다 — 메시지 · 대결 신청까지 막힘) · 계정 하나로 세 기기 같게.
// 서버가 매분 예약을 보고 `profiles.focus_mode` 를 켜고 끈다. 앱은 예약을 읽고(`my_focus_schedule`) 저장할 뿐(`set_focus_schedule`) —
// 켜고 끄는 길은 지금 그대로(폰 `set_focus_mode`). 스위치 `app_config.focus_schedule_on` 이 꺼져 있으면 둘 다 `not_enabled` → 줄을 숨긴다.
// 시각은 한국 시각의 분(0~1439) · 요일 비트 월=1 … 일=64(시작하는 날 기준).

/// 예약 한 벌(서버 `schedule` 칸).
package struct FocusSchedule: Codable, Equatable, Sendable {
    package var startMin: Int
    package var endMin: Int
    package var days: Int
    package var enabled: Bool

    package init(startMin: Int, endMin: Int, days: Int, enabled: Bool) {
        self.startMin = startMin
        self.endMin = endMin
        self.days = days
        self.enabled = enabled
    }
}

/// `my_focus_schedule()` · `set_focus_schedule(...)` 응답(둘이 같은 모양). 새 칸은 모두 옵셔널 — 모르는 status 도 디코드된다.
/// 예약 칸 · 시각 칸이 이상한 꼴이면 그 칸만 nil(응답 전체를 버리지 않는다).
package struct FocusScheduleResponse: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var schedule: FocusSchedule?
    package var focusMode: Bool?
    package var bySchedule: Bool?
    package var until: ServerInstant?
    /// `invalid` 일 때 어느 인자인지(p_start_min · p_end_min · p_days).
    package var field: String?

    package init(status: RPCStatus?, schedule: FocusSchedule? = nil, focusMode: Bool? = nil, bySchedule: Bool? = nil,
                 until: ServerInstant? = nil, field: String? = nil) {
        self.status = status
        self.schedule = schedule
        self.focusMode = focusMode
        self.bySchedule = bySchedule
        self.until = until
        self.field = field
    }

    private enum CodingKeys: String, CodingKey {
        case status, schedule, focusMode, bySchedule, until, field
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(RPCStatus.self, forKey: .status)) ?? nil
        schedule = (try? c.decodeIfPresent(FocusSchedule.self, forKey: .schedule)) ?? nil
        focusMode = (try? c.decodeIfPresent(Bool.self, forKey: .focusMode)) ?? nil
        bySchedule = (try? c.decodeIfPresent(Bool.self, forKey: .bySchedule)) ?? nil
        until = (try? c.decodeIfPresent(ServerInstant.self, forKey: .until)) ?? nil
        field = (try? c.decodeIfPresent(String.self, forKey: .field)) ?? nil
    }
}

package struct SetFocusScheduleRequest: Encodable, Sendable {
    package let pStartMin: Int
    package let pEndMin: Int
    package let pDays: Int
    package let pEnabled: Bool
}

extension SupabaseWorkService {
    /// `my_focus_schedule()` — 없으면(마이그레이션 전 서버) nil → 줄을 숨긴다.
    package func fetchMyFocusSchedule(accessToken: String) async throws -> FocusScheduleResponse? {
        try await optionalRPC("my_focus_schedule", body: EmptyRPCBody(), accessToken: accessToken)
    }

    /// `set_focus_schedule(p_start_min, p_end_min, p_days, p_enabled)` — 저장하면 서버가 곧바로 판정한다(지금이 예약 안이면 바로 켜짐).
    package func setFocusSchedule(accessToken: String, schedule: FocusSchedule) async throws -> FocusScheduleResponse? {
        try await optionalRPC(
            "set_focus_schedule",
            body: SetFocusScheduleRequest(pStartMin: schedule.startMin, pEndMin: schedule.endMin, pDays: schedule.days, pEnabled: schedule.enabled),
            accessToken: accessToken
        )
    }
}

/// 요일 비트 · 시각 규칙(세 기기 같음 — 순수).
package enum FocusScheduleRules {
    /// 월 … 일(화면 차례 · 비트 차례).
    package static let weekdays = ["월", "화", "수", "목", "금", "토", "일"]
    package static let everyDay = 127
    package static let weekdaysOnly = 31
    package static let weekend = 96
    /// 화면에 처음 놓는 값(예약이 없을 때) — 평일 22:00 ~ 7:00.
    package static let suggested = FocusSchedule(startMin: 22 * 60, endMin: 7 * 60, days: weekdaysOnly, enabled: true)

    package static func bit(_ index: Int) -> Int { 1 << index }
    package static func contains(_ days: Int, _ index: Int) -> Bool { days & bit(index) != 0 }
    package static func toggled(_ days: Int, _ index: Int) -> Int { (days ^ bit(index)) & everyDay }

    /// 시작 > 끝이면 자정을 넘는다('다음 날'). 같으면 서버가 막는다(`invalid`).
    package static func crossesMidnight(startMin: Int, endMin: Int) -> Bool { endMin < startMin }

    /// [저장]을 누를 수 있나 — 요일이 하나라도 · 시작 ≠ 끝 · 0~1439.
    package static func canSave(_ schedule: FocusSchedule) -> Bool {
        schedule.days & everyDay != 0 && schedule.startMin != schedule.endMin
            && (0..<1440).contains(schedule.startMin) && (0..<1440).contains(schedule.endMin)
    }

    /// 'H:mm'(24시간 · 앞 0 없음).
    package static func clock(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%d:%02d", m / 60, m % 60)
    }

    /// 한국 시각 Date → 그날 분(0~1439). 시각 고르개 값을 서버 분으로 옮긴다.
    package static func minuteOfDay(_ date: Date) -> Int {
        let parts = TeamWeeklyGoal.kstCalendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// 분 → 고르개에 놓을 한국 시각 Date(날짜는 `reference` 의 한국 날).
    package static func date(minute: Int, reference: Date) -> Date {
        let day = TeamWeeklyGoal.koreanDayStart(for: reference)
        return day.addingTimeInterval(TimeInterval(((minute % 1440) + 1440) % 1440 * 60))
    }

    /// 설정 줄 값의 요일: 일곱 다 '매일' · 월~금 '평일' · 토 · 일 '주말' · 그 밖은 '월 · 수 · 금'.
    package static func daysLabel(_ days: Int) -> String {
        let masked = days & everyDay
        if masked == everyDay { return "매일" }
        if masked == weekdaysOnly { return "평일" }
        if masked == weekend { return "주말" }
        return weekdays.indices.filter { contains(masked, $0) }.map { weekdays[$0] }.joined(separator: " · ")
    }
}

/// A11 글(세 기기 같은 글).
package enum FocusScheduleText {
    package static let row = "시간 정해 두기"
    package static let off = "꺼짐"
    package static let description = "정한 시간이 되면 집중 모드가 저절로 켜지고, 끝나면 꺼져요. 한국 시각 기준이에요."
    package static let start = "시작"
    package static let end = "끝"
    package static let nextDay = "다음 날"
    package static let days = "요일"
    package static let manualNote = "정한 시간 중에 손으로 끄면, 그 시간이 끝날 때까지 다시 켜지지 않아요."
    package static let save = "저장"
    package static let turnOff = "정한 시간 끄기"
    package static let saveFailed = "저장하지 못했어요. 잠시 뒤 다시 해 주세요."
    package static let invalid = "시작과 끝을 다르게 골라 주세요."
    package static let noDays = "요일을 하나 이상 골라 주세요."

    /// 화면 읽기 '월요일'.
    package static func weekdaySpoken(_ index: Int) -> String {
        FocusScheduleRules.weekdays.indices.contains(index) ? "\(FocusScheduleRules.weekdays[index])요일" : ""
    }

    /// 설정 줄 오른쪽 값 '평일 22:00 ~ 7:00' · 예약 없음 · 꺼 둠이면 '꺼짐'.
    package static func summary(_ schedule: FocusSchedule?) -> String {
        guard let schedule, schedule.enabled, schedule.days & FocusScheduleRules.everyDay != 0 else { return off }
        return "\(FocusScheduleRules.daysLabel(schedule.days)) \(FocusScheduleRules.clock(schedule.startMin)) ~ \(FocusScheduleRules.clock(schedule.endMin))"
    }

    /// 예약으로 켜져 있을 때 집중 모드 줄 설명 자리 '정한 시간이라 7:00까지 켜져 있어요'(한국 시각).
    package static func onBySchedule(until: Date) -> String {
        "정한 시간이라 \(FocusScheduleRules.clock(FocusScheduleRules.minuteOfDay(until)))까지 켜져 있어요"
    }
}
