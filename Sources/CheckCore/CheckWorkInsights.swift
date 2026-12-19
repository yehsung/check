import Foundation

// 개인 근무 기록 인사이트(히트맵·주간 회고)의 순수 계산 계층.
// 서버는 work_sessions 원본 행만 주고, 요일/시간대 분해와 주간 요약은 전부 여기서 결정적으로 계산한다
// (뷰·스토어·테스트가 같은 함수를 공유 — 표시와 검증이 어긋나지 않게).
// 모든 시간 경계는 KST(TeamWeeklyGoal.kstCalendar) 규약을 따른다.

/// 파싱을 끝낸 완료 세션 한 건(시작·종료 Date). 히트맵과 회고가 **같은 배열을 나눠 쓰기 위한** 중간 표현이다.
/// 예전에는 두 계산이 각자 원본 행을 훑으며 startedAt/endedAt 을 파싱해 행당 ISO8601 파싱이 4회 일어났고,
/// 그 비용이 전체의 98%를 차지해 2000행(서버 limit 상한)에서 메인스레드가 350ms 넘게 멈췄다.
/// 이제 파싱은 여기서 행당 2회만 하고, 두 계산은 파싱된 값을 재사용한다.
package struct WorkInsightsSession: Equatable {
    package let start: Date
    package let end: Date
    /// 저절로 끝난 까닭(B47 날짜 칸 근무 구간). 사람이 끝냈거나 모르는 어휘면 nil — 다른 계산은 이 값을 보지 않는다.
    package var reason: AutoCloseReason? = nil
}

/// 히트맵과 회고가 **정확히 같은 주**를 보도록 주 경계를 한곳에서만 정하는 계산기.
/// 두 계산이 각자 경계를 세면 같은 패널 안에서 "지난주 32시간"(회고 카드)과 합이 다른 히트맵이 나란히 놓인다
/// — 그런 어긋남이 생길 자리를 아예 없앤다(조회 창 계산도 이 값을 쓴다).
package enum WorkInsightsWeekWindow {
    /// now 가 속한 KST 주의 **직전 주** 창.
    /// - start: 지난주 월요일 00:00, - end: 이번 주 월요일 00:00(배타), - previousStart: 그 전주 월요일 00:00
    ///   (회고의 '전주 대비 증감' 비교선이자 서버 조회 창의 시작).
    package static func lastWeek(now: Date) -> (start: Date, end: Date, previousStart: Date)? {
        let calendar = TeamWeeklyGoal.kstCalendar
        let thisWeekStart = TeamWeeklyGoal.koreanWeekStart(for: now)
        guard let start = calendar.date(byAdding: .weekOfYear, value: -1, to: thisWeekStart),
              let previousStart = calendar.date(byAdding: .weekOfYear, value: -2, to: thisWeekStart)
        else {
            return nil
        }
        return (start, thisWeekStart, previousStart)
    }
}

/// 개인 근무 리듬 히트맵: 요일(0=월 … 6=일) × 시간대(0…23) 칸에 **지난주 한 주** 동안 근무한 초.
/// 세션이 여러 시간대·여러 날에 걸치면 경계로 쪼개 각 칸에 실제로 머문 초만 넣는다.
package struct WorkRhythmHeatmap: Equatable {
    package static let dayCount = 7
    package static let hourCount = 24

    /// buckets[요일][시간] = 누적 초. 한 주만 집계하므로 한 칸의 최대는 정확히 3600초다.
    package var buckets: [[Int]]
    /// 전체 누적 초(= 지난주 총 근무 초. 회고 카드의 totalSeconds 와 같은 값이다).
    package var totalSeconds: Int

    package static var empty: WorkRhythmHeatmap {
        WorkRhythmHeatmap(
            buckets: Array(repeating: Array(repeating: 0, count: hourCount), count: dayCount),
            totalSeconds: 0
        )
    }

    /// 가장 진한 칸의 초(0이면 데이터 없음). 색 농도의 분모는 **이 값이 아니라** 3600초 고정이다
    /// — 진하기가 "그 시간대를 얼마나 채웠는지"를 그대로 뜻하도록(사람마다·주마다 기준이 흔들리지 않게).
    /// 여기 남은 건 요약/검증용 지표다.
    package var maxBucketSeconds: Int {
        buckets.reduce(0) { partial, row in max(partial, row.max() ?? 0) }
    }

    /// 지난주 중 가장 근무가 많았던 (요일, 시간) — 표시 문구용. 데이터가 없으면 nil.
    package var peakSlot: (day: Int, hour: Int)? {
        var best: (day: Int, hour: Int, seconds: Int)?
        for day in 0..<Self.dayCount {
            for hour in 0..<Self.hourCount where buckets[day][hour] > (best?.seconds ?? 0) {
                best = (day, hour, buckets[day][hour])
            }
        }
        guard let best else { return nil }
        return (best.day, best.hour)
    }

    /// 완료 세션 목록에서 히트맵을 만든다.
    /// - sessions: 완료(ended_at 있음) 세션 행. 미완료 행은 무시한다.
    /// - now: 기준 시각. 이 시점이 속한 주의 **직전 주**가 집계 대상이다(같은 패널의 회고 카드와 같은 주).
    ///
    /// 집계 창은 WorkInsightsWeekWindow.lastWeek 하나뿐이다(지난주 월요일 00:00 ~ 이번 주 월요일 00:00).
    /// 창에 걸친 세션은 겹치는 구간만 쓰고, 그 구간을 다시 KST 시간 경계로 쪼개 각 (요일, 시간) 칸에 실제로
    /// 머문 초만 더한다 — 자정/정시 경계를 넘긴 세션이 한 칸에 통째로 몰려 리듬을 왜곡하지 않게 하는 것이
    /// 이 함수의 존재 이유다.
    /// 예전에는 최근 8주를 합산했는데, 그러면 한 칸에 다른 주 기여가 겹겹이 얹혀 "어제 일요일에 쭉 일했는데
    /// 왜 시간대마다 색이 다르냐"가 된다(회귀 지점). 한 주만 보면 한 칸의 최대가 정확히 3600초로 고정된다.
    package static func build(sessions: [WorkSessionRow], now: Date) -> WorkRhythmHeatmap {
        build(parsed: WorkInsightsDate.parseSessions(sessions), now: now)
    }

    /// 파싱을 끝낸 세션으로 히트맵을 만든다(회고와 파싱 결과를 공유하는 실제 계산 경로).
    package static func build(parsed sessions: [WorkInsightsSession], now: Date) -> WorkRhythmHeatmap {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard let window = WorkInsightsWeekWindow.lastWeek(now: now) else { return .empty }

        var buckets = Array(repeating: Array(repeating: 0, count: hourCount), count: dayCount)
        var total = 0

        for session in sessions {
            // 창 밖(그 전주 이전이거나 이번 주)이면 버리고, 걸치면 겹치는 구간만 남긴다.
            // 창의 끝이 이미 과거(이번 주 월요일 00:00)라 진행 중 세션의 '지금 이후'가 새어 들어올 자리도 없다.
            var cursor = max(session.start, window.start)
            let end = min(session.end, window.end)
            guard cursor < end else { continue }

            while cursor < end {
                guard let hourStart = WorkInsightsCalendar.hourStart(for: cursor),
                      let nextHour = calendar.date(byAdding: .hour, value: 1, to: hourStart),
                      nextHour > cursor
                else {
                    break
                }
                let sliceEnd = min(nextHour, end)
                guard sliceEnd > cursor else { break }
                let seconds = Int(sliceEnd.timeIntervalSince(cursor))
                if seconds > 0 {
                    buckets[WorkInsightsCalendar.weekdayIndex(for: hourStart)][calendar.component(.hour, from: hourStart)] += seconds
                    total += seconds
                }
                cursor = sliceEnd
            }
        }

        return WorkRhythmHeatmap(buckets: buckets, totalSeconds: total)
    }
}

