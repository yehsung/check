import CheckCore
import CheckMobileShared
import Foundation

// MARK: - 〔1.0.27 · A10 · 대표 #d_nCq1boJMwepR〕 잠금 화면 위젯 — 값 · 글(플랫폼 무관 · macOS 테스트 대상)
//
// 새 위젯을 두지 않는다. 지금 '내 오늘' 에 네모 · 동그라미 · 한 줄, '지금 근무 중' 에 동그라미 크기만 더한다.
// 자료는 홈 화면 위젯과 같은 스냅숏(`WidgetSnapshot`) — 서버 그대로. 멈춤 · 낡음 규칙도 1.0.27 5번 그대로다
// (`AingWidgetMe.stopAt` · `AingWidgetWorking.isStale`). 잠금 화면은 한 빛깔이라 화면(`Widgets/AingLockScreenWidgets.swift`)은
// `.primary` · `.secondary` 단계와 고리만 쓴다.

package enum AingLockText {
    package static let today = AingWidgetText.today
    package static let working = AingWidgetText.stateWorking
    /// 네모 첫 줄 — 근무 중(세는 중)일 때만 '오늘 · 근무 중'.
    package static func header(ticking: Bool) -> String { ticking ? "\(today) · \(working)" : today }
    /// 네모 셋째 줄 '이번 주 24.8/40시간'(목표 없으면 '이번 주 24.8시간').
    package static func week(_ caption: String) -> String { AingWidgetText.weekLine(caption) }
    package static let weekUnit = AingWidgetText.thisWeek
    package static func people(_ count: Int) -> String { AingWidgetText.people(count) }
    /// 그룹 수를 모르거나(명단이 2시간 30분 넘게 낡음 · 그룹 없음 · 앱을 아직 안 엶) — 옛 숫자를 지금 값처럼 보이지 않는다.
    package static let unknown = "–"
    /// 날짜 옆 한 줄 '오늘 1:12'.
    package static func inline(_ seconds: Int?) -> String { "\(today) \(seconds.map(AingLockFormat.clock) ?? unknown)" }
    /// 동그라미(목표) 화면 읽기.
    package static func goalSpoken(_ percent: Int) -> String { AingWidgetText.weekGoalSpoken(percent) }
    /// 동그라미(근무 중 수) 화면 읽기 '근무 중 4명' · 모르면 '근무 중 인원 모름'.
    package static func workingSpoken(_ count: Int?) -> String { count.map { "\(working) \(people($0))" } ?? "\(working) 인원 모름" }
}

package enum AingLockFormat {
    /// 'H:mm'(앞 0 없음) — 한 줄 위젯.
    package static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 3600, (s % 3600) / 60)
    }
}

package enum AingLockModel {
    /// '내 오늘' 잠금 화면 세 크기가 그릴 나(`AingWidgetMyTodayState` 의 `.me` 만). 로그아웃 · 아직 모름 · 소속 없음은 nil.
    package static func me(snapshot: WidgetSnapshot?, at date: Date) -> AingWidgetMe? {
        guard let snapshot, case .me(let me) = AingWidgetMyTodayState(snapshot: snapshot, at: date) else { return nil }
        return me
    }

    /// '지금 근무 중' 동그라미의 수 — 지금 탭에서 고른 그룹의 근무 중 그룹원 수(홈 위젯 '우리 그룹 N' 과 같은 값 · 나는 빼고).
    /// nil(= '–'): 로그아웃 · 명단이 낡음(스냅숏 + 2시간 30분) · 든 그룹 없음(개인 · 소속 없음) · 내 상태를 아직 모름.
    package static func groupWorkingCount(snapshot: WidgetSnapshot?, at date: Date) -> Int? {
        guard let snapshot, !AingWidgetWorking.isStale(generatedAt: snapshot.generatedAt, at: date) else { return nil }
        guard let me = snapshot.me, me.goalHours > 0, me.noGoal != true else { return nil }
        return AingWidgetWorking(snapshot.working, limit: 0, groupWording: snapshot.groupWording == true).teammateCount
    }
}
