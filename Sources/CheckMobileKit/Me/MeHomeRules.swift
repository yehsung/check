import CheckCore
import Foundation

// 〔새 디자인 2단계 · SCREENS §5 · 시안 a-me〕 나 탭 루트 미션 카드 · 이번 주 근무 카드의 숫자 규칙(플랫폼 무관 — 맥 `swift test` 가 잰다).
// 안드로이드 `ui/screens/me/MeHomeRules.kt`(e051a786)와 같은 말 · 같은 규칙이다(.claude/mobile-design-1207/android/stage2-1208/stage2b-me.md §2).
// 숫자는 스토어가 이미 읽은 값만 쓴다(새 서버 호출 없음): 일일 줄 = `MeStore.dailyMissionRows` · 주간 = `MeStore.weeklyWork`.

/// 미션 카드 '오늘' 칸(다 한 일일 줄 / 전체).
package struct MeMissionDaily: Equatable, Sendable {
    package let done: Int
    package let total: Int
}

/// 미션 카드 주간 칸: 머리 · 큰 값 · 막대 채움(0~1).
package struct MeMissionWeekly: Equatable, Sendable {
    package let title: String
    package let value: String
    package let fraction: Double
}

package enum MeHomeRules {
    /// 미션 카드 '오늘' 칸 머리.
    package static let missionDailyCaption = "오늘"

    /// "/6 완료"(큰 숫자 뒤 작은 꼬리).
    package static func missionDailyTail(total: Int) -> String { "/\(total) 완료" }

    /// 오늘 칸: 일일 줄 중 다 한 것(받을 수 있음 · 받음) / 전체. 줄이 없으면(절을 감춘 서버 · 아직 모름) nil — 칸을 세우지 않는다.
    /// 수는 미션 화면 일일 절과 같은 줄(`MeStore.dailyMissionRows` — 날을 넘긴 응답은 새 날 모양)에서 센다.
    package static func missionDaily(_ rows: [DailyMissionStatus.Mission]?) -> MeMissionDaily? {
        guard let rows, !rows.isEmpty else { return nil }
        return MeMissionDaily(done: rows.filter { $0.row.state != .inProgress }.count, total: rows.count)
    }

    /// 주간 칸: 다음 보상 단계까지 남은 근무(미션 화면 주간 게이지와 같은 `WeeklyWorkStatus.gauge`). 다 채웠으면 '이번 주 근무 완료' + 이번 주 근무.
    /// 카드를 안 세우는 서버 · 값 없음(불러오는 중 · 실패)이면 nil.
    package static func missionWeekly(_ status: WeeklyWorkStatus?, shows: Bool) -> MeMissionWeekly? {
        guard shows, let status, let gauge = status.gauge else { return nil }
        let worked = status.displayWorkedSeconds
        if gauge.isComplete {
            return MeMissionWeekly(title: MeText.weeklyDoneTitle, value: NowFormat.hoursMinutesText(worked), fraction: 1)
        }
        let left = max(0, gauge.questHours * 3_600 - worked)
        return MeMissionWeekly(title: "주간 \(gauge.questHours)시간 보상까지", value: NowFormat.hoursMinutesText(left), fraction: gauge.fill)
    }

    /// 미션 카드 읽는 말 한 문장(누르면 미션 화면). 받을 것이 있으면 끝에 "받을 보상 N개".
    package static func missionsCardSpoken(daily: MeMissionDaily?, weekly: MeMissionWeekly?, claimHint: String?) -> String {
        var parts = [MeText.missionsPageTitle]
        if let daily { parts.append("\(missionDailyCaption) \(daily.done)/\(daily.total) 완료") }
        if let weekly { parts.append("\(weekly.title) \(weekly.value)") }
        if let claimHint { parts.append(claimHint) }
        return parts.joined(separator: ", ")
    }

    /// 이번 주 근무 큰 글: 서버의 이번 주 근무(보상 계산과 같은 값). 모르면 '–'(0 으로 지어내지 않는다).
    package static func weekWorkValue(_ status: WeeklyWorkStatus?, shows: Bool) -> String {
        guard shows, let status, status.isUsable else { return "–" }
        return NowFormat.hoursMinutesText(status.displayWorkedSeconds)
    }

    /// 연속 근무 작은 알약 글(시안 '연속 5일'). 읽는 말은 `HeaderStreakCopy.accessibilityLabel`.
    package static func streakPill(days: Int) -> String { "연속 \(max(0, days))일" }
}