/// 지난주 회고 요약. 월요일 첫 팝오버에 배너로 한 번 안내하고, 개인 기록 패널에서 언제든 다시 볼 수 있다.
package struct WeeklyRetro: Equatable {
    /// 회고 대상 주의 시작(KST 월요일 00:00).
    package let weekStart: Date
    /// 그 주 총 근무 초.
    package let totalSeconds: Int
    /// 그 주의 1인 주간 목표 초(비교선).
    package let goalSeconds: Int
    /// 그 전 주 총 근무 초(증감 표시용).
    package let previousWeekSeconds: Int
    /// 완료 세션 수.
    package let sessionCount: Int
    /// 가장 많이 일한 요일(0=월). 데이터 없으면 nil.
    package let busiestDayIndex: Int?
    /// 그 요일의 근무 초.
    package let busiestDaySeconds: Int

    /// 목표 달성 여부.
    package var metGoal: Bool { goalSeconds > 0 && totalSeconds >= goalSeconds }

    /// 전주 대비 증감 초(양수면 더 일함). 전주가 0이면 증감 표시는 하지 않는다.
    package var deltaSeconds: Int { totalSeconds - previousWeekSeconds }

    /// 주 집계는 그대로 두고 목표선만 갈아 끼운 사본.
    /// 팀 목표(teams.weekly_goal_hours)는 멤버십 응답이 도착해야 확정되는데, 콜드 런치 첫 팝오버에서는
    /// 인사이트 응답이 그보다 먼저 올 수 있어 회고가 기본 목표(40시간)로 굳는다. 목표에 의존하는 값은
    /// goalSeconds(와 그 파생 metGoal)뿐이므로, 세션을 다시 받아 오지 않고 이 사본으로 목표선만 바로잡는다.
    package func withGoal(_ goalSeconds: Int) -> WeeklyRetro {
        WeeklyRetro(
            weekStart: weekStart,
            totalSeconds: totalSeconds,
            goalSeconds: goalSeconds,
            previousWeekSeconds: previousWeekSeconds,
            sessionCount: sessionCount,
            busiestDayIndex: busiestDayIndex,
            busiestDaySeconds: busiestDaySeconds
        )
    }

    /// 완료 세션 목록에서 지난주 회고를 만든다.
    /// - sessions: 최근 세션 행(지난주+그 전주를 포함할 만큼 넉넉히).
    /// - now: 기준 시각. 이 시점이 속한 주의 '직전 주'가 회고 대상이다.
    /// - goalSeconds: 현재 1인 주간 목표 초.
    /// 지난주 근무가 전혀 없으면 nil(보여줄 회고가 없다).
    ///
    /// 주 경계에 걸친 세션(일요일 밤~월요일 새벽)은 겹치는 구간만 클리핑해 귀속한다 — 저장된
    /// duration_seconds 를 통째로 쓰면 지난주 합이 옆 주 근무까지 삼킨다(서버 clippedContribution 과 동일 규약).
    package static func build(sessions: [WorkSessionRow], now: Date, goalSeconds: Int) -> WeeklyRetro? {
        build(parsed: WorkInsightsDate.parseSessions(sessions), now: now, goalSeconds: goalSeconds)
    }

    /// 파싱을 끝낸 세션으로 회고를 만든다(히트맵과 파싱 결과를 공유하는 실제 계산 경로).
    package static func build(parsed sessions: [WorkInsightsSession], now: Date, goalSeconds: Int) -> WeeklyRetro? {
        let calendar = TeamWeeklyGoal.kstCalendar
        // 주 경계는 히트맵과 **같은 헬퍼**에서만 얻는다 — 두 곳이 각자 세면 회고 합계와 히트맵 합이 어긋난다.
        guard let window = WorkInsightsWeekWindow.lastWeek(now: now) else { return nil }
        let lastWeekStart = window.start
        let thisWeekStart = window.end
        let previousWeekStart = window.previousStart

        var dayTotals = Array(repeating: 0, count: WorkRhythmHeatmap.dayCount)
        var total = 0
        var sessionCount = 0
        var previousTotal = 0

        for session in sessions {
            let started = session.start
            let ended = session.end
            // 회고가 보는 창은 '지난주 + 그 전주' 2주뿐이다(조회 창도 딱 그만큼이지만, 이번 주 행과
            // 경계에 맞닿기만 한 행은 여기서 걸러 낸다 — 하루 경계로 쪼개 봐야 전부 버려질 뿐이다).
            guard ended > previousWeekStart, started < thisWeekStart else { continue }

            // 지난주 [lastWeekStart, thisWeekStart) 와 겹치는 구간을 하루 경계로 쪼개 요일별로 더한다.
            var cursor = max(started, lastWeekStart)
            let weekEnd = min(ended, thisWeekStart)
            if cursor < weekEnd {
                sessionCount += 1
                while cursor < weekEnd {
                    let dayStart = TeamWeeklyGoal.koreanDayStart(for: cursor)
                    guard let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart), nextDay > cursor else {
                        break
                    }
                    let sliceEnd = min(nextDay, weekEnd)
                    guard sliceEnd > cursor else { break }
                    let seconds = Int(sliceEnd.timeIntervalSince(cursor))
                    if seconds > 0 {
                        dayTotals[WorkInsightsCalendar.weekdayIndex(for: dayStart)] += seconds
                        total += seconds
                    }
                    cursor = sliceEnd
                }
            }

            // 그 전 주 [previousWeekStart, lastWeekStart) 합(증감 비교선)도 같은 클리핑 규약으로 센다.
            let previousStart = max(started, previousWeekStart)
            let previousEnd = min(ended, lastWeekStart)
            if previousEnd > previousStart {
                previousTotal += Int(previousEnd.timeIntervalSince(previousStart))
            }
        }

        guard total > 0 else { return nil }

        // 최다 근무 요일. 동률이면 앞선 요일(월요일 쪽)이 이기도록 강부등호로 갱신한다.
        var busiestDayIndex: Int?
        var busiestDaySeconds = 0
        for index in 0..<WorkRhythmHeatmap.dayCount where dayTotals[index] > busiestDaySeconds {
            busiestDayIndex = index
            busiestDaySeconds = dayTotals[index]
        }

        return WeeklyRetro(
            weekStart: lastWeekStart,
            totalSeconds: total,
            goalSeconds: goalSeconds,
            previousWeekSeconds: previousTotal,
            sessionCount: sessionCount,
            busiestDayIndex: busiestDayIndex,
            busiestDaySeconds: busiestDaySeconds
        )
    }
}

/// 최근 13주(이번 주 + 지난 12주)의 **일별** 근무 초 — 깃허브 잔디와 같은 모양(주 열 × 요일 행)의 순수 데이터.
/// 히트맵(지난주 한 주의 시간대)과 회고(지난주 합계)가 답하지 못하는 "요즘 꾸준히 일하고 있나"를 한눈에 보이는 것이
/// 존재 이유다(이슈 #3). 서버 조회 창을 이만큼 넓혀 같은 세션 배열에서 계산하므로, 세션을 KST 일 경계로 쪼개
/// 귀속하는 규칙은 회고의 하루 클리핑과 정확히 같다 — 자정을 넘긴 세션이 한 날에 통째로 몰리면 잔디가 거짓말한다.
package struct WorkDailyGrid: Equatable, Sendable {
    /// 기본 창 폭(주). 이번 주 열 하나 + 지난 12주 = 13열(팝오버 폭 안에 16pt 칸으로 들어가는 최대치).
    package static let defaultWeeks = 13
    /// 잔디 농도의 분모(초) = 하루 8시간. 히트맵의 3600초 고정 분모와 같은 철학이다 — 자기 최대값 기준
    /// 상대 농도로 두면 같은 8시간이 그 주 다른 날에 따라 색이 달라지고, 사람마다 기준이 흔들린다.
    package static let fullDaySeconds = 8 * 3_600

    /// 가장 오래된 주의 월요일 00:00(KST). 열 인덱스 0 의 시작이자 툴팁·월 라벨 날짜 계산의 원점.
    package let weekStart: Date
    /// 열 수(주). empty 는 0.
    package let weeks: Int
    /// seconds[주][요일 0=월 … 6=일] = 그 날 근무한 초. 미래 칸은 항상 0 이지만 "0 = 근무 없음"과 구분하기 위해
    /// 센티널을 쓰지 않고 isFuture(week:weekday:) 로 따로 가른다(값 배열은 어느 소비자든 그대로 합산해도 안전).
    package var seconds: [[Int]]
    /// 오늘까지의 날 수(weekStart 부터 오늘 포함). 이 값 이상인 칸(주×7+요일)은 미래다.
    package let days: Int
    /// segments[주][요일] = 그날 머문 근무 구간(시작 순). 날짜 칸을 누르면 보이는 '몇 시~몇 시 · 자동 종료'(B47)의 재료.
    /// 비어 있으면(옛 생성 자리·빈 창) 칸을 눌러도 펼칠 것이 없다.
    package var segments: [[[WorkDaySegment]]] = []

    package static let empty = WorkDailyGrid(weekStart: .distantPast, weeks: 0, seconds: [], days: 0)

    /// (주, 요일) 칸의 근무 구간. 형이 어긋나도 크래시 없이 빈 배열.
    package func segments(week: Int, weekday: Int) -> [WorkDaySegment] {
        guard week >= 0, weekday >= 0, week < segments.count, weekday < segments[week].count else { return [] }
        return segments[week][weekday]
    }

    /// 전체 누적 초. 패널 자리 문구 판정(지난주가 비어도 잔디에 기록이 있으면 본문을 그린다)에 쓴다.
    package var totalSeconds: Int {
        seconds.reduce(0) { $0 + $1.reduce(0, +) }
    }

    /// (주, 요일) 칸이 오늘보다 뒤인지. 범위 밖 인덱스도 미래로 취급해 뷰가 어떤 인덱스로 물어도 안전하다.
    package func isFuture(week: Int, weekday: Int) -> Bool {
        week * WorkRhythmHeatmap.dayCount + weekday >= days
    }

    /// (주, 요일) 칸의 KST 날짜(그 날 00:00). 툴팁 "9월 3일" 표기용.
    package func date(week: Int, weekday: Int) -> Date? {
        TeamWeeklyGoal.kstCalendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + weekday, to: weekStart)
    }

    /// 잔디 칸 툴팁의 값 문구. 0 은 "근무 없음"(옅은 바탕 칸을 가리켰을 때 "0시간 00분"보다 뜻이 분명하다),
    /// 그 외는 헤더와 같은 "4시간 12분" 표기. 그리드 뷰가 날짜를 앞에 붙여 "9월 3일 · 4시간 12분"이 된다.
    package static func tooltipValueText(_ seconds: Int) -> String {
        seconds > 0 ? MenuBarStatusFormatter.hoursMinutes(seconds) : "근무 없음"
    }

    /// 창의 시작 = now 가 속한 KST 주의 월요일 − (weeks − 1)주. 이번 주가 마지막 열이 되도록 잡는다.
    package static func windowStart(now: Date, weeks: Int = defaultWeeks) -> Date? {
        let thisWeekStart = TeamWeeklyGoal.koreanWeekStart(for: now)
        return TeamWeeklyGoal.kstCalendar.date(byAdding: .weekOfYear, value: -(max(1, weeks) - 1), to: thisWeekStart)
    }

    /// 파싱을 끝낸 완료 세션 + 진행 중 세션으로 잔디를 만든다.
    /// - parsed: 완료 세션(히트맵·회고와 공유하는 파싱 결과).
    /// - now: 기준 시각. 창은 [이번 주 월요일 − (weeks−1)주, now) 이고, now 가 속한 날이 마지막 유효 칸이다.
    /// - ongoingStart: 진행 중인 내 세션의 시작(없으면 nil). 서버는 완료 세션만 주므로 이 값이 없으면 오늘 칸이
    ///   퇴근 전까지 비어 있다 — 헤더가 이미 세고 있는 오늘 근무가 잔디에만 없으면 "왜 오늘은 회색이냐"가 된다.
    ///   '지금까지'만 더한다(미래는 세지 않는다).
    package static func build(
        parsed: [WorkInsightsSession],
        now: Date,
        ongoingStart: Date? = nil,
        weeks: Int = defaultWeeks
    ) -> WorkDailyGrid {
        let calendar = TeamWeeklyGoal.kstCalendar
        let weeks = max(1, weeks)
        guard let weekStart = windowStart(now: now, weeks: weeks),
              let todayOffset = calendar.dateComponents([.day], from: weekStart, to: TeamWeeklyGoal.koreanDayStart(for: now)).day
        else {
            return .empty
        }
        let dayCount = WorkRhythmHeatmap.dayCount
        var seconds = Array(repeating: Array(repeating: 0, count: dayCount), count: weeks)
        var segments = Array(repeating: Array(repeating: [WorkDaySegment](), count: dayCount), count: weeks)

        var sessions = parsed
        if let ongoingStart, ongoingStart < now {
            sessions.append(WorkInsightsSession(start: ongoingStart, end: now))
        }

        for session in sessions {
            // 창 앞쪽(12주보다 오래된 구간)은 버리고, 끝은 now 로 자른다 — 시계가 앞선 기기가 남긴 '미래' 종료가
            // 들어와도 오늘 뒤의 칸으로 새지 않는다(미래 칸 = 0 불변식).
            var cursor = max(session.start, weekStart)
            let end = min(session.end, now)
            guard cursor < end else { continue }

            // 회고(WeeklyRetro.build)와 같은 하루 경계 클리핑 — 자정을 넘긴 세션은 두 날에 실제 머문 초만큼 나뉜다.
            while cursor < end {
                let dayStart = TeamWeeklyGoal.koreanDayStart(for: cursor)
                guard let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart), nextDay > cursor else { break }
                let sliceEnd = min(nextDay, end)
                guard sliceEnd > cursor else { break }
                let slice = Int(sliceEnd.timeIntervalSince(cursor))
                if slice > 0,
                   let offset = calendar.dateComponents([.day], from: weekStart, to: dayStart).day,
                   offset >= 0, offset < weeks * dayCount {
                    seconds[offset / dayCount][offset % dayCount] += slice
                    // 구간은 잘린 조각이 아니라 **원래 시작·끝**을 담는다 — 자정을 넘긴 근무는 두 날 모두에 같은 구간으로
                    // 보이고, 글이 '전날'·'다음 날'을 붙인다(WorkDaySegmentText). 진행 중이면 끝이 없다(nil = 지금).
                    let ongoing = ongoingStart != nil && session.start == ongoingStart && session.end == now
                    segments[offset / dayCount][offset % dayCount].append(
                        WorkDaySegment(start: session.start, end: ongoing ? nil : session.end, reason: session.reason))
                }
                cursor = sliceEnd
            }
        }

        for week in segments.indices {
            for day in segments[week].indices where segments[week][day].count > 1 {
                segments[week][day].sort { $0.start < $1.start }
            }
        }
        return WorkDailyGrid(weekStart: weekStart, weeks: weeks, seconds: seconds, days: todayOffset + 1, segments: segments)
    }
}

/// 최근 13주(이번 주 + 지난 12주)의 **일별 AI 토큰** — 근무 잔디(WorkDailyGrid)와 같은 모양(주 열 × 요일 행), 값은 토큰(이슈 #3 의
/// 토큰 절반). 원천은 셋을 날짜별로 합친 맵이다(TokenDailyMerge — Codex 는 계정 우선 규칙 `CodexEffectiveRule.day`, 서버 vs 로컬은
/// 큰 쪽): 서버 일별 표(기기 합, 지난 달까지 기억) · 이 맥의 로컬 일별 맵(현재 월 + 48시간, 오늘은 서버보다 최신) ·
/// Codex 계정 버킷(다른 기기·클라우드 포함, ~70일).
/// 창·미래 칸·툴팁 날짜 규칙은 근무 잔디와 정확히 같아야 한다 — 같은 패널에 두 잔디가 나란히 서므로 하루만 어긋나도 결함으로 보인다.
package struct TokenDailyGrid: Equatable, Sendable {
    /// 잔디 농도의 분모(토큰/일) = **5천만 고정**. 근무 잔디의 8시간·히트맵의 3600초와 같은 철학(자기 최대값 기준이면 사람마다·
    /// 주마다 기준이 흔들린다). 근거: 2026년 8월 실측에서 헤비 유저(월 1.6B·2.7B·3.2B — 20260902090000 머리 주석)의 하루 최대치가
    /// 이 언저리였다 — 그 이상은 가장 진한 칸으로 클램프되고, 하루 1,250만(1/4) 이하가 첫 단계다.
    package static let fullDayTokens = 50_000_000

    /// 가장 오래된 주의 월요일 00:00(KST). 근무 잔디와 같은 원점(WorkDailyGrid.windowStart).
    package let weekStart: Date
    /// 열 수(주). empty 는 0.
    package let weeks: Int
    /// tokens[주][요일 0=월 … 6=일] = 그 날 유효 토큰. 미래 칸은 항상 0(isFuture 로 가른다 — 근무 잔디와 같은 규약).
    package var tokens: [[Int]]
    /// 오늘까지의 날 수(weekStart 부터 오늘 포함). 이 값 이상인 칸은 미래다.
    package let days: Int

    package static let empty = TokenDailyGrid(weekStart: .distantPast, weeks: 0, tokens: [], days: 0)

    /// 전체 누적 토큰(검증·요약용).
    package var totalTokens: Int {
        tokens.reduce(0) { $0 + $1.reduce(0, +) }
    }

    /// (주, 요일) 칸이 오늘보다 뒤인지. 범위 밖 인덱스도 미래로 취급한다(WorkDailyGrid 와 같다).
    package func isFuture(week: Int, weekday: Int) -> Bool {
        week * WorkRhythmHeatmap.dayCount + weekday >= days
    }

    /// 서버 조회가 **실패**했을 때 쓰는 겹치기: 이 잔디(로컬 몫으로 새로 지은 것)에 직전 잔디(서버 몫이 살아 있는 값)를
    /// **칸별 max** 로 얹는다. 예전에는 직전 잔디를 통째로 물려줬는데, 그러면 조회가 실패한 사이 자란 오늘 칸의 로컬 값이
    /// 반영되지 않아 잔디가 그 자리에 얼어붙었다(손에 있는 값을 쓰지 않았다). 반대로 로컬만 쓰면 지난 달·다른 기기 몫
    /// (서버만 아는 값)이 통째로 사라진다 — 그래서 둘의 큰 쪽이다(TokenDailyMerge.merged 와 같은 규칙, 격자 단위 판).
    /// 창(weekStart·weeks)이 다르면 칸의 뜻이 달라 잘못된 날에 값이 얹히므로 겹치지 않는다. 미래 칸도 건너뛴다
    /// (직전 잔디가 더 뒤 시각에 지어졌다면 이 잔디의 미래 칸에 값이 들어와 '미래 칸 = 0' 불변식이 깨진다).
    package func overlaying(_ other: TokenDailyGrid) -> TokenDailyGrid {
        guard weeks > 0, other.weeks == weeks, other.weekStart == weekStart else { return self }
        var merged = self
        for week in 0..<weeks {
            for weekday in 0..<WorkRhythmHeatmap.dayCount where !isFuture(week: week, weekday: weekday) {
                merged.tokens[week][weekday] = max(tokens[week][weekday], other.tokens[week][weekday])
            }
        }
        return merged
    }

    /// 잔디 칸 툴팁의 값 문구. 0 은 "사용 없음"(옅은 바탕 칸을 가리켰을 때 "0 토큰"보다 뜻이 분명하다), 그 외는 토큰 행과 같은
    /// 콤마 전체 숫자 + "토큰"(축약 없음 — 순위판·내 행이 전부 전체 숫자라 여기만 "1.2M" 이면 단위가 어긋나 보인다).
    /// 그리드 뷰가 날짜를 앞에 붙여 "9월 3일 · 12,345,678 토큰"이 된다.
    package static func tooltipValueText(_ tokens: Int) -> String {
        tokens > 0 ? "\(TokenNumberFormatter.grouped(tokens)) 토큰" : "사용 없음"
    }

    /// Date → KST 'YYYY-MM-DD'(claudeDaily/codexDaily·서버 day 컬럼과 같은 축). 서버 조회의 since 와 칸 귀속이 이 문자열을 쓴다.
    package static func dayString(_ date: Date) -> String {
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// 'YYYY-MM-DD' → 그 날 KST 00:00. 형이 어긋나면 nil(그 키는 버린다 — 잔디 전체를 못 그리는 것보다 낫다).
    package static func date(fromDay day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var c = DateComponents()
        c.year = parts[0]
        c.month = parts[1]
        c.day = parts[2]
        return TeamWeeklyGoal.kstCalendar.date(from: c)
    }

    /// 날짜별 토큰 맵으로 잔디를 만든다. 창은 근무 잔디와 같은 [이번 주 월요일 − (weeks−1)주, 오늘] 이고, 창 밖·미래 날짜는
    /// 버린다(시계가 앞선 기기가 서버에 남긴 '내일' 행이 미래 칸을 칠하지 않게 — 미래 칸 = 0 불변식).
    package static func build(daily: [String: Int], now: Date, weeks: Int = WorkDailyGrid.defaultWeeks) -> TokenDailyGrid {
        let calendar = TeamWeeklyGoal.kstCalendar
        let weeks = max(1, weeks)
        guard let weekStart = WorkDailyGrid.windowStart(now: now, weeks: weeks),
              let todayOffset = calendar.dateComponents([.day], from: weekStart, to: TeamWeeklyGoal.koreanDayStart(for: now)).day
        else {
            return .empty
        }
        let dayCount = WorkRhythmHeatmap.dayCount
        let days = todayOffset + 1
        var tokens = Array(repeating: Array(repeating: 0, count: dayCount), count: weeks)
        for (day, value) in daily where value > 0 {
            guard let date = date(fromDay: day),
                  let offset = calendar.dateComponents([.day], from: weekStart, to: date).day,
                  offset >= 0, offset < weeks * dayCount, offset < days
            else { continue }
            tokens[offset / dayCount][offset % dayCount] += value
        }
        return TokenDailyGrid(weekStart: weekStart, weeks: weeks, tokens: tokens, days: days)
    }
}

/// 토큰 잔디의 세 원천을 날짜별 **유효 토큰** 한 맵으로 합치는 순수 규칙(스토어·테스트가 같은 함수를 쓴다).
/// 유효 토큰 = claude 합 + Codex 유효값(`CodexEffectiveRule.day`: 계정이 반영된 날은 계정 버킷, 마지막 버킷 날은 큰 쪽, 그 뒤는 로컬)
/// — 서버 보드 RPC(20260906120000)의 계정 우선 산식을 하루 단위로 옮긴 것이다. v0.2.41 의 `max(로컬, 계정)` 은 포크 복사본으로
/// 부푼 로컬을 그대로 잔디에 물들였다(CodexEffectiveRule 머리 주석).
package enum TokenDailyMerge {
    /// 서버 일별 행(기기별)을 날짜별로 합친다. claude/codex 로컬 합은 기기 **sum**(각 맥의 자기 로그), codex_account 는 기기 간 **max**
    /// (모든 맥이 같은 계정값을 올리므로 더하면 기기 수만큼 뻥튀기 — 월 표와 같은 성질). null 인 기기는 max 에서 빠진다.
    /// 마지막 버킷 날짜 = codex_account 가 non-null 인 가장 늦은 day(잔디는 달을 가르지 않으므로 조회 범위 전체에서).
    /// Codex 로컬은 **UTC 축 값**(codex_utc_total)을 쓰고, 구클라 행(null)은 KST 값(codex_total)으로 후퇴한다(v0.2.43 — 계정 버킷과
    /// 같은 축이어야 꼬리·마지막 날 차분이 9시간 어긋난 채 겹치지 않는다; 서버 산식의 `coalesce(codex_utc_total, codex_total)` 와 같은 규칙).
    ///
    /// `accountShareRatio`(기본 1.0): 공유 Codex 계정 사용자의 **계정 버킷만** 내 몫으로 줄이는 비율
    /// (`TokenRowDisplayRule.accountShareRatio` = 서버가 준 내 몫 ÷ 이 맥이 본 계정 월합). 이 인자가 없던 동안
    /// 공유 사용자의 '내 잔디'는 사실 **'계정의 잔디'** 였다 — 팝오버만 고치면 같은 화면에서 또 어긋난다.
    /// 곱하는 자리는 계정 버킷 하나뿐이고 **로컬 몫에는 곱하지 않는다**: 로컬은 이미 내 것이고, 서버도 꼬리에는
    /// share_ratio 가 아니라 과다계상 축소율 `tail_factor` 만 건다(20260912143000:490-500).
    ///
    /// **비율 하나를 조회 범위 전체(잔디 13주 ≈ 3~4개 달)에 건다 — 의도한 근사다.** 비율은 '이번 달' 보드 행
    /// 하나에서 나오고, 지난 달치를 맞추려면 달마다 무거운 보드 RPC 를 더 쏴야 한다(무료 플랜) — 맥
    /// `WorkTimerStoreInsights` 와 **같은 근사, 같은 이유**다. 여기를 '이번 달 버킷만 줄이게' 고치면 공유 사용자
    /// 잔디의 앞 2~3개 달이 계정 전체로 되돌아간다(`v0336PhoneRatioReachesEveryMonthInTheWindow` 가 그 변형을 잡는다).
    ///
    /// 근사의 **정확한 한계**(v0.3.36 리뷰 2 — 예전 주석의 "공유 관계는 상시적이라 지난 달에도 대체로 같다"는
    /// 절반만 맞다): 상시적인 것은 공유 *관계*이고, 이 비율이 재는 것은 *월중 누적 지분비*다. 서버의 `share_ratio` 는
    /// `codex_account_group()` 이 **그 달치 로컬만** 모아 나눈 값이라(`where d.month = p_month`) KST 달이 바뀌면
    /// 분자·분모가 0 부터 다시 쌓인다. 그래서 달의 첫 며칠 값은 표본이 아니라 잡음이고(안 쓴 멤버 0 · 맨 먼저 쓴 멤버 ≈1),
    /// 그것을 창 전체에 걸면 지난 달의 정확하던 칸까지 매달 초 통째로 뒤집힌다.
    /// 그 구간을 건너뛰는 책임은 **재는 쪽**에 있다 — 폰은 `TokenRowDisplayRule.shareRatioMonthIsYoung` 로 월초
    /// 며칠간 다시 재지 않고 직전에 잰 비율을 그대로 건다. 이 함수는 받은 비율을 창 전체에 곱할 뿐이다.
    package static func serverTotals(_ rows: [TokenUsageDailyRow], accountShareRatio: Double = 1.0) -> [String: Int] {
        let (claude, codexLocal, codexAccount) = fold(rows)
        // 마지막 버킷 날짜는 **축소 전** 키 집합으로 정한다 — 버킷의 '존재 여부'만 쓰는 값이라 비율이 0.27 이어도
        // 날짜가 달라지면 안 된다(날짜가 밀리면 그 앞의 칸이 통째로 로컬로 갈아타 잔디 모양이 바뀐다).
        let lastDay = codexAccount.keys.max()
        var result: [String: Int] = [:]
        for day in Set(claude.keys).union(codexLocal.keys).union(codexAccount.keys) {
            let bucket = codexAccount[day].map { TokenRowDisplayRule.scaledAccountBucket($0, ratio: accountShareRatio) }
            result[day] = (claude[day] ?? 0)
                + CodexEffectiveRule.day(day, local: codexLocal[day] ?? 0, accountBucket: bucket, accountLastDay: lastDay)
        }
        return result
    }

    /// 서버 일별 행을 세 맵으로 접는 **단 하나의 자리**. claude/codexLocal 은 기기 sum(각 맥의 자기 로그), codexAccount 는
    /// 날짜별 기기 간 max(모든 맥이 같은 계정값을 올리므로 더하면 기기 수만큼 뻥튀기 — 서버 device_totals 의
    /// `max(d.codex_account_month)` 와 같은 성질). null 인 기기는 max 에서 빠진다.
    ///
    /// 왜 따로 뺐나: 아래 `accountBucketSum` 이 **같은 fold** 를 쓰게 하기 위해서다. 폰의 공유 비율은 '내 몫 ÷ 이 fold 가
    /// 만든 계정 버킷의 그 달 합' 이므로, 분모를 다른 루프로 만들면 두 규칙이 갈릴 자리가 생기고(기기 간 max 를 sum 으로
    /// 잘못 적는 순간 비율이 기기 수만큼 작아진다) 잔디가 조용히 어두워진다.
    private static func fold(_ rows: [TokenUsageDailyRow])
        -> (claude: [String: Int], codexLocal: [String: Int], codexAccount: [String: Int]) {
        var claude: [String: Int] = [:]
        var codexLocal: [String: Int] = [:]
        var codexAccount: [String: Int] = [:]
        for row in rows {
            claude[row.day, default: 0] += max(0, row.claudeTotal)
            codexLocal[row.day, default: 0] += max(0, row.codexUtcTotal ?? row.codexTotal)
            if let account = row.codexAccount {
                codexAccount[row.day] = max(codexAccount[row.day] ?? 0, account)
            }
        }
        return (claude, codexLocal, codexAccount)
    }

    /// 'YYYY-MM' 달의 **계정 버킷 합**(날짜별 기기 간 max 를 그 달에 대해 더한 값). 폰의 공유 비율 분모다.
    ///
    /// 왜 폰에만 필요한가: 맥의 분모는 `TokenRowDisplayRule.accountShareRatio(server:account:currentMonth:)` 가 쓰는
    /// **이 맥의 로컬 계정 스냅샷**(`CodexAccountUsage.monthTotal`)인데, **폰에는 로컬 스캐너가 없다** — `CodexAccountUsage`
    /// 자체가 만들어지지 않는다. 폰이 계정 사용량을 관측하는 유일한 통로가 서버 일별 버킷이라 그것으로 분모를 만든다.
    /// (서버가 주는 `share_ratio` 를 그대로 쓰면 안 된다 — 그쪽 분모는 그룹 max 스냅샷이라 내 버킷에 곱하면 어긋난다.
    ///  2026-09-22 실측으로 11명 중 3명이 갈렸다: 맥주 0.0522 vs 0.0508 · 수 빈 0.3341 vs 0.2708 · 킹재영 0.5960 vs 0.4357.)
    ///
    /// 달 가르기는 **날짜 키 문자열 접두어**(`day.hasPrefix(month + "-")`)다. 분자(`codex_account_month`)도
    /// `CodexAccountUsage.monthTotal` 의 같은 접두어 합이고 서버 재료도 `like p_month || '-%'` 다 — 셋이 한 규칙이라
    /// `Date` 로 재계산하면 그 순간 서버와 갈린다(계정 버킷 키는 UTC 일자인데 월 키는 KST 다).
    package static func accountBucketSum(_ rows: [TokenUsageDailyRow], month: String) -> Int {
        let prefix = month + "-"
        return fold(rows).codexAccount.reduce(0) { $0 + ($1.key.hasPrefix(prefix) ? $1.value : 0) }
    }

    /// 이 맥의 로컬 일별 유효 토큰: claudeDaily + Codex 유효값(**UTC 축 맵** `codexDailyOnAccountAxis` 와 계정 버킷을 `CodexEffectiveRule.day` 로).
    /// 계정 버킷도 UTC 일자 키라 같은 축이다(v0.2.43 — 예전엔 KST 맵을 같은 문자열 키로 견줘 9시간이 어긋났다). 버킷은 ~70일이라 현재 월
    /// 밖의 Codex 날도 채워 준다(로컬 UTC 맵은 전월 마지막 UTC 일부터). 마지막 버킷 날짜는 스냅샷 전체의 최신 버킷(`latestBucketDate`).
    /// Claude 칸은 KST 자정 하루, Codex 칸은 UTC 하루(KST 오전 9시 경계)를 같은 날짜 라벨로 그린다 — 툴팁 `TokenUsageMonthly.tokenDayAxisNote`.
    ///
    /// `accountShareRatio` 의 뜻과 '계정 버킷에만 곱한다'는 규칙은 `serverTotals` 주석과 같다(같은 비율을 두 원천에 똑같이 건다 —
    /// 한쪽만 줄이면 `merged` 의 날짜별 max 가 안 줄인 쪽을 고른다). 기본 1.0 이라 비공유 사용자·iOS 호출측은 무변화다.
    package static func localTotals(
        usage: TokenUsageMonthly?, account: CodexAccountUsage?, accountShareRatio: Double = 1.0
    ) -> [String: Int] {
        let claude = usage?.claudeDaily ?? [:]
        let codex = usage?.codexDailyOnAccountAxis ?? [:]
        let buckets = account?.buckets ?? [:]
        // 마지막 버킷 날짜는 축소 전 키로(serverTotals 와 같은 근거 — 존재 여부만 쓰는 값이다).
        let lastDay = account?.latestBucketDate
        var result: [String: Int] = [:]
        for day in Set(claude.keys).union(codex.keys).union(buckets.keys) {
            let bucket = buckets[day].map { TokenRowDisplayRule.scaledAccountBucket($0, ratio: accountShareRatio) }
            let value = max(0, claude[day] ?? 0)
                + CodexEffectiveRule.day(day, local: codex[day] ?? 0, accountBucket: bucket, accountLastDay: lastDay)
            if value > 0 { result[day] = value }
        }
        return result
    }

    /// 날짜별 max(서버, 로컬). 서버는 기기 합이라 보통 크지만, 오늘·최근은 로컬이 더 최신이고(업로드는 60초 게이트), 현재 월의
    /// 앞쪽 48시간 꼬리는 로컬이 부분값이라 서버가 크다 — 어느 쪽이 진실에 가까운지 날마다 다르므로 큰 쪽을 쓴다(더하면 이중 계상).
    package static func merged(server: [String: Int], local: [String: Int]) -> [String: Int] {
        var result = server
        for (day, value) in local { result[day] = max(result[day] ?? 0, value) }
        return result
    }
}

/// 개인 기록 계산 결과 묶음(히트맵 + 회고). 두 계산이 같은 파싱 결과를 나눠 쓰도록 한곳에 묶고,
/// 스토어가 이 함수를 **메인액터 밖에서** 한 번에 돌린 뒤 결과만 받아 반영하게 하는 것이 존재 이유다.
/// (예전엔 응답 도착 직후 메인액터에서 두 계산을 연속 동기 호출해, 세션이 많은 계정에서 팝오버를 열 때마다
///  초 카운터가 멈추고 클릭이 씹혔다 — 2000행 기준 350ms 이상.)
package struct WorkInsightsComputation: Equatable {
    package let heatmap: WorkRhythmHeatmap
    package let retro: WeeklyRetro?
    /// 최근 12주 일별 잔디. 같은 파싱 결과에서 한 번에 계산해 세 결과가 같은 세션 집합을 본다.
    package let dailyGrid: WorkDailyGrid
    /// 첫 주 ~ 이번 주 주별 리듬(완료 세션만, 2026-11-06). 조회 창이 이른 주까지 닿아야 앞 주들이 찬다.
    package let rhythmWeeks: WorkRhythmWeeks

    /// 순수 계산이라 어느 스레드에서 불러도 결과가 같다(전역 상태·시계 접근 없음 — now 는 인자로 받는다).
    /// - ongoingStart: **지금 진행 중인 내 세션**의 시작 시각(없으면 nil). 서버 조회는 완료 세션(ended_at not null)만
    ///   주므로, 이 값을 주지 않으면 주말을 넘겨 아직 끝나지 않은 근무(일요일 밤 시작 → 월요일까지 진행 중)의
    ///   지난주 몫이 히트맵·회고 양쪽에서 통째로 사라진다. 창이 지난주뿐이라 이번 주 진행분은 어차피 잘려 나간다.
    package static func build(
        rows: [WorkSessionRow],
        now: Date,
        goalSeconds: Int,
        ongoingStart: Date? = nil
    ) -> WorkInsightsComputation {
        let completed = WorkInsightsDate.parseSessions(rows)
        var parsed = completed
        // 진행 중 세션은 '지금까지'만 기여한다(헤더의 라이브 주간 기여와 같은 규약 — 미래는 세지 않는다).
        if let ongoingStart, ongoingStart < now {
            parsed.append(WorkInsightsSession(start: ongoingStart, end: now))
        }
        return WorkInsightsComputation(
            heatmap: WorkRhythmHeatmap.build(parsed: parsed, now: now),
            retro: WeeklyRetro.build(parsed: parsed, now: now, goalSeconds: goalSeconds),
            // 잔디는 진행 세션을 스스로 얹는다(완료본 + ongoingStart) — 이미 얹은 parsed 를 주면 이중 계상이다.
            dailyGrid: WorkDailyGrid.build(parsed: completed, now: now, ongoingStart: ongoingStart),
            // 주별 리듬은 **완료분만** 담는다 — 진행 중 세션은 화면이 1분마다 '지금까지'를 얹어 실시간으로 찬다
            // (WorkRhythmHeatmap.addingLive). 여기서 얹으면 계산 시점에 굳어 열어 둔 동안 자라지 않는다.
            rhythmWeeks: WorkRhythmWeeks.build(parsed: completed, now: now)
        )
    }
}

// MARK: - 주별 근무 리듬(2026-11-06 대표 결정 #d_V0mJ363LONEW)
//
// 대표 원문: "근무 리듬이 매주 실시간 쌓이고 있는게 보이게끔 하는식으로 구현하고 지난 기록들 누적 주차별로 볼 수 있게 추가."
// (제보 10-27 "근무 리듬도 토큰사용량/최근12주근무리듬 처럼 하루씩 바로바로 보이면 좋을거같아요 … 지금까지 근무리듬 싹 다 볼 수 있는 누적화면")
// → 기본은 **이번 주**(월요일 ~ 지금, 진행 중 근무까지 1분마다 참), ◀ 로 지난주 · 그 전주 … 첫 주까지 넘겨본다.
// 칸의 뜻(한 칸 = 그 주 그 요일 그 시간에 일한 초, 진하기 분모 3600초 고정)은 옛 '지난주 근무 리듬'과 같다.

/// 첫 주부터 이번 주까지 주마다 하나씩의 리듬 히트맵. 마지막 원소가 이번 주다(완료 세션만).
package struct WorkRhythmWeeks: Equatable {
    /// 각 주의 KST 월요일 00:00, 오래된 주 → 이번 주 순.
    package let weekStarts: [Date]
    /// weekStarts 와 같은 순서의 히트맵.
    package let heatmaps: [WorkRhythmHeatmap]

    package static let empty = WorkRhythmWeeks(weekStarts: [], heatmaps: [])
    /// 한 번에 다루는 주 수 상한(10년). 시계가 크게 틀린 행 하나가 수천 주짜리 배열을 만들지 않게 한다.
    package static let maxWeeks = 520

    package init(weekStarts: [Date], heatmaps: [WorkRhythmHeatmap]) {
        self.weekStarts = weekStarts
        self.heatmaps = heatmaps
    }

    /// 넘겨볼 수 있는 가장 큰 오프셋(0 = 이번 주). 주가 하나뿐이면 0.
    package var maxOffset: Int { max(0, weekStarts.count - 1) }

    /// offset 0 = 이번 주, 1 = 지난주 … 범위 밖이면 nil.
    package func weekStart(offset: Int) -> Date? {
        let i = weekStarts.count - 1 - offset
        return weekStarts.indices.contains(i) ? weekStarts[i] : nil
    }

    package func heatmap(offset: Int) -> WorkRhythmHeatmap? {
        let i = heatmaps.count - 1 - offset
        return heatmaps.indices.contains(i) ? heatmaps[i] : nil
    }

    /// 완료 세션으로 주별 히트맵을 만든다. 첫 주 = 가장 이른 세션이 시작한 주(세션이 없으면 이번 주 하나).
    /// 세션은 KST 정시 경계로 쪼개 그 시간이 속한 주의 (요일, 시간) 칸에 실제로 머문 초만 넣는다 — 주 경계(일 → 월 자정)를
    /// 넘긴 세션도 두 주에 나뉘어 들어간다. now 이후 몫은 세지 않는다.
    package static func build(parsed sessions: [WorkInsightsSession], now: Date) -> WorkRhythmWeeks {
        let calendar = TeamWeeklyGoal.kstCalendar
        let thisWeek = TeamWeeklyGoal.koreanWeekStart(for: now)
        var first = sessions.map(\.start).filter { $0 <= now }.min().map { TeamWeeklyGoal.koreanWeekStart(for: $0) } ?? thisWeek
        if first > thisWeek { first = thisWeek }
        var starts: [Date] = []
        var cursorWeek = first
        while cursorWeek <= thisWeek {
            starts.append(cursorWeek)
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursorWeek), next > cursorWeek else { break }
            cursorWeek = next
        }
        if starts.count > maxWeeks { starts = Array(starts.suffix(maxWeeks)) }
        guard let windowStart = starts.first else { return .empty }
        var buckets = Array(repeating: Array(repeating: Array(repeating: 0, count: WorkRhythmHeatmap.hourCount),
                                             count: WorkRhythmHeatmap.dayCount), count: starts.count)
        var totals = Array(repeating: 0, count: starts.count)
        for session in sessions {
            var cursor = max(session.start, windowStart)
            let end = min(session.end, now)
            while cursor < end {
                guard let hourStart = WorkInsightsCalendar.hourStart(for: cursor),
                      let nextHour = calendar.date(byAdding: .hour, value: 1, to: hourStart),
                      nextHour > cursor
                else { break }
                let sliceEnd = min(nextHour, end)
                let seconds = Int(sliceEnd.timeIntervalSince(cursor))
                // 그 정시가 속한 주를 찾는다. KST 는 서머타임이 없어 한 주는 늘 604800초다.
                let weekIndex = Int(floor(hourStart.timeIntervalSince(windowStart) / 604_800))
                if seconds > 0, starts.indices.contains(weekIndex) {
                    buckets[weekIndex][WorkInsightsCalendar.weekdayIndex(for: hourStart)][calendar.component(.hour, from: hourStart)] += seconds
                    totals[weekIndex] += seconds
                }
                cursor = sliceEnd
            }
        }
        let heatmaps = zip(buckets, totals).map { WorkRhythmHeatmap(buckets: $0.0, totalSeconds: $0.1) }
        return WorkRhythmWeeks(weekStarts: starts, heatmaps: heatmaps)
    }
}

extension WorkRhythmHeatmap {
    /// 진행 중인 근무(liveStart ~ now)를 weekStart 로 시작하는 주의 칸에 얹은 사본. 화면이 1분마다 불러 이번 주가 실시간으로 찬다.
    /// liveStart 가 nil 이거나 그 주와 겹치지 않으면 그대로 돌려준다. 같은 칸이 3600초를 넘지 않게 자른다(완료분과 겹친 기록 방어).
    package func addingLive(from liveStart: Date?, now: Date, weekStart: Date) -> WorkRhythmHeatmap {
        guard let liveStart else { return self }
        let calendar = TeamWeeklyGoal.kstCalendar
        let weekEnd = weekStart.addingTimeInterval(604_800)
        var cursor = max(liveStart, weekStart)
        let end = min(now, weekEnd)
        guard cursor < end else { return self }
        var copy = self
        if copy.buckets.count != Self.dayCount || copy.buckets.contains(where: { $0.count != Self.hourCount }) { copy = .empty }
        while cursor < end {
            guard let hourStart = WorkInsightsCalendar.hourStart(for: cursor),
                  let nextHour = calendar.date(byAdding: .hour, value: 1, to: hourStart),
                  nextHour > cursor
            else { break }
            let sliceEnd = min(nextHour, end)
            let seconds = Int(sliceEnd.timeIntervalSince(cursor))
            if seconds > 0 {
                let day = WorkInsightsCalendar.weekdayIndex(for: hourStart), hour = calendar.component(.hour, from: hourStart)
                let room = max(0, 3_600 - copy.buckets[day][hour])
                let add = min(seconds, room)
                copy.buckets[day][hour] += add
                copy.totalSeconds += add
            }
            cursor = sliceEnd
        }
        return copy
    }
}

/// 주별 리듬 칸의 머리 · 위치 문구(순수 — 값으로 시험한다).
package enum WorkRhythmWeekText {
    /// 칸 제목. 기간이 **제목 안에** 들어간다(옛 '지난주 근무 리듬'과 같은 규약 — 기간을 오른쪽 꼬리표로 미루면
    /// 위에 '최근 12주 …' 캡션이 둘이나 있는 화면에서 '12주짜리 셋째 격자'로 읽힌다).
    package static func title(offset: Int, weekStart: Date?) -> String {
        switch offset {
        case 0: return "이번 주 근무 리듬"
        case 1: return "지난주 근무 리듬"
        default:
            guard let weekStart else { return "근무 리듬" }
            let c = TeamWeeklyGoal.kstCalendar.dateComponents([.month, .day], from: weekStart)
            return "\(c.month ?? 0)월 \(c.day ?? 0)일 주 근무 리듬"
        }
    }

    /// 이번 주 칸 중 '아직 오지 않은' 첫 칸(요일, 시간). 이번 주가 아니면 nil(모든 칸이 지난 시간).
    package static func futureFrom(offset: Int, now: Date) -> (day: Int, hour: Int)? {
        guard offset == 0 else { return nil }
        let day = WorkInsightsCalendar.weekdayIndex(for: now)
        let hour = TeamWeeklyGoal.kstCalendar.component(.hour, from: now)
        return (day, hour + 1)
    }

    /// 칸 아래 한 줄: "12시간 30분 · 가장 활발한 시간: 화요일 15시". 기록이 없으면 그 주에 맞는 빈 문구.
    package static func caption(_ heatmap: WorkRhythmHeatmap, offset: Int) -> String {
        let names = ["월", "화", "수", "목", "금", "토", "일"]
        guard heatmap.totalSeconds > 0 else {
            return offset == 0 ? "이번 주 기록이 아직 없어요" : "이 주는 기록이 없어요"
        }
        let h = heatmap.totalSeconds / 3_600, m = (heatmap.totalSeconds % 3_600) / 60
        let total = h > 0 ? "\(h)시간 \(m)분" : "\(m)분"
        guard let peak = heatmap.peakSlot, names.indices.contains(peak.day) else { return total }
        return "\(total) · 가장 활발한 시간: \(names[peak.day])요일 \(peak.hour)시"
    }
}

/// 인사이트 계산 전용 KST 달력 헬퍼. 요일 인덱스 규약(0=월)과 시간 경계 절삭을 한곳에 모아,
/// 히트맵/회고가 같은 규약을 쓰도록 강제한다(뷰 표시 라벨도 이 인덱스를 그대로 쓴다).
package enum WorkInsightsCalendar {
    /// KST 요일 인덱스(0=월 … 6=일). Calendar 의 weekday 는 1=일 … 7=토 라 +5 회전으로 월요일 기준으로 옮긴다.
    package static func weekdayIndex(for date: Date) -> Int {
        (TeamWeeklyGoal.kstCalendar.component(.weekday, from: date) + 5) % 7
    }

    /// 그 시각이 속한 KST '정시'의 시작. KST 는 DST 가 없어 시간 경계가 항상 60분 간격이다.
    package static func hourStart(for date: Date) -> Date? {
        let calendar = TeamWeeklyGoal.kstCalendar
        return calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour], from: date))
    }
}

/// 서버가 준 타임스탬프 문자열 파서. PostgREST 는 소수초를 붙이기도(마이크로초 6자리) 안 붙이기도 하는데
/// ISO8601DateFormatter 는 옵션에 딱 맞는 형태만 받으므로, 두 옵션을 차례로 시도하고 그래도 실패하면
/// 소수부를 잘라 내고 한 번 더 시도한다(파싱 실패 = 그 세션이 통째로 사라지는 것이라 관대하게 받는다).
package enum WorkInsightsDate {
    // 옵션 세팅 후 읽기 전용으로만 쓰는 파서라 공유해도 안전하다(Foundation 날짜 포매터의 파싱/포맷은 스레드 안전).
    // 세션 수백 건을 훑으므로 호출마다 새로 만들지 않는다.
    nonisolated(unsafe) private static let plainFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    nonisolated(unsafe) private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// 파싱 결과는 항상 **초 단위로 내림**해서 돌려준다. 히트맵은 세션을 시간 경계로 쪼갠 뒤 각 조각의 초를
    /// Int 로 잘라 더하므로, 소수초가 남아 있으면 조각마다 최대 1초씩 사라져(예: 09:00:00.12~10:00:00.65 가
    /// 3600초가 아니라 3599초로 집계) 누적 총량이 실제보다 줄어든다.
    package static func parse(_ value: String) -> Date? {
        guard let date = parseRaw(value) else { return nil }
        return Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    /// 서버 행 배열을 **한 번만** 훑어 완료 세션(시작<종료)만 파싱해 돌려준다.
    /// 히트맵과 회고가 이 결과를 공유한다 — 예전처럼 각자 파싱하면 행당 4회가 되어 2000행에서 350ms 가 넘는다.
    /// 미완료(ended_at 없음)·파싱 실패·길이 0 이하 행은 두 계산 모두 어차피 버리므로 여기서 미리 떨군다.
    package static func parseSessions(_ rows: [WorkSessionRow]) -> [WorkInsightsSession] {
        var parsed: [WorkInsightsSession] = []
        parsed.reserveCapacity(rows.count)
        for row in rows {
            guard let endedText = row.endedAt,
                  let started = parse(row.startedAt),
                  let ended = parse(endedText),
                  ended > started
            else {
                continue
            }
            parsed.append(WorkInsightsSession(start: started, end: ended,
                                              reason: row.autoClosedReason.flatMap(AutoCloseReason.init(rawValue:))))
        }
        return parsed
    }

    private static func parseRaw(_ value: String) -> Date? {
        if let date = plainFormatter.date(from: value) { return date }
        if let date = fractionalFormatter.date(from: value) { return date }
        guard let dot = value.firstIndex(of: ".") else { return nil }
        // 소수부만 도려내고 타임존 표기는 살린다("…:00.123456+00:00" → "…:00+00:00").
        var trimmed = String(value[value.startIndex..<dot])
        let rest = value[value.index(after: dot)...]
        if let firstNonDigit = rest.firstIndex(where: { !$0.isNumber }) {
            trimmed += String(rest[firstNonDigit...])
        } else {
            // 소수초로 끝나 타임존 표기가 없으면 UTC 로 본다(PostgREST timestamptz 관례).
            trimmed += "Z"
        }
        return plainFormatter.date(from: trimmed)
    }
}

/// 회고 배너를 이번 주에 이미 보여줬는지 기록하는 키 생성기(주 단위 1회 노출 규약).
/// 'YYYY-MM-DD' 형식의 KST 월요일 날짜를 그대로 키로 쓴다.
package enum RetroWeekKey {
    package static func current(_ now: Date = Date()) -> String {
        let start = TeamWeeklyGoal.koreanWeekStart(for: now)
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.year, .month, .day], from: start)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }
}

/// 토큰 순위판 월 이동용 키 계산(KST 'YYYY-MM'). 현재 월보다 미래로는 갈 수 없다.
package enum TokenBoardMonthNavigator {
    /// 월 키를 delta 개월만큼 이동한다(음수=과거). 결과가 현재 월을 넘어가면 현재 월로 클램프한다.
    package static func step(_ monthKey: String, by delta: Int, now: Date = Date()) -> String {
        let cal = TeamWeeklyGoal.kstCalendar
        let parts = monthKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return TokenUsageMonthKey.current(now) }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = 1
        guard let base = cal.date(from: comps),
              let moved = cal.date(byAdding: .month, value: delta, to: base)
        else {
            return TokenUsageMonthKey.current(now)
        }
        let movedKey = TokenUsageMonthKey.current(moved)
        let currentKey = TokenUsageMonthKey.current(now)
        return movedKey > currentKey ? currentKey : movedKey
    }

    /// 다음 달(미래 방향)로 더 갈 수 있는지 — 현재 월이면 불가.
    package static func canStepForward(from monthKey: String, now: Date = Date()) -> Bool {
        monthKey < TokenUsageMonthKey.current(now)
    }

    /// 'YYYY-MM' → 표시용 "N월" (연도가 올해와 다르면 "YYYY년 N월").
    package static func displayTitle(_ monthKey: String, now: Date = Date()) -> String {
        let parts = monthKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return monthKey }
        let currentYear = TeamWeeklyGoal.kstCalendar.component(.year, from: now)
        return parts[0] == currentYear ? "\(parts[1])월" : "\(parts[0])년 \(parts[1])월"
    }
}

/// 팀 리그 **주 이동**용 키 계산(KST 월요일 'YYYY-MM-DD'). 토큰 순위판 `TokenBoardMonthNavigator` 의 거울이라
/// 이름·모양(step/canStepForward/displayTitle)을 그대로 맞췄다 — 맥과 폰이 두 판을 같은 손놀림으로 쓴다.
///
/// ★ **들고 다니는 상태는 오프셋(Int)이 아니라 주 키(절대 날짜)다.** 오프셋은 '지금'에 매달린 값이라, 지난주를
///   열어 둔 채 월요일 0시를 넘기면 같은 `1` 이 **다른 주**를 가리켜 제목이 소리 없이 한 칸 밀린다. 토큰
///   순위판이 'YYYY-MM' 절대 키를 들고 있는 것과 정확히 같은 이유다. 서버 인자는 오프셋이므로
///   `offset(forKey:now:)` 가 요청 직전에 환산한다 — 환산이 한 자리에 있어야 '접힘'을 한 군데서만 다룬다.
///
/// ★ 부호 규약이 둘이다. 헷갈리지 마라.
///   · **서버 오프셋**: 양수가 과거(6 = 6주 전). team_weekly_leaderboard(p_week_offset) 의 규약 그대로다.
///   · **step 의 delta**: 화살표 방향이다. `-1` = ◂(과거로), `+1` = ▸(현재 쪽으로). 토큰 순위판의 ‹ › 와
///     같은 손놀림을 쓰기 위해서이고, 그래서 안에서 `offset - delta` 로 뒤집는다.
package enum TeamLeagueWeekNavigator {
    /// 과거로 갈 수 있는 상한(주). **서버가 접는 값과 같아야 한다** — 서버는 0~6 으로 클램프하므로, 클라가 7을
    /// 보내면 서버는 6주 전을 주는데 화면 제목만 7주 전이 되어 **제목이 거짓말을 한다**. 같은 값으로 막아 그 창을 없앤다.
    package static let maxWeeksBack = 6

    /// 이번 주 키(KST 월요일). `RetroWeekKey.current` 와 **같은 형식·같은 경계**다(둘 다 koreanWeekStart).
    package static func currentKey(_ now: Date = Date()) -> String {
        key(for: TeamWeeklyGoal.koreanWeekStart(for: now))
    }

    /// 주 시작 Date → 'YYYY-MM-DD' 키.
    package static func key(for weekStart: Date) -> String {
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.year, .month, .day], from: weekStart)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// 서버 오프셋(0=이번 주, 양수 N=N주 전) → 주 키. 0~maxWeeksBack 으로 접는다(거부하지 않는다 — 서버와 같은 규약).
    package static func key(offset: Int, now: Date = Date()) -> String {
        let clamped = clamp(offset)
        let thisWeek = TeamWeeklyGoal.koreanWeekStart(for: now)
        guard let moved = TeamWeeklyGoal.kstCalendar.date(byAdding: .weekOfYear, value: -clamped, to: thisWeek) else {
            return key(for: thisWeek)
        }
        return key(for: moved)
    }

    /// 주 키 → 서버 오프셋. 못 읽는 키·미래 주는 0(이번 주), 상한 너머는 maxWeeksBack 으로 접는다.
    package static func offset(forKey weekKey: String, now: Date = Date()) -> Int {
        guard let start = date(forKey: weekKey) else { return 0 }
        let calendar = TeamWeeklyGoal.kstCalendar
        let thisWeek = TeamWeeklyGoal.koreanWeekStart(for: now)
        let weeks = calendar.dateComponents([.weekOfYear], from: start, to: thisWeek).weekOfYear ?? 0
        return clamp(weeks)
    }

    /// 0~maxWeeksBack 클램프. 서버와 같은 규약이라 **거부가 아니라 접기**다.
    package static func clamp(_ offset: Int) -> Int {
        min(max(offset, 0), maxWeeksBack)
    }

    /// 주 키를 delta 만큼 옮긴다. `-1` = ◂(과거로 한 주), `+1` = ▸(현재 쪽으로 한 주). 상·하한에서는 값이 그대로다
    /// (호출부는 '값이 안 바뀌면 요청도 없다'는 토큰 순위판 규약을 그대로 쓴다).
    package static func step(_ weekKey: String, by delta: Int, now: Date = Date()) -> String {
        key(offset: clamp(offset(forKey: weekKey, now: now) - delta), now: now)
    }

    /// ▸ 를 누를 수 있는가 — 이번 주면 불가(미래는 볼 수 없다).
    package static func canStepForward(from weekKey: String, now: Date = Date()) -> Bool {
        offset(forKey: weekKey, now: now) > 0
    }

    /// ◂ 를 누를 수 있는가 — 6주 전이면 불가(서버가 더 과거를 주지 않는다).
    package static func canStepBack(from weekKey: String, now: Date = Date()) -> Bool {
        offset(forKey: weekKey, now: now) < maxWeeksBack
    }

    /// 보고 있는 주가 이번 주인가. `!canStepForward` 와 같은 판정을 이름으로 드러낸 것뿐이다 —
    /// 캡션/빈 목록 문구가 이 한 판정을 공유해야 "6주 전 표에 '근무중'"이 생기지 않는다.
    package static func isCurrentWeek(_ weekKey: String, now: Date = Date()) -> Bool {
        !canStepForward(from: weekKey, now: now)
    }

    /// 제목용 주 이름. 이번 주는 **"이번 주"**(기존 제목 "팀별 이번 주" 를 한 글자도 안 바꾸기 위해서다),
    /// 과거 주는 그 주 월요일 날짜로 **"9월 15일 주"**, 해가 다르면 **"2025년 12월 29일 주"**.
    ///
    /// 문구 근거 셋:
    ///  ① 주를 가리키는 이름으로 서버가 주는 것은 **월요일 날짜 하나**(week_start)뿐이다. 그걸 그대로 읽는 이름이라
    ///     화면과 서버 응답이 어긋날 자리가 없다.
    ///  ② "지난주 · 2주 전"처럼 상대 표현으로 가면 6주까지 갔을 때 "6주 전"이 되는데, 사용자가 달력과 맞춰 보려면
    ///     결국 날짜를 계산해야 한다. 6주를 되돌아보는 화면에서 상대 표현은 길이 없는 이름이다.
    ///  ③ 연도 규칙은 토큰 순위판 `TokenBoardMonthNavigator.displayTitle` 과 **같다**(올해면 생략, 아니면 붙인다).
    ///     같은 자리에 같은 모양으로 들어가는 제목이라 두 판이 갈릴 이유가 없다.
    package static func displayTitle(_ weekKey: String, now: Date = Date()) -> String {
        guard !isCurrentWeek(weekKey, now: now), let start = date(forKey: weekKey) else { return "이번 주" }
        let calendar = TeamWeeklyGoal.kstCalendar
        let c = calendar.dateComponents([.year, .month, .day], from: start)
        let month = c.month ?? 1
        let day = c.day ?? 1
        let currentYear = calendar.component(.year, from: now)
        guard let year = c.year, year != currentYear else { return "\(month)월 \(day)일 주" }
        return "\(year)년 \(month)월 \(day)일 주"
    }

    /// 'YYYY-MM-DD' → KST 그 날 0시. 형식이 아니면 nil(호출부가 이번 주로 접는다).
    package static func date(forKey weekKey: String) -> Date? {
        let parts = weekKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        return TeamWeeklyGoal.kstCalendar.date(from: comps)
    }
}


// MARK: - 날짜 칸 근무 구간 (B47 · 12-18 대표 #d_Iw2EJUy9QWzH "시각과 '저절로 끝남'까지만 보이기")

/// 하루 칸에 보일 근무 구간 하나. end 가 nil 이면 지금 하는 근무다.
package struct WorkDaySegment: Equatable, Sendable {
    package let start: Date
    package let end: Date?
    package let reason: AutoCloseReason?

    package init(start: Date, end: Date?, reason: AutoCloseReason?) {
        self.start = start
        self.end = end
        self.reason = reason
    }
}

/// 근무 구간 글 — 맥·아이폰이 같은 함수를 쓰고, 안드로이드는 이 글을 그대로 옮긴다(인계 파일에 적음).
/// 어느 기기였는지는 보이지 않는다(대표 답: 기기는 빼서 서버 그대로).
package enum WorkDaySegmentText {
    /// 한 칸에 펼치는 줄의 상한. 넘치면 마지막 줄을 '외 N개'로 접는다(정보 덜기).
    package static let maxLines = 6

    /// "09:12 – 12:40" · 자정을 넘기면 "전날 23:10 – 01:20" / "23:10 – 다음 날 01:20" · 진행 중이면 "09:12 – 지금".
    package static func range(_ segment: WorkDaySegment, dayStart: Date) -> String {
        let calendar = TeamWeeklyGoal.kstCalendar
        let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        let startText = (segment.start < dayStart ? "전날 " : "") + clock(segment.start)
        let endText: String
        if let end = segment.end {
            endText = (end > nextDay ? "다음 날 " : "") + clock(end)
        } else {
            endText = "지금"
        }
        return "\(startText) – \(endText)"
    }

    /// 저절로 끝난 까닭 한 마디. 맥 시간 말풍선('자리 비움으로 14:02에 자동 종료됐어요')과 같은 낱말을 짧게 쓴다.
    package static func reason(_ reason: AutoCloseReason) -> String {
        switch reason {
        case .away: return "자리 비움으로 자동 종료"
        case .sleep: return "잠자기로 자동 종료"
        case .longSession: return "장시간 미확인으로 자동 종료"
        case .abandoned: return "연결이 끊겨 자동 종료"
        }
    }

    /// 넘친 구간을 접는 마지막 줄.
    package static func overflow(_ count: Int) -> String { "외 \(count)개" }

    private static func clock(_ date: Date) -> String {
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
