import CheckCore
import CheckMobileShared
import Foundation

/// 나 탭 문구와 순수 규칙(플랫폼 무관 — macOS `swift test` 가 값으로 검증한다).
///
/// 맥과 뜻이 같은 문장·규칙은 **맥 것을 그대로** 옮겼고 출처를 적었다. 맥 쪽은 맥 앱 타깃(`Sources/check`)에 있어 폰이 import 할 수
/// 없다 — 코어로 옮기려면 맥 파일을 고쳐야 해서 이 탭 범위를 넘는다. `MeTextParityTests` 가 맥 소스에 같은 문장이 남아 있는지 되묻는다.
package enum MeText {
    // MARK: 공통

    package static let loading = "불러오는 중…"
    /// 머리 카드 제목: 별명·이메일을 아직 모른다(맥 `GomokuPlayerFace.fallback` 과 같은 "나").
    package static let meFallbackName = "나"
    package static let retry = MobileLoadText.retry
    package static let noTeam = "팀 없음"

    // MARK: 기록 (맥 InsightsPanel · InsightsEmptyMessage · GoalPercentFormatter)

    package static let recordsTitle = "기록"
    package static let retroTitle = "지난주 회고"
    package static let metGoalChip = "목표 달성"
    /// 맥 `InsightsEmptyMessage.noRetro`.
    package static let noRetro = "지난주 근무 기록이 없어요"
    package static let recordsFailed = "기록을 불러오지 못했어요"
    package static let heatmapTitle = "지난주 근무 리듬"
    /// 주별 근무 리듬이 넘겨볼 수 있는 가장 이른 날 = 서비스 첫 주 월요일(2026-06-29 00:00 KST) — 맥 `WorkTimerStore.rhythmHistoryStart` 와 같은 값.
    package static let rhythmHistoryStart = Date(timeIntervalSince1970: 1_782_658_800)
    package static let rhythmPreviousWeek = "이전 주"
    package static let rhythmNextWeek = "다음 주"
    package static let workGrassTitle = "최근 12주 근무"
    package static let tokenGrassTitle = "최근 12주 AI 토큰"
    package static let dayNames = ["월", "화", "수", "목", "금", "토", "일"]

    /// 맥 `InsightsEmptyMessage.text` 와 같은 갈림. nil 이면 본문(회고·잔디·히트맵)을 그린다.
    package static func recordsPlaceholder(hasLoaded: Bool, hasFailed: Bool, totalSeconds: Int, hasTokenGrass: Bool) -> String? {
        if !hasLoaded { return hasFailed ? recordsFailed : loading }
        if totalSeconds == 0, !hasTokenGrass { return hasFailed ? recordsFailed : noRetro }
        return nil
    }

    /// "지난주 32시간 10분".
    package static func retroTotal(_ retro: WeeklyRetro) -> String {
        "지난주 \(MenuBarStatusFormatter.hoursMinutes(retro.totalSeconds))"
    }

    /// 맥 `InsightsPanel.goalLine`.
    package static func retroGoalLine(_ retro: WeeklyRetro) -> String {
        let goalText = MenuBarStatusFormatter.hoursMinutes(retro.goalSeconds)
        if retro.metGoal {
            return "목표 \(goalText) 달성 — 잘하셨어요"
        }
        let percent = shortfallPercent(workedSeconds: retro.totalSeconds, goalSeconds: retro.goalSeconds)
        let remain = max(0, retro.goalSeconds - retro.totalSeconds)
        return "목표 \(goalText) 중 \(percent)% · \(MenuBarStatusFormatter.hoursMinutes(remain)) 부족"
    }

    /// 맥 `InsightsPanel.deltaLine`.
    package static func retroDeltaLine(_ retro: WeeklyRetro) -> String? {
        guard retro.previousWeekSeconds > 0 else { return nil }
        let delta = retro.deltaSeconds
        if delta == 0 { return "전주와 같아요" }
        let sign = delta > 0 ? "+" : "-"
        return "전주 대비 \(sign)\(MenuBarStatusFormatter.hoursMinutes(abs(delta)))"
    }

    /// 맥 `InsightsPanel.detailLine`.
    package static func retroDetailLine(_ retro: WeeklyRetro) -> String {
        var parts = ["세션 \(retro.sessionCount)회"]
        if let day = retro.busiestDayIndex, day >= 0, day < dayNames.count, retro.busiestDaySeconds > 0 {
            parts.append("가장 많이 일한 날 \(dayNames[day])요일 \(MenuBarStatusFormatter.hoursMinutes(retro.busiestDaySeconds))")
        }
        return parts.joined(separator: " · ")
    }

    package static func retroProgress(_ retro: WeeklyRetro) -> Double {
        let goal = max(1, retro.goalSeconds)
        return min(1, max(0, Double(retro.totalSeconds) / Double(goal)))
    }

    /// "가장 활발한 시간: 화요일 14시"(맥 `peakText`).
    package static func peakLine(_ heatmap: WorkRhythmHeatmap) -> String? {
        guard let peak = heatmap.peakSlot, peak.day >= 0, peak.day < dayNames.count else { return nil }
        return "가장 활발한 시간: \(dayNames[peak.day])요일 \(peak.hour)시"
    }

    /// 맥 `GoalPercentFormatter.percent`.
    package static func percent(workedSeconds: Int, goalSeconds: Int) -> Int {
        let worked = max(0, workedSeconds)
        let goal = max(1, goalSeconds)
        let raw = Int((Double(worked) / Double(goal) * 100).rounded())
        return min(999, max(0, raw))
    }

    /// 맥 `GoalPercentFormatter.shortfallPercent` — 미달 문맥에서 100 으로 반올림돼 "100% · 18분 부족"이 되지 않게 99 로 묶는다.
    package static func shortfallPercent(workedSeconds: Int, goalSeconds: Int) -> Int {
        min(99, percent(workedSeconds: workedSeconds, goalSeconds: goalSeconds))
    }

    /// 개인 기록 조회 창의 시작(맥 `WorkTimerStore.insightsWindowStart`): min(회고 비교선 = 그 전주 월요일, 잔디 = 12주 전 월요일).
    package static func insightsWindowStart(now: Date) -> Date {
        let fallback = TeamWeeklyGoal.koreanWeekStart(for: now)
        let retroStart = WorkInsightsWeekWindow.lastWeek(now: now)?.previousStart ?? fallback
        let gridStart = WorkDailyGrid.windowStart(now: now, weeks: WorkDailyGrid.defaultWeeks) ?? fallback
        return min(retroStart, gridStart)
    }

    // MARK: 잔디 · 히트맵 격자 (맥 ContributionGridView · WorkRhythmHeatmapGrid 의 순수 함수)

    /// 잔디 단계 수(맥 `dailyGridLevels`).
    package static let gridLevels = 4

    /// 맥 `ContributionGridView.level`: 0 이면 0단계, 분모의 1/levels 마다 한 단계 올림(올림 나눗셈), 상한 levels.
    package static func gridLevel(value: Int, denominator: Int, levels: Int = gridLevels) -> Int {
        guard value > 0, levels > 0 else { return 0 }
        guard denominator > 0 else { return levels }
        return min(levels, (value * levels + denominator - 1) / denominator)
    }

    /// 맥 `ContributionGridView.opacity` — 히트맵(0.20 + 0.80 × 농도)과 같은 사다리.
    package static func gridOpacity(level: Int, levels: Int = gridLevels) -> Double {
        guard level > 0, levels > 0 else { return 0 }
        return 0.20 + 0.80 * Double(min(level, levels)) / Double(levels)
    }

    /// 맥 `WorkRhythmHeatmapGrid.intensity` — 한 칸 3600초가 가장 진하다.
    package static func heatmapIntensity(seconds: Int) -> Double {
        guard seconds > 0 else { return 0 }
        return min(1, max(0, Double(seconds) / 3_600))
    }

    /// 맥 `ContributionGridView.monthLabels`: 주 열마다 그 주 일요일의 달이 앞 열과 다르면 그 달, 같으면 nil.
    package static func monthLabels(weekStart: Date, weeks: Int) -> [Int?] {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard weeks > 0 else { return [] }
        func monthOfSunday(week: Int) -> Int? {
            calendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + WorkRhythmHeatmap.dayCount - 1, to: weekStart)
                .map { calendar.component(.month, from: $0) }
        }
        var previous = monthOfSunday(week: -1)
        return (0..<weeks).map { week in
            let current = monthOfSunday(week: week)
            defer { previous = current }
            return current != previous ? current : nil
        }
    }

    /// 잔디 보이스오버 요약: "최근 12주 근무, 기록한 날 34일, 합계 210시간 05분".
    package static func workGrassAccessibility(_ grid: WorkDailyGrid) -> String {
        let days = grid.seconds.flatMap { $0 }.filter { $0 > 0 }.count
        return "\(workGrassTitle), 근무한 날 \(days)일, 합계 \(MenuBarStatusFormatter.hoursMinutes(grid.totalSeconds))"
    }

    package static func tokenGrassAccessibility(_ grid: TokenDailyGrid) -> String {
        let days = grid.tokens.flatMap { $0 }.filter { $0 > 0 }.count
        return "\(tokenGrassTitle), 쓴 날 \(days)일, 합계 \(TokenNumberFormatter.compactKorean(grid.totalTokens)) 토큰"
    }

    // MARK: 잔디 상세 화면 (맥 ContributionGridView 의 호버 말풍선을 폰의 '탭해서 고르기'로 옮긴 것)

    /// 상세 화면 제목(inline). '최근 12주'를 제목에 넣지 않는다 — 창은 13열(이번 주 + 지난 12주)이라 날짜를 다 드러내는
    /// 이 화면에서 주 수를 주장하면 어긋나 보인다.
    package static let grassDetailTitle = "잔디 기록"
    /// 잔디 카드 맨 아래 44pt 진입 행(오른쪽 chevron).
    package static let grassOpenRow = "잔디 자세히 보기"
    /// 홈 잔디 격자의 접근성 힌트 — 보이스오버에게 '이 격자를 누르면 어디로 가는지'를 말한다.
    package static let grassOpenHint = "칸마다 그 날 기록을 봐요"
    /// 상세 화면 축 세그먼트 왼쪽. 제목이 이미 '잔디 기록'이라 '최근 12주 근무'를 또 쓰지 않는다.
    package static let grassAxisWork = "근무"
    /// 상세 화면 축 세그먼트 오른쪽.
    package static let grassAxisToken = "AI 토큰"
    /// 값 막대 왼쪽 ‹ 버튼의 접근성 라벨.
    package static let grassStepBack = "하루 전"
    /// 값 막대 오른쪽 › 버튼의 접근성 라벨.
    package static let grassStepForward = "하루 뒤"

    /// 격자 아래 눈금 한 줄(범례 대신). 분모(`WorkDailyGrid.fullDaySeconds` · `TokenDailyGrid.fullDayTokens`)를 사람 말로 옮긴 것이다.
    ///
    /// 값 막대는 고른 칸 하나만 말하고 나머지 90칸은 여전히 색이다. '적음 ▢▢▢▢ 많음' 범례(`ContributionLegend`)는 눈금이 없어
    /// 그 90칸을 읽게 해 주지 못한다 — 분모를 한 번 밝히면 읽힌다.
    package static func grassScale(_ axis: ContributionAxis) -> String {
        switch axis {
        case .work: return "가장 진한 칸 = 하루 8시간"
        case .token: return "가장 진한 칸 = 하루 5천만 토큰"
        }
    }

    /// 값 막대 1행 · 목록 모드 행 앞머리: "9월 3일 (목)".
    /// 맥 `ContributionGridView.dateText`(CheckComponents.swift:840-848)와 **같은 표기** — 같은 잔디를 맥과 폰이 다르게 읽으면 안 된다.
    /// 날짜 오프셋은 맥과 같은 식(주 × 7 + 요일)이다 — 하루라도 어긋나면 잔디 전체가 하루씩 밀려 보인다.
    package static func grassDetailDate(weekStart: Date, week: Int, weekday: Int) -> String {
        guard let parts = grassDayParts(weekStart: weekStart, week: week, weekday: weekday) else { return "" }
        let name = dayNames.indices.contains(weekday) ? dayNames[weekday] : ""
        return "\(parts.month)월 \(parts.day)일 (\(name))"
    }

    /// 주 행 컨테이너의 보이스오버 라벨: "9월 1일 주"(그 주 월요일).
    /// 91칸을 한 줄씩 훑으면 스와이프 91번이다 — 13덩어리로 건너뛰게 한다. 이 묶기는 선택이 아니라 필수다.
    package static func grassWeekAccessibility(weekStart: Date, week: Int) -> String {
        guard let parts = grassDayParts(weekStart: weekStart, week: week, weekday: 0) else { return "" }
        return "\(parts.month)월 \(parts.day)일 주"
    }

    /// 보이스오버 칸 요소 라벨: "9월 3일 목요일, 근무 4시간 12분, AI 12,345,678 토큰".
    ///
    /// 라벨에 값이 있으면 보이스오버 사용자에게는 '탭해서 값을 본다'는 문제가 아예 없다 — 선택 링과 하단 막대는 눈으로 보는 사람을
    /// 위한 장치다.
    package static func grassCellAccessibility(
        weekStart: Date, week: Int, weekday: Int, workSeconds: Int, tokens: Int, showsToken: Bool
    ) -> String {
        var parts: [String] = []
        if let day = grassDayParts(weekStart: weekStart, week: week, weekday: weekday) {
            let name = dayNames.indices.contains(weekday) ? dayNames[weekday] : ""
            parts.append("\(day.month)월 \(day.day)일 \(name)요일")
        }
        parts.append(grassWorkPhrase(workSeconds))
        if showsToken { parts.append(grassTokenPhrase(tokens)) }
        return parts.joined(separator: ", ")
    }

    /// 값 막대 2행 · 목록 모드 행 오른쪽: "근무 4시간 12분 · AI 12,345,678 토큰".
    /// 축과 무관하게 두 축 값을 함께 말한다 — 사용자가 원한 건 '각 실제 값들'이지 축 고르기가 아니다.
    /// (맥 말풍선은 한 축만 말한다 — 폰이 맥보다 나은 유일한 지점이다.)
    package static func grassValueLine(workSeconds: Int, tokens: Int, showsToken: Bool) -> String {
        var parts = [grassWorkPhrase(workSeconds)]
        if showsToken { parts.append(grassTokenPhrase(tokens)) }
        return parts.joined(separator: " · ")
    }

    /// 근무 조각. 0 인 날은 코어가 이미 "근무 없음"이라 답하므로 접두어 '근무 '를 **또 붙이지 않는다**("근무 근무 없음" 방지).
    private static func grassWorkPhrase(_ seconds: Int) -> String {
        let text = WorkDailyGrid.tooltipValueText(seconds)
        return seconds > 0 ? "근무 \(text)" : text
    }

    /// 토큰 조각. 0 인 날은 "사용 없음"(접두어 없음).
    private static func grassTokenPhrase(_ tokens: Int) -> String {
        let text = TokenDailyGrid.tooltipValueText(tokens)
        return tokens > 0 ? "AI \(text)" : text
    }

    /// weekStart 에서 (주 × 7 + 요일)일 뒤의 KST 달·일. 날짜 계산이 **한 곳**이라 두 잔디가 갈리지 않는다
    /// (`TokenDailyGrid` 에는 `date(week:weekday:)` 가 없다 — 그래서 원점 하나로 끝낸다).
    private static func grassDayParts(weekStart: Date, week: Int, weekday: Int) -> (month: Int, day: Int)? {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard let date = calendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + weekday, to: weekStart) else { return nil }
        let c = calendar.dateComponents([.month, .day], from: date)
        guard let month = c.month, let day = c.day else { return nil }
        return (month, day)
    }

    // MARK: 무대 · 기록 카드 (w15 재디자인 — 나 탭 첫 화면)

    /// 무대 버튼 · 고르기 화면으로 가는 말(화면 제목은 `pickerTitle`).
    package static let changeCharacter = "캐릭터 바꾸기"

    /// 무대 상태 한 줄의 근무 상태 말. `nil` 기분(모름)은 상태 말 없이 착용 줄만.
    package static func stageStatus(_ mood: CharacterMood) -> String? {
        switch mood {
        case .working: return "근무 중"
        case .lost: return "연결 끊김"
        case .off: return "근무 안 함"
        case .plain: return nil
        }
    }

    /// 내 근무 상태(지금 탭 내 카드 · 위젯 스냅샷에서 읽은 값) → 무대 기분. 모르면 nil(지어내지 않는다 — 표정은 기본 웃음, 상태 말 없음).
    package static func stageMood(isWorking: Bool?, isStale: Bool) -> CharacterMood? {
        guard let isWorking else { return nil }
        guard isWorking else { return .off }
        return isStale ? .lost : .working
    }

    /// "여우 착용 중".
    package static func wearing(_ name: String) -> String {
        "\(name) \(equipped)"
    }

    /// 회고 큰 숫자("40시간 30분") — 제목이 이미 '지난주 회고'라 "지난주"를 또 붙이지 않는다.
    package static func retroHeadline(_ retro: WeeklyRetro) -> String {
        MenuBarStatusFormatter.hoursMinutes(retro.totalSeconds)
    }

    /// 회고 한 줄 아래 보조 줄: "전주 대비 +8시간 45분 · 세션 10회"(비교선이 없으면 세션만).
    package static func retroSummaryLine(_ retro: WeeklyRetro) -> String {
        [retroDeltaLine(retro), "세션 \(retro.sessionCount)회"].compactMap { $0 }.joined(separator: " · ")
    }

    /// 〔1.0.24 · F42〕 회고에 목표 칩을 세우나 — 목표가 없으면(그룹 없는 개인 = 0) 세우지 않는다(맥 · 안드로이드와 같다).
    package static func retroShowsGoal(_ retro: WeeklyRetro) -> Bool { retro.goalSeconds > 0 }

    /// 회고 칩: 달성이면 "목표 달성"(초록), 아니면 "목표의 85%"(회색 — 초록은 달성에만).
    package static func retroChip(_ retro: WeeklyRetro) -> String {
        retro.metGoal ? metGoalChip : "목표의 \(shortfallPercent(workedSeconds: retro.totalSeconds, goalSeconds: retro.goalSeconds))%"
    }

    /// 근무 리듬 격자 아래 한 줄: 가장 활발한 시간 · 없으면 빈 기록 문구.
    package static func rhythmCaption(_ heatmap: WorkRhythmHeatmap) -> String {
        peakLine(heatmap) ?? noRetro
    }

    /// 근무 리듬 칸 농도 단계(0…4) — 잔디와 같은 초록 사다리(`ContributionLevels.opacity`)로 칠한다. 한 칸 3600초가 가장 진하다.
    package static func rhythmLevel(seconds: Int) -> Int {
        guard seconds > 0 else { return 0 }
        return ContributionLevels.level(value: min(seconds, 3_600), denominator: 3_600)
    }

    // MARK: 이번 주 근무 보상 (v0.3.55 — 칸 값은 서버가 말한다, 여기는 말투만 · 게이지 판정은 CheckCore `WeeklyWorkGauge`)

    package static let weeklyTitle = "이번 주 근무"
    /// 마지막 칸을 넘었다(사장님: "60시간 넘으면 완료로 화면 처리").
    package static let weeklyDoneTitle = "이번 주 근무 완료"
    /// 규칙 한 줄(칸별 값은 바로 위 칩이 말한다).
    package static let weeklyRule = "월요일 0시에 새로 세요"
    /// '받았어요' 칩 꼬리("💎+20 받음" — 순위 상품 칩과 같은 말).
    package static let weeklyGrantSuffix = "받음"
    package static let weeklyLoadFailed = "이번 주 근무를 불러오지 못했어요"

    /// 큰 숫자 "23시간 12분" — 바로 아래 「지난주 회고」 큰 숫자와 같은 잣대(내림 · 분 두 자리). 올려서 칸을 넘긴 것처럼 보이지 않는다.
    package static func weeklyHours(_ seconds: Int) -> String {
        MenuBarStatusFormatter.hoursMinutes(seconds)
    }

    /// 지금 퀘스트 제목 "이번 주 근무 · 40시간 달성하기".
    package static func weeklyQuestTitle(hours: Int) -> String {
        "\(weeklyTitle) · \(hours)시간 달성하기"
    }

    /// 카드 제목: 아직 모르면 "이번 주 근무", 진행 중이면 지금 퀘스트, 완료면 "이번 주 근무 완료".
    package static func weeklyHeadline(_ gauge: WeeklyWorkGauge?) -> String {
        guard let gauge else { return weeklyTitle }
        return gauge.isComplete ? weeklyDoneTitle : weeklyQuestTitle(hours: gauge.questHours)
    }

    /// 값 줄: 진행 중 "23시간 12분 / 40시간", 완료면 누적만("61시간 03분" — 다음 목표는 없다).
    package static func weeklyGaugeValue(worked: Int, gauge: WeeklyWorkGauge) -> String {
        gauge.isComplete ? weeklyHours(worked) : "\(weeklyHours(worked)) / \(gauge.questHours)시간"
    }

    /// 값 줄 보석 뒤 글자: 진행 중 "+50"(지금 퀘스트 보상), 완료 "+270 받았어요" — **장부에 들어간 합**만(cron 이 아직이면 70).
    /// 완료인데 아직 하나도 안 들어왔으면 nil(보석을 그리지 않는다 — 안 준 루비를 받았다고 말하지 않는다).
    package static func weeklyGaugeGem(_ gauge: WeeklyWorkGauge) -> String? {
        if gauge.isComplete { return gauge.claimedTotal > 0 ? "+\(gauge.claimedTotal) 받았어요" : nil }
        return weeklyRubyGain(gauge.reward)
    }

    /// 칩 앞말 "20h"(SPEC-weekly 칩 표기). "20시간"이면 세 칸을 다 받아 체크가 붙었을 때 402pt 폭에서 한 줄에 안 들어가 세로로
    /// 쌓였다(시뮬레이터 실측). 읽어 주는 말은 `weeklyTierAccessibility` 가 "20시간"으로 따로 쥔다.
    package static func weeklyTierHours(_ hours: Int) -> String {
        "\(hours)h"
    }

    /// 보석 뒤 숫자 "+50".
    package static func weeklyRubyGain(_ ruby: Int) -> String {
        "+\(ruby)"
    }

    /// 보이스오버 칩: "20시간 루비 20개, 받음" · "20시간 루비 20개, 받을 수 있어요"(v0.3.58 받기 서버) · "40시간 루비 50개".
    ///
    /// `claimable` 은 **기본값이 있다** — 세 칸 호출부(`weeklyTierAccessibility(hours:ruby:claimed:)`)를 글자로 읽는
    /// 소스 계약이 있어 서명을 깨지 않으려는 것이다(저장소 메모 '함수 서명을 바꾸기 전에 Tests 에서 서명 문자열을 grep 하라').
    /// 받음이 이긴다: 받은 칸은 더 받을 것이 없다.
    package static func weeklyTierAccessibility(hours: Int, ruby: Int, claimed: Bool, claimable: Bool = false) -> String {
        let tail = claimed ? ", 받음" : (claimable ? ", \(claimableMark)" : "")
        return "\(hours)시간 루비 \(ruby)개" + tail
    }

    /// 아직 안 받았지만 **받을 수 있는** 칸 · 줄의 말. 글자로는 칩에 안 쓰고(색과 버튼이 말한다) 보이스오버만 쓴다.
    package static let claimableMark = "받을 수 있어요"

    /// 보이스오버 값 줄: "23시간 12분 / 40시간, 달성하면 루비 50개" · "61시간 03분, 루비 270개 받았어요".
    package static func weeklyGaugeAccessibility(worked: Int, gauge: WeeklyWorkGauge) -> String {
        let value = weeklyGaugeValue(worked: worked, gauge: gauge)
        if gauge.isComplete {
            return gauge.claimedTotal > 0 ? "\(value), 루비 \(gauge.claimedTotal)개 받았어요" : value
        }
        return "\(value), 달성하면 루비 \(gauge.reward)개"
    }

    // MARK: 도전 미션 · 받기 (v0.3.58 서버 — 맥 `AchievementCopy` · `MissionCopy` · `MissionPanelCopy` 와 같은 낱말)
    //
    // ★ **제목 · 보조 문장 · 보상 · 목표 · 순서는 서버가 말한다**(응답의 `title` · `detail` · `reward` · `target` · `sort`).
    //   그래서 이 절에는 미션 제목이 한 줄도 없고 50 · 20 · 10 같은 숫자도 없다 — 서버가 미션을 더하거나 값을 바꿔도 앱을 다시
    //   낼 필요가 없고(모르는 키도 그대로 그린다), 화면이 서버와 다른 숫자를 약속하지 않는다. 지금 계열은 아홉이다
    //   (폰 로그인 · 할 일 3개 · 오목 · 체스 · 미니게임 3종 · 콕 10/50/100 · 울트라 5회 · 팀 2/3명 · 연속 근무 14/30일 →
    //   `AchievementStatus.seriesRows` 가 계열마다 한 줄로 접는다). 여기 있는 것은 **말투**뿐이다.

    /// 절 소제목(맥 `AchievementCopy.sectionTitle`). 맥 0.3.64 가 미션 화면을 일일 · 주간 · 누적 세 묶음으로 나누며 "도전 미션"을
    /// "누적 미션"으로 바꿨다(사용자 결정 2026-10-22) — 이 카드가 그 누적 13개라 같은 이름을 쓴다. 일일 묶음은 폰 1.0.13 에서
    /// 주간 카드 **위**에 따로 선다(`MeDailyMissionsSection` · 아래 `dailyMissionsTitle`).
    package static let missionsTitle = "누적 미션"
    /// 한 번도 못 읽었을 때의 실패 문장(맥 `MissionPanelCopy.failedCaption`). 불러오는 중은 `MeText.loading`.
    package static let missionsLoadFailed = "미션을 불러오지 못했어요"
    /// 미션 화면 제목(맥 `MissionPanelCopy.title` 과 **같은 낱말** — 레일 [미션]·폰 [미션] 줄이 같은 곳을 가리킨다).
    package static let missionsPageTitle = "미션"
    /// 루트 [미션] 줄의 보조 글자 — 받을 것이 없을 때 그 자리에 선다(받을 것이 있으면 배지가 이긴다).
    ///
    /// 화면 안 **세 묶음을 순서대로** 가리킨다(일일 → 이번 주 → 누적). 제목을 그대로 이어 붙이면
    /// (`일일 미션 · 이번 주 근무 · 누적 미션`, 20자) 줄 하나에 안 들어가 `ViewThatFits` 가 보조 글자를 통째로
    /// 버린다 — 그러면 보통 아이폰에서 **아무 안내도 안 보인다.** 그래서 줄여 쓰고, 대신 시험이 세 제목의
    /// 머리 낱말이 여기 다 있는지 되묻는다(묶음 이름을 바꾸면 빨개진다).
    /// ★ 1.0.12 까지는 `이번 주 근무 · 도전 미션` 이었다 — 1.0.13 에 일일이 생기고 「도전 미션」이
    ///   「누적 미션」으로 개명됐다(맥 0.3.64 와 같은 낱말).
    package static let missionsRowDetail = "일일 · 이번 주 · 누적 미션"
    /// 미션 화면이 비었을 때(서버에 둘 다 없다 — 맥 `MissionPanelCopy.emptyCaption` 과 같은 문장).
    package static let missionsEmpty = "받을 수 있는 미션이 아직 없어요"
    /// 받기 버튼의 낱말 — 도전 미션 줄과 이번 주 근무 카드가 **같은 버튼**이다(맥 `AchievementCopy.claimButton`).
    package static let claimButton = "받기"
    /// 절 머리의 [전부 받기] — 받을 줄이 **둘 이상**일 때만 선다(하나뿐이면 그 줄의 [받기]와 같은 일을 하는 버튼이 둘이 된다).
    /// 맥 미션 화면에는 이 버튼이 없다(줄이 다섯 줄 창에 다 보인다) — 폰은 절이 스크롤 안이라 머리에서 한 번에 받게 한다.
    /// 폰 1.0.19 부터 맥 0.3.87 과 같은 낱말 '모두 받기'(제보 원문 "모두 수령") — 일일 · 도전 두 묶음이 같은 버튼이다.
    package static let claimAllButton = "모두 받기"
    /// 받은 줄의 표시(진행 숫자 자리). 체크 기호는 화면이 그린다(주간 칸 칩과 같은 관용구) — 글자는 "받음" 하나다
    /// (맥 `MissionCopy.claimedChip` · 주간 칩 꼬리 `weeklyGrantSuffix` 와 같은 낱말).
    package static let claimedMark = weeklyGrantSuffix
    /// 받기가 실패한 **그 줄** 안의 문장(코어 `AchievementNoticeText.claimFailedRow` — 맥과 한 글자도 다르지 않다).
    /// 절 위 안내줄에 띄우지 않는다: 맥이 검토(2026-10-19)에서 버린 방식이다 — 안내줄은 줄을 밀고, 아래쪽 줄을 누른 사람에겐
    /// 스크롤 밖이라 안 보였다. [받기]는 그대로 남아 있으니 **다시 누르는 것이 재시도**다.
    package static let claimFailed = AchievementNoticeText.claimFailedRow

    /// 진행 숫자 "23/50". 받은 줄은 이 자리에 `claimedMark` 를 그린다(연속 근무는 받은 뒤 지금 연속이 다시 낮아질 수 있어
    /// 숫자가 거짓이 된다 — 달성은 끈적하다).
    package static func missionProgress(_ mission: AchievementStatus.Mission) -> String {
        // 캐릭터 보상 줄(개발에 찌든 아잉이 — 누적 근무 시간)은 단위까지 "37/100시간"(맥과 같은 글자).
        if mission.characterID != nil { return DevAingMission.count(progress: mission.progress, target: mission.target) }
        return "\(mission.progress)/\(mission.target)"
    }

    /// 보상 숫자 "+50"(루비 보석은 화면이 `RubyIcon` 으로 그린다 — 폰은 💎 이모지를 쓰지 않는다). 0 이면 nil(칩 없음).
    package static func missionReward(_ ruby: Int) -> String? {
        ruby > 0 ? weeklyRubyGain(ruby) : nil
    }

    /// 받기 버튼의 숫자 "+50"(0 이어도 글자는 만든다 — 버튼을 세우는 판단은 스토어가 한다).
    package static func claimAmount(_ ruby: Int) -> String {
        weeklyRubyGain(max(0, ruby))
    }

    /// 절 머리 오른쪽 "받을 보상 2개"(줄이 스크롤 아래에 있어도 여기서 보인다 — 맥 `AchievementCopy.pendingHint`). 없으면 nil.
    package static func claimPendingHint(_ count: Int) -> String? {
        count > 0 ? "받을 보상 \(count)개" : nil
    }

    /// 받기 버튼의 보이스오버 "받기, 루비 50개"(맥 `AchievementCopy.claimAccessibility`). 주간 버튼도 같은 문구다.
    package static func claimAccessibility(_ amount: Int) -> String {
        "\(claimButton), 루비 \(max(0, amount))개"
    }

    /// 절 머리 [전부 받기] 의 보이스오버 "전부 받기, 루비 75개"(= `achievementClaimableRuby`).
    package static func claimAllAccessibility(_ amount: Int) -> String {
        "\(claimAllButton), 루비 \(max(0, amount))개"
    }

    /// 줄 전체의 보이스오버. 주간 게이지(`weeklyGaugeAccessibility`)와 같은 말투다 — 진행이면 "달성하면 루비 N개",
    /// 받았으면 "루비 N개 받았어요". 받을 수 있는 줄의 금액은 **버튼이** 읽으므로(`claimAccessibility`) 여기서 또 읽지 않는다.
    package static func missionAccessibility(_ mission: AchievementStatus.Mission) -> String {
        switch mission.state {
        case .inProgress:
            let progress = "\(mission.title), \(missionProgress(mission))"
            if let id = mission.characterID { return "\(progress), 달성하면 \(MeCharacterCards.displayName(for: id))" }
            return mission.reward > 0 ? "\(progress), 달성하면 루비 \(mission.reward)개" : progress
        case .claimable:
            return "\(mission.title), 달성했어요"
        case .claimed:
            return mission.reward > 0 ? "\(mission.title), 루비 \(mission.reward)개 받았어요" : "\(mission.title), \(claimedMark)"
        }
    }

    /// 줄 아이콘(SF Symbol). **키 앞부분으로 고른다** — 계열 이름은 서버가 정하고 키는 계약 표에 있다. 모르는 키는 별이다
    /// (서버가 미션을 더하는 날 줄은 그려지고 아이콘만 기본값이 된다). 맥 `AchievementCopy.icon` 과 같은 기호를 쓴다:
    /// 다른 화면에서 이미 그 기능을 뜻하던 그림(콕 = 손가락 · 미니게임 = 게임기 · 오목 = 3×3 격자 · 체스 = 체커보드 ·
    /// 연속 근무 = 불꽃 · 울트라 = 번개 · 팀 = 세 사람 · 할 일 = 체크 목록 · 폰 = 아이폰). 전부 iOS 17 이하(배포 타깃 18 ✓).
    package static func missionIcon(_ key: String) -> String {
        let table: [(prefix: String, symbol: String)] = [
            ("phone", "iphone"),
            ("todo", "checklist"),
            ("gomoku", "circle.grid.3x3.fill"),
            ("chess", "checkerboard.rectangle"),
            ("minigame", "gamecontroller.fill"),
            ("team", "person.3.fill"),
            ("poke", "hand.point.right.fill"),
            ("ultra", "bolt.fill"),
            ("streak", "flame.fill"),
        ]
        return table.first { key.hasPrefix($0.prefix) }?.symbol ?? missionFallbackIcon
    }

    package static let missionFallbackIcon = "star.fill"

    // MARK: 일일 미션 (v0.3.64 서버 `daily` — 폰 1.0.13 · 맥 `DailyMissionCopy` 와 같은 낱말)
    //
    // ★ 여기에도 **제목 · 보상 숫자가 없다**. 일일 6줄의 제목("… 한 판 하기")과 5 는 서버 `daily_mission_defs()` 가 말한다
    //   (인수인계 §5-7 — 게임 이름이 바뀌면 서버가 바꾼다). 이 절에 있는 것은 묶음 이름 · 안내 한 줄 · 아이콘 표뿐이다.

    /// 〔1.0.27 · 17번〕 아직 안 한 미션 줄을 누르면 그 게임 · 할 일로 간다 — 보이는 표시는 없고 읽는 힌트만(안드로이드 `MissionOpenText.clickLabel` 과 같은 글).
    package static let missionOpenHint = "하러 가기"

    /// 일일 묶음 소제목(맥 `DailyMissionCopy.sectionTitle` 과 같은 낱말).
    package static let dailyMissionsTitle = "일일 미션"

    /// 머리 아래 회색 한 줄 — 하루가 자정(KST)에 끝나고 **받지 않은 보상은 사라진다**(사용자 결정 2026-10-22).
    /// 맥 `DailyMissionCopy.resetNote` 와 한 글자도 다르지 않다.
    package static let dailyMissionsResetNote = "자정에 초기화 · 안 받으면 사라져요"

    /// 일일 미션 줄의 보조 문장. 서버 글자를 그대로 쓰되 **이 폰이 할 수 있는 게임 줄**은 비운다 — 서버가 그 게임이 없는 옛 폰을 위해
    /// '맥에서 할 수 있어요'를 싣는데, 이 판의 폰에서는 거짓이다. 서버 글자는 바꾸지 않는다: 옛 폰(1.0.16 이하)과 안드로이드·윈도우에서는 여전히 참이다.
    ///  · 아잉 큐브(`rummy`) — 폰 1.0.16 부터.
    ///  · 아잉 뒤집기(`reversi`) — 폰 1.0.17 부터(대표 답 #d_DdwzmxPClGqk). AI 연습은 미션을 채우지 않는다(서버가 1:1 판만 센다 — 규칙 시트 몫).
    ///  · 1:1 길건너(`crossy_duel`) · 1:1 알까기(`alkkagi`) · 아잉 마작(`mahjong`) — 폰 1.0.18 부터(대표 답 "한 판에 전부" #d_xB6BJcn2nsCq).
    ///  · 아잉 언덕 드라이브(`hill` — 혼자 판) — 폰 혼자 판(가지 ios-hill-1206)부터. 서버 미션 설명이 '' 든 '맥에서 할 수 있어요' 든 이 폰에서는
    ///    비우는 것이 맞다(맥 먼저 낸 게임이라 서버가 옛 폰을 위해 '맥에서'를 실을 수 있다 — 12-07 검토).
    ///  · 아잉 윷놀이(`yut`) · 아잉 줄다리기(`tug`) — 폰 1.0.25 부터(대표 #d_Zx2k7V2aHxps).
    ///  · 아잉 탱크(`tank`) · 아잉 박치기 축구(`bump_soccer`) — 폰 1.0.25 부터(대표 #d_ln8ChyZNC6hy).
    package static func dailyMissionCaption(game: String, detail: String) -> String {
        phonePlayableMacFirstGames.contains(game) ? "" : detail
    }

    /// 〔1.0.27 · F12 · 대표 #d_w3jXDhrPWT1A "지금 하기"〕 도전(누적) 미션 줄의 보조 문장. 서버 글자를 그대로 쓰되, **폰에서 못 하는 찌르기 계열**
    /// (콕 10 · 50 · 100회 · 울트라 5회 — 계열 이름 `poke` · `ultra` 접두)의 **빈** 보조 글에는 '맥에서 할 수 있어요'를 넣는다. 줄 · 보상은 그대로이고
    /// 맥에서 찌른 보상은 폰에서도 받는다(숨기지 않는다). 서버 글자는 바꾸지 않는다 — 바꾸면 맥에도 그 말이 뜬다. 서버가 글을 실으면 그 글이 이긴다.
    package static func achievementCaption(series: String, detail: String) -> String {
        guard detail.isEmpty, MeMissionDestination.macOnlyPrefixes.contains(where: series.hasPrefix) else { return detail }
        return macOnlyMissionCaption
    }

    /// 폰에서 못 하는 미션 줄의 보조 글 — 서버가 옛 폰의 일일 줄에 싣는 글과 같은 낱말(`dailyMissionCaption` 머리말).
    package static let macOnlyMissionCaption = "맥에서 할 수 있어요"

    /// 서버가 '맥에서 할 수 있어요'를 싣는 게임 중 **이 폰이 할 수 있는 것**(위 `dailyMissionCaption`). 폰에 게임을 넣는 판에서 여기에 더한다.
    package static let phonePlayableMacFirstGames: Set<String> = ["rummy", "reversi", "crossy_duel", "alkkagi", "mahjong", "hill", "yut", "tug", "tank", "bump_soccer"]

    /// 일일 줄 아이콘(SF Symbol) — **게임 이름으로 고른다**(키가 아니다: 누적 미션의 `gomoku1` 과 일일 `daily_gomoku` 가
    /// 같은 기호를 쓰게). 미니게임 셋은 코어 `MiniGameKind.icon`(게임 화면 · 순위표가 쓰는 그 기호)이고, 1:1 셋은 맥 입구
    /// 기호와 같다(오목 3×3 격자 · 체스 체커보드 · 1:1 테트리스 반으로 나뉜 네모). 모르는 게임은 별 —
    /// 서버가 일일 미션을 더해도 줄은 그려지고 아이콘만 기본값이 된다.
    package static func dailyMissionIcon(game: String) -> String {
        if let kind = MiniGameKind(rawValue: game) { return kind.icon }
        let table: [(game: String, symbol: String)] = [
            ("gomoku", "circle.grid.3x3.fill"),
            ("chess", "checkerboard.rectangle"),
            ("tetris_duel", "rectangle.split.2x1.fill"),
            // '아잉 큐브'(2~4인 숫자 타일 러미). **내부 식별자는 `rummy` 다** — 화면 이름만 아잉 큐브이고 `aing_cube`
            // 라는 글자는 코드·서버 어디에도 없다(`aing-cube-decisions`).
            //
            // 기호가 `cube.fill` 인 까닭 셋.
            // ① **맥과 같은 기호여야 한다.** 맥 `DailyMissionCopy.icon(game:)` 이 이 값이고, 게임 이름이 아잉 **큐브**라
            //    미니게임 머리글 입구 · 초대 배너 · 미션 줄이 한 기호로 이어진다. 같은 줄이 두 기기에서 다른 그림이면
            //    사용자는 그 둘을 다른 미션으로 읽는다(기호를 고르는 기준은 모양 취향이 아니라 **한 벌인가**다).
            // ② **실루엣이 앞 일곱과 안 겹친다.** 이 표의 셋(오목 3×3 격자 · 체스 체커보드 · 1:1 테트리스 반 네모)과,
            //    그 앞에서 `MiniGameKind(rawValue:)` 가 먼저 걸러 코어 아이콘으로 가는 미니게임 넷(메트로놈 · 새 ·
            //    2×2 격자 · 걷는 사람) — 채워진 정육면체는 그 일곱 중 어느 것과도 다르다.
            // ③ **실재를 확인했다.** SF Symbols 1(2019 — macOS 10.15 · iOS 13.0)에 들어온 이름이라 이 앱의 바닥
            //    (macOS 14 · iOS 17)에서 산다. 근거는 CoreGlyphs `name_availability.plist` 의 도입 연도이고,
            //    시험이 `NSImage(systemSymbolName:)` 로 한 번 더 되묻는다 — **없는 이름은 런타임에 경고 없이 빈 칸**
            //    이 된다(그 함정은 `MiniGameKind.icon` 주석에 있다).
            ("rummy", "cube.fill"),
            // '아잉 뒤집기'(리버시 — 서버 `daily_reversi`, sort 80). 서버는 모든 플랫폼에 이 줄을 내린다(20261108200000 — 1.0.16 폰에도).
            // 폰 1.0.17 부터 게임도 있다. 표에 없으면 기본 별로 그려져 같은 줄이 맥과 다른 그림이 된다(위 ①).
            // 맥 `ReversiEntryIcon.symbol`(반은 흑, 반은 백인 원 — 뒤집히는 돌)과 같은 이름이다. 폰 설정의 화면 모드(`.system`)가
            // 이미 쓰는 이름이라 이 앱의 iOS 바닥에서 산다(시험이 `NSImage(systemSymbolName:)` 로 한 번 더 되묻는다).
            ("reversi", "circle.lefthalf.filled"),
            // '아잉 마작'(4인 리치 마작 — 서버 `daily_mahjong`, sort 90 · 20261108221000, 맥 0.3.76). 폰 1.0.18 부터 게임이 있어
            // 보조 문장을 비운다(`phonePlayableMacFirstGames`). 맥 `MahjongEntryIcon.symbol` 과 같은 이름이다(위 ①).
            ("mahjong", "square.grid.3x3.square"),
            // '1:1 길건너'(서버 `daily_crossy_duel`, sort 100 · 20261109150000, 맥 합본 판). 폰 1.0.18 부터 1:1 이 있어
            // 보조 문장을 비운다(`phonePlayableMacFirstGames`). **게임 이름은 `crossy_duel`** 이다 — 혼자 하기
            // `crossy`(위 `MiniGameKind` 가 먼저 거르는 걷는 사람 기호)와 다른 줄이라 접두로 접히면 안 된다. 체크 무늬 깃발은
            // 맥 `CrossyDuelEntryIcon`(SF `flag.checkered`)과 같은 이름이고, SF Symbols 4(2022 — macOS 13 · iOS 16)에 들어와
            // 이 앱의 바닥에서 산다(CoreGlyphs `name_availability.plist` · 시험이 `NSImage(systemSymbolName:)` 로 되묻는다).
            ("crossy_duel", "flag.checkered"),
            // '1:1 알까기'(서버 `daily_alkkagi`, sort 110 · alkkagi/v2 20261111150000, 맥 0.3.82). 폰 1.0.18 부터 게임이 있어
            // 보조 문장을 비운다(`phonePlayableMacFirstGames`). 맥 `AlkkagiEntryIcon.symbol`(SF `circle.hexagongrid.fill`)과
            // 같은 이름이다(위 ① — 맥 사이드바 문 · 미션 줄이 이미 쓰는 기호). SF Symbols 1(2019 — macOS 10.15 · iOS 13)에 들어와 이 앱의
            // 바닥에서 산다(CoreGlyphs `name_availability.plist` · 시험이 `NSImage(systemSymbolName:)` 로 되묻는다).
            ("alkkagi", "circle.hexagongrid.fill"),
            // '아잉 윷놀이'(서버 `daily_yut`, sort 120) · '아잉 줄다리기'(서버 `daily_tug`). 맥 `YutEntryIcon.symbol` · 줄다리기 입구와 같은 이름이다(위 ①).
            ("yut", "circle.grid.cross"),
            ("tug", "figure.strengthtraining.functional"),
            // '아잉 박치기 축구'(서버 `daily_bump_soccer`, sort 140 · 계약 §10). 폰 게임 카드 · 맥 문 기호와 같은 이름
            // (`GamesSoccerText.entrySymbol` — SF Symbols 3 · iOS 15 · macOS 12 부터라 이 앱의 바닥에서 산다). 없으면 별로 떨어진다.
            // 보조 문장 표(`phonePlayableMacFirstGames`)에는 안 넣는다 — 서버 detail 이 `''` 다(계약 §1 '맥 먼저 문구 여부는 출시 때').
            // 출시 때 '맥에서 할 수 있어요'를 싣기로 하면, 아이폰 1:1 문(`bump_soccer_ios_min_build`)이 열린 판에서 여기에 더한다.
            ("bump_soccer", "soccerball"),
        ]
        return table.first { $0.game == game }?.symbol ?? missionFallbackIcon
    }

    // MARK: 메뉴 그룹

    package static let profileMenuDetail = "사진 · 별명"
    package static let feedbackMenuDetail = "버그 · 요청"

    // MARK: 캐릭터 · 상점 (맥 ShopText · WorkTimerStore 상점 문구)

    package static let shopLede = "루비는 미니게임 순위 상품과 근무 미션으로 모여요. 산 캐릭터는 계속 가져요."
    package static let buyShort = "사기"
    package static let previewCaption = "근무 중이면 웃고, 쉬면 시무룩해요"
    package static let previewWorking = "근무 중"
    package static let previewOff = "근무 안 함"

    /// "유령 미리 보기".
    package static func previewTitle(_ name: String) -> String {
        "\(name) 미리 보기"
    }

    /// "3/6 보유".
    package static func ownedCount(owned: Int, total: Int) -> String {
        "\(max(0, owned))/\(max(0, total)) \(MeText.owned)"
    }

    /// 구매 막대 둘째 줄(살 수 있을 때): "사고 나면 루비 17개 남아요".
    package static func remainingAfterPurchase(price: Int, balance: Int) -> String {
        "사고 나면 루비 \(max(0, balance - price))개 남아요"
    }

    package static let charactersTitle = "캐릭터"
    package static let shopTitle = "상점"
    package static let pickerTitle = "캐릭터 고르기"
    package static let pickerCaption = "맥·PC 오버레이, 맥 메뉴바와 울트라 찌르기에 나오는 내 캐릭터예요."
    /// 맥 `WorkTimerStore.alreadyOwnedNotice`.
    package static let alreadyOwned = "이미 갖고 있어요"
    /// 맥 `WorkTimerStore.pickSomethingNotice`.
    package static let pickSomething = "살 것을 골라 주세요"
    package static let bought = "샀어요!"
    package static let buyFailed = "구매 실패"
    package static let buyAction = "구매하기"
    package static let owned = "보유"
    package static let equipped = "착용 중"
    /// 〔B12〕 캐릭터 고르기 머리 판 단추 — 고른 캐릭터를 입는다(안드로이드 `MeText.wear` 와 같은 글).
    package static let wear = "착용"
    /// 〔B12〕 입지 않은 캐릭터를 골랐을 때 머리 판 둘째 줄.
    package static func pickedNotWorn(_ wornName: String) -> String { "\(owned) · 지금 입은 캐릭터는 \(wornName)" }
    /// 착용값 조회 실패(요약 줄 — 루트는 당겨서 새로고침이 다시 묻는다).
    package static let equippedLoadFailed = "착용 정보를 불러오지 못했어요"
    /// 머리 카드: 프로필 조회가 한 번도 성공하지 못했다(곁에 [다시 시도]).
    package static let headerLoadFailed = "프로필을 불러오지 못했어요"
    package static let characterSaved = "캐릭터를 바꿨어요"
    package static let characterSaveFailed = "캐릭터 저장 실패"
    package static let characterNotOwned = "안 산 캐릭터예요 — 상점에서 살 수 있어요"
    package static let goToShop = "상점 가기"
    package static let shopFailed = "상점을 불러오지 못했어요"

    /// 맥 `ShopText.cardPrice`.
    package static func cardPrice(owned: Bool, price: Int?) -> String {
        if owned { return MeText.owned }
        guard let price else { return "—" }
        return "\(max(0, price))"
    }

    package static func lockedCharacter(_ name: String) -> String {
        "\(name)\(particle(name, withFinal: "은", withoutFinal: "는")) 아직 없어요 — 상점에서 살 수 있어요"
    }

    package static func purchaseConfirmTitle(name: String) -> String {
        "\(name)\(particle(name, withFinal: "을", withoutFinal: "를")) 살까요?"
    }

    /// 받침에 따라 조사를 고른다("유령을" · "여우를"). 한글 음절이 아니면(영문 id 등) 받침 없는 쪽.
    package static func particle(_ word: String, withFinal: String, withoutFinal: String) -> String {
        guard let last = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return withoutFinal }
        return (last.value - 0xAC00) % 28 == 0 ? withoutFinal : withFinal
    }

    package static func purchaseConfirmMessage(price: Int, balance: Int) -> String {
        "루비 \(price)개를 써요 · 남는 루비 \(max(0, balance - price))개"
    }

    // MARK: 캐릭터 뽑기 (v0.3.54 — 뽑기 문구 본체는 코어 `GachaText`(맥과 한 벌), 여기는 폰 화면이 더 쓰는 줄만)

    /// 뽑기 카드 설명 한 줄. 값은 서버 `gacha.price` 다(50 을 다시 적지 않는다).
    package static func gachaLede(price: Int) -> String {
        "루비 \(max(0, price))개로 캐릭터 하나를 뽑아요"
    }

    /// 앞 뽑기가 아직 떠 있을 때 기계 손잡이를 잠근 이유(덮개를 닫았다 다시 연 새 기계 · 두 번 깎지 않는다).
    package static let gachaPullBusy = "앞 뽑기 결과를 받는 중이에요"

    /// 상점 카드의 마지막 결과 줄(보이스오버 앞말) — 기계를 닫은 뒤에도(공개 전에 닫았어도) 무엇을 뽑았는지 남긴다.
    package static let gachaLastResult = "방금 뽑은 결과"

    /// 뽑기 결과 줄(상점 카드)이 그리는 값 — 머리말 · 둘째 줄 · 희귀 마감. **문구는 코어 `GachaText` 그대로**다(같은 말을 두 곳에
    /// 두지 않는다). 희귀 둘(황금 v0.3.54 · 무지개 v0.3.59)은 머리말이 "황금 아잉이!" · "무지개 아잉이!" 이고 둘째 줄이 **늘** 있다
    /// (처음이면 "새 캐릭터: …" · 중복이면 "이미 있는 … → 조각 +1"). 평범한 캐릭터는 머리말 한 줄뿐이다.
    ///
    /// 왜 여기인가: 뷰(`MeGachaLastResultRow`)는 `#if os(iOS)` 라 macOS 스위트가 한 줄도 못 본다(저장소 메모 '폰 뷰는 맥 스위트가
    /// 못 본다'). 머리말을 금으로 못 박는 결함(`goldHeadline`)은 **값으로** 잡혀야 하므로 판정을 플랫폼 무관한 이 자리에 두고,
    /// 뷰는 이 값만 받아 칠한다(`MobileTheme.ink(_:otherwise:)` · `MobileTheme.tint(_:otherwise:)`).
    package static func gachaResultLines(_ result: GachaPullResult, name: String)
        -> (headline: String, detail: String?, finish: CharacterManifest.Finish) {
        (GachaText.rareHeadline(result.kind) ?? GachaText.headline(for: result, name: name),
         GachaText.detail(for: result, name: name),
         CharacterManifest.Finish(characterID: result.characterID))
    }

    /// 확률 시트 한 줄을 강조하는가(이름 굵게 + 이름·확률을 희귀 빛깔로). **희귀 둘 다** 참이다 —
    /// `isGold` 로 가르면 무지개가 평범한 줄이 된다(v0.3.59). 뷰가 가르는 그 값이 여기 있다.
    package static func gachaOddsEmphasized(_ row: GachaOddsRow) -> Bool { row.finish.isRare }

    /// 뽑기 전용 캐릭터(황금 · 무지개)를 얻는 길. 교환값을 알면(서버 `shard_costs`) "뽑기 또는 조각 N개", 모르면 코어의 "뽑기로만" 문장.
    /// 값은 서버가 준 것만 쓴다 — 교환값을 박아 두면 서버가 값을 바꾸는 날 화면이 거짓말을 한다.
    package static func gachaAcquirePhrase(shardCost: Int?) -> String {
        guard let shardCost, shardCost > 0 else { return GachaText.gachaOnlyHint }
        return "뽑기 또는 \(GachaText.shardCost(shardCost))로 얻을 수 있어요"
    }

    /// 조각 교환 전용(흑우 아잉이 — 맥 0.3.78 · 폰 1.0.18)을 얻는 길 — 뽑기에서는 안 나온다. 교환값을 알면 "조각 20개 교환으로만 …".
    package static func shardOnlyAcquirePhrase(shardCost: Int?) -> String {
        guard let shardCost, shardCost > 0 else { return GachaText.shardOnlyHint }
        return "\(GachaText.shardCost(shardCost)) 교환으로만 얻을 수 있어요"
    }

    /// 뽑기 전용 · 조각 교환 전용을 id 로 가른 얻는 길(타일 · 안내 · 보이스오버가 이 한 곳을 묻는다).
    package static func acquirePhrase(id: String, shardCost: Int?) -> String {
        CharacterCatalog.isShardOnlyBuiltIn(id) ? shardOnlyAcquirePhrase(shardCost: shardCost) : gachaAcquirePhrase(shardCost: shardCost)
    }

    /// 상점에서 얻는 길 타일을 눌렀을 때 — "흑우 아잉이는 조각 20개 교환으로만 얻을 수 있어요" · 뽑기 전용은 `gachaOnlyNotice` 와 같다.
    package static func acquireNotice(id: String, shardCost: Int?) -> String {
        let name = MeCharacterCards.displayName(for: id)
        return "\(name)\(particle(name, withFinal: "은", withoutFinal: "는")) \(acquirePhrase(id: id, shardCost: shardCost))"
    }

    /// 고르기에서 안 가진 얻는 길 캐릭터를 눌렀을 때(뽑기 전용 · 조각 교환 전용).
    package static func lockedAcquireCharacter(id: String, shardCost: Int?) -> String {
        let name = MeCharacterCards.displayName(for: id)
        return "\(name)\(particle(name, withFinal: "은", withoutFinal: "는")) 아직 없어요 — \(acquirePhrase(id: id, shardCost: shardCost))"
    }

    /// 상점에서 뽑기 전용 타일을 눌렀을 때: "황금 아잉이는 뽑기 또는 조각 20개로 얻을 수 있어요"(무지개 아잉이도 같은 말 —
    /// 이름·교환값을 받으므로 희귀가 늘어도 문구는 그대로다).
    package static func gachaOnlyNotice(_ name: String, shardCost: Int?) -> String {
        "\(name)\(particle(name, withFinal: "은", withoutFinal: "는")) \(gachaAcquirePhrase(shardCost: shardCost))"
    }

    /// 고르기에서 안 가진 뽑기 전용 캐릭터를 눌렀을 때(`lockedCharacter` 의 "상점에서 살 수 있어요"는 이 캐릭터에 거짓이다).
    package static func lockedGachaCharacter(_ name: String, shardCost: Int?) -> String {
        "\(name)\(particle(name, withFinal: "은", withoutFinal: "는")) 아직 없어요 — \(gachaAcquirePhrase(shardCost: shardCost))"
    }

    /// 서버가 뽑기 전용 캐릭터를 `not_owned` 로 거절했을 때(`characterNotOwned` 의 짝).
    package static let gachaCharacterNotOwned = "아직 없는 캐릭터예요 — 뽑기나 조각 교환으로 얻을 수 있어요"

    /// 타일 상태 줄(좁다): 교환값을 알면 "뽑기 · 조각 20", 모르면 "뽑기 전용". 긴 문장은 안내 줄·보이스오버가 말한다.
    package static func gachaTileStatus(shardCost: Int?) -> String {
        guard let shardCost, shardCost > 0 else { return GachaText.gachaOnly }
        return "\(GachaText.pullButton) · 조각 \(shardCost)"
    }

    /// 타일 보이스오버: "황금 아잉이, 뽑기 또는 조각 20개로 얻을 수 있어요"(무지개 아잉이도 같은 꼴).
    package static func gachaTileAccessibility(name: String, shardCost: Int?) -> String {
        "\(name), \(gachaAcquirePhrase(shardCost: shardCost))"
    }

    /// 확률표 머리(캐릭터 · 상점가 · 확률).
    package static let gachaOddsColumnName = "캐릭터"
    package static let gachaOddsColumnPrice = "상점가"
    package static let gachaOddsColumnPercent = "확률"

    /// 조각 교환 진입 버튼("조각 3개 · 교환"). 조각 수를 모르면 "조각 교환".
    package static func gachaExchangeEntry(shards: Int?) -> String {
        guard let shards else { return GachaText.exchangeTitle }
        return "\(GachaText.shards(max(0, shards))) · \(GachaText.exchangeButton)"
    }

    /// 교환 확인 제목: "여우를 조각 2개로 교환할까요?".
    package static func exchangeConfirmTitle(name: String, cost: Int) -> String {
        "\(name)\(particle(name, withFinal: "을", withoutFinal: "를")) \(GachaText.shardCost(cost))로 교환할까요?"
    }

    /// 교환 확인 본문: "남는 조각 1개".
    package static func exchangeConfirmMessage(cost: Int, shards: Int) -> String {
        "남는 조각 \(max(0, shards - cost))개"
    }

    package static let exchangeAction = "교환하기"

    /// 교환 줄을 눌렀지만 못 바꿀 때의 한 줄(버튼이 잠겨 있어 보통은 안 닿는다 — 늦게 온 상태 변화의 방어선).
    /// 바꿀 수 있으면 nil.
    package static func exchangeBlocked(_ availability: GachaExchangeAvailability) -> String? {
        switch availability {
        case .owned: return GachaText.alreadyOwned
        case .short(_, let missing): return GachaText.shardShortfall(missing: missing)
        case .unknownShards: return "조각 수를 아직 몰라요 — 상점을 다시 열어 주세요"
        case .notExchangeable: return GachaText.notExchangeable
        case .available: return nil
        }
    }

    /// 교환 줄 보이스오버: "여우, 조각 2개, 교환할 수 있어요" · "…, 조각 1개 더 필요해요" · "…, 보유".
    package static func exchangeRowAccessibility(name: String, availability: GachaExchangeAvailability) -> String {
        switch availability {
        case .owned: return "\(name), \(GachaText.owned)"
        case .available(let cost): return "\(name), \(GachaText.shardCost(cost)), 교환할 수 있어요"
        case .short(let cost, let missing): return "\(name), \(GachaText.shardCost(cost)), \(GachaText.shardShortfall(missing: missing))"
        case .unknownShards(let cost): return "\(name), \(GachaText.shardCost(cost))"
        case .notExchangeable: return "\(name), \(GachaText.notExchangeable)"
        }
    }

    // MARK: 프로필 (맥 WorkTimerStore.updateDisplayName · CheckSettingsView 별명)

    package static let profileTitle = "프로필"
    package static let displayNameLabel = "별명"
    /// 맥 설정 창 별명 설명과 같은 문장.
    package static let displayNameHelp = "팀 목록과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
    /// 〔1.0.20〕 group 모드 — 맥 `DisplayNameSettingsCopy.caption(groupWording: true)` 와 같은 글자.
    package static let displayNameHelpGroup = "그룹 현황과 순위판에 보이는 이름이에요. 한 번 바꾸면 일주일 동안 다시 못 바꿔요."
    package static let displayNameSave = "저장"
    package static let displayNameEmpty = "별명을 입력해 주세요"
    package static let displayNameTaken = "이미 쓰고 있는 별명이에요"
    package static let displayNameInvalid = "지금은 별명을 바꿀 수 없어요"
    package static let displayNameNetwork = "연결이 불안정해요. 잠시 후 다시 시도해 주세요"
    package static let displayNameSaved = "별명을 바꿨어요"
    package static let avatarChange = "사진 바꾸기"
    /// 맥 `performAvatarUpdate` 의 문장.
    package static let avatarSaved = "프로필 사진 변경됨"
    package static let avatarFailed = "사진 업로드 실패"
    package static let avatarUnreadable = "사진을 읽지 못했어요 — 다른 사진을 골라 주세요"
    package static let avatarUploading = "올리는 중…"
    /// 사진과 캐릭터 중 무엇이 '나'로 쓰이는지(w14 비평 28).
    /// 사진이 없으면 다른 사람 화면의 내 아바타 자리에 착용 캐릭터가 선다(2026-09-20 — 기본 아바타 = 착용 캐릭터).
    /// 〔1.0.24 얼굴 규칙 #d_ZyQZSTg31DEm〕 "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터" — 안드로이드 판 13 과 같은 글.
    package static let avatarRoleNote = "사진과 별명은 목록·순위·대화에 나와요. 사진이 없거나 같은 그룹이 아닌 사람에게는 착용 캐릭터가 대신 보여요."
    package static let characterRoleTitle = "크게 보이는 자리에는 캐릭터가 나와요"
    package static let characterRoleNote = "지금 탭 카드·나 탭·프로필 위·게임 판, 맥 메뉴바와 맥·PC 오버레이에서 착용 캐릭터가 나를 대신해요."
    /// 서버 쿨타임(7일). 맥 `WorkTimerStore.displayNameCooldownSeconds`.
    package static let displayNameCooldownSeconds: TimeInterval = 7 * 24 * 3600

    package static func displayNameTooLong(_ maxLength: Int) -> String {
        "별명은 \(maxLength)자까지 쓸 수 있어요"
    }

    /// 맥 `WorkTimerStore.normalizedDisplayName` — 서버 normalize_display_name() 의 거울(NFC · 제어/서식 문자 제거(ZWJ 유지) · 연속 공백 1칸 · 앞뒤 공백 제거).
    package static func normalizedDisplayName(_ raw: String) -> String {
        let composed = raw.precomposedStringWithCanonicalMapping
        let kept = composed.unicodeScalars.filter { scalar in
            if scalar == "\u{200D}" { return true }
            let category = scalar.properties.generalCategory
            return category != .control && category != .format
        }
        return String(String.UnicodeScalarView(kept))
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// 서버가 세는 길이(코드포인트).
    package static func displayNameLength(_ raw: String) -> Int {
        normalizedDisplayName(raw).unicodeScalars.count
    }

    /// 맥 `displayNameUnlockDate` — '마지막 변경 + 7일'이 속한 KST 날짜의 00:00.
    package static func displayNameUnlockDate(changedAt: Date) -> Date {
        TeamWeeklyGoal.koreanDayStart(for: changedAt.addingTimeInterval(displayNameCooldownSeconds))
    }

    /// 맥 `displayNameCooldownMessage` 와 같은 문장.
    package static func displayNameCooldownMessage(availableAt: Date) -> String {
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.month, .day], from: availableAt)
        return "일주일에 한 번만 바꿀 수 있어요 · \(c.month ?? 1)월 \(c.day ?? 1)일부터"
    }

    // MARK: 제보 (코어 FeedbackText 를 그대로 쓰고, 폰만의 문장만 여기)

    package static let feedbackTitle = "제보"
    package static let feedbackReplyBadge = "새 답장"
    package static let feedbackKindLabel = "종류"

    /// "앱 0.1.0 (1) · iOS 18.2 · 연결 상태 정보가 함께 전송돼요" — 자동으로 실리는 것을 밝히는 한 줄(맥 `FeedbackText.autoAttachNotice` 의 폰판).
    /// 〔1.0.24 · B49〕 진단 줄(알림 권한 · 알림 기기 · 초인종 — `MeFeedbackDiagnostics`)을 실으면 맥처럼 '연결 상태'를 밝힌다 —
    /// 몰래 보내지 않는다는 약속이 이 문장이라, 실어 보내는 것이 늘면 문장도 는다. 꼬리("정보가 함께 전송돼요")는 그대로.
    package static func feedbackAutoAttach(appVersion: String, osVersion: String, includesDiagnostics: Bool = false) -> String {
        var line = feedbackVersionLine(appVersion: appVersion, osVersion: osVersion)
        if includesDiagnostics { line += " · \(feedbackDiagnosticsTerm)" }
        return "\(line) 정보가 함께 전송돼요"
    }
    /// 맥 `FeedbackText.diagnosticsTerm` 과 같은 말.
    package static let feedbackDiagnosticsTerm = "연결 상태"

    /// "앱 0.1.0 (1) · iOS 18.2" — 서버에 싣는 앱 버전 값은 "iOS 0.1.0 (1)"(맥 제보와 가르는 머리말)이라 운영체제 줄과 'iOS' 가 두 번
    /// 겹쳤다. **보여 줄 때만** 앞의 "iOS " 를 "앱 " 으로 바꾼다(보내는 값은 그대로). 운영체제 값이 없으면 앱 버전만.
    package static func feedbackVersionLine(appVersion: String, osVersion: String?) -> String {
        let app = appVersion.hasPrefix("iOS ") ? "앱 \(appVersion.dropFirst(4))" : appVersion
        guard let osVersion, !osVersion.isEmpty else { return app }
        return "\(app) · \(osVersion)"
    }

    /// 제보 상태 칩의 뜻 색 갈래(초록 금지 — 초록은 근무·달성 전용): 미해결 = 대기(앰버) · 진행 = 파랑 · 완료·보류·모름 = 회색.
    package enum FeedbackStatusTone: Equatable, Sendable {
        case pending, accent, neutral
    }

    package static func feedbackStatusTone(_ status: FeedbackStatus) -> FeedbackStatusTone {
        switch status {
        case .open: return .pending
        case .inProgress: return .accent
        case .done, .held, .other: return .neutral
        }
    }

    /// 맥 `FeedbackFailure.notice` 와 같은 갈림(원문 서버 예외는 절대 보여 주지 않는다).
    package static func feedbackFailure(_ error: Error, fallback: String, schemaMissing: String? = nil) -> String {
        guard let serviceError = error as? SupabaseWorkServiceError else { return fallback }
        switch serviceError {
        case .authMessage(let message):
            let upper = message.uppercased()
            if upper.contains("FEEDBACK_RATE_LIMIT") { return FeedbackText.rateLimited }
            if upper.contains("FEEDBACK_FORBIDDEN") { return FeedbackText.forbidden }
            return fallback
        case .rateLimited:
            return FeedbackText.rateLimited
        case .databaseSchemaMissing:
            return schemaMissing ?? fallback
        default:
            return fallback
        }
    }

    /// 맥 `sortedForFeedbackList`: 미해결 먼저 → 최신순(모르면 뒤) → id.
    package static func sortedFeedback(_ reports: [FeedbackReport]) -> [FeedbackReport] {
        reports.sorted { lhs, rhs in
            if lhs.status.isOpen != rhs.status.isOpen { return lhs.status.isOpen }
            switch (lhs.createdAt, rhs.createdAt) {
            case let (l?, r?) where l != r: return l > r
            case (nil, .some): return false
            case (.some, nil): return true
            default: break
            }
            return lhs.id < rhs.id
        }
    }

    // MARK: 설정 (맥 CheckSettingsView "내 정보")

    package static let settingsTitle = "설정"
    package static let privacySection = "공개 설정"
    // 〔1.0.20 · 명세 12-4 · RK-02〕 그룹 모드의 순위 공개 절 — 판마다 둘 + 대결 한 쌍(안드로이드 판 10 과 같은 글).
    package static let rankSection = "순위 공개"
    package static let rankTokenHeader = "AI 토큰"
    package static let rankMiniGameHeader = "미니게임"
    package static let rankDuelHeader = "1:1 대결"
    package static let rankGroupTitle = "내 그룹 순위에 보이기"
    package static let rankGlobalTitle = "전체 순위 공개"
    package static let rankTokenGroupDetail = "끄면 내 그룹 사람들의 AI 토큰 순위에 내 사용량이 안 보여요."
    package static let rankMiniGameGroupDetail = "끄면 내 그룹 사람들의 미니게임 순위에 내 기록이 안 보여요."
    package static let rankDuelGroupDetail = "끄면 내 그룹 사람들의 대결 순위에 내 전적이 안 보여요."
    package static let rankGlobalDetail = "켜면 전체 순위 공개를 켠 사람끼리 서로 보여요."
    package static let rankMiniGameGlobalDetail = "켜면 전체 순위 공개를 켠 사람끼리 서로 보여요 · 미니게임 상금도 켠 사람끼리 겨뤄요."
    package static let rankSwitchesLoadFailed = "전체 순위 공개 설정을 불러오지 못했어요"
    package static let tokenPublicTitle = "AI 토큰 사용량 공개"
    package static let tokenPublicDetail = "끄면 AI 토큰 순위판에서 내 사용량이 다른 사람에게 보이지 않아요."
    package static let miniGamePublicTitle = "미니게임 순위 공개"
    package static let miniGamePublicDetail = "끄면 내 최고기록이 순위표에 안 보이고 올라가지도 않아요."
    package static let privacySaveFailed = "공개 설정을 저장하지 못했어요 — 잠시 뒤 다시 시도해 주세요"
    /// 공개 설정을 한 번도 못 읽었다(스위치가 꺼져 있는 이유 · 폰만의 문장).
    /// 공용 `LoadFailureRow` 가 [다시 시도]를 곁에 둔다 — 문장에 할 일을 또 적지 않는다(탭 사이 실패 문구 맞춤).
    package static let privacyLoadFailed = "공개 설정을 불러오지 못했어요"

    /// 안전 절(앱스토어 심사 지침 1.2) — 지금은 [차단한 사람] 한 행이다. 글자는 메시지 탭의 차단 문구
    /// (코어 `BlockReportText` — 맥과 한 벌)를 그대로 쓴다: 차단을 거는 곳과 푸는 곳이 두 벌의 말을 하면 안 된다.
    package static let safetySection = "안전"

    package static let pushSection = "알림"
    /// 종류별 토글 아래 한 줄(제목은 `PushKind.settingTitle` — 설명 시트와 같은 이름).
    package static func pushDetail(_ kind: PushKind) -> String {
        switch kind {
        case .message: return "누가 메시지를 보내면 알려 줘요."
        case .gomokuInvite: return "1:1 오목 대결 신청이 오면 알려 줘요."
        // 〔1.0.27 · A09〕 같은 줄이 신고 검토 마침도 켜고 끈다(`PushKind.setting`).
        case .feedbackReply: return "보낸 제보에 답장이 오거나 신고 검토가 끝나면 알려 줘요."
        // 토글 목록(`PushKind.configurable`)에는 없다 — 끌 수 없는 알림이다. 빠짐없는 switch 라 문장만 둔다.
        case .workCheck: return "폰으로 연 근무를 2시간 30분 넘게 확인하지 않으면 한 번 물어봐요."
        // 1.0.20 — 그룹 대화방 문이 열렸을 때만 토글 줄이 선다(`PushKind.settingsRows`). 안드로이드 판 10 과 같은 글.
        case .teamChat: return "내 그룹 대화방에 새 글이 오면 알려 줘요."
        // 〔1.0.25 · B02〕 그룹 문이 열렸을 때 '그룹 대화방' 아래 두 줄(`PushKind.settingsRows`).
        case .teamJoinRequest: return "누가 내 그룹에 들어오고 싶어 하면 알려 줘요."
        case .teamJoinResult: return "보낸 가입 요청이 처리되면 알려 줘요."
        // 〔1.0.27 · A12〕 토글 목록에 없다(운영자 전용 — 서버가 운영자에게만 보낸다). 빠짐없는 switch 라 문장만 둔다.
        case .feedbackAdmin: return "새 제보나 이어 쓴 글이 오면 알려 줘요."
        // 〔1.0.27 · A09〕 토글 목록에 없다('제보 답장' 줄이 함께 켜고 끈다). 빠짐없는 switch 라 문장만 둔다.
        case .reportDone: return "보낸 신고의 검토가 끝나면 알려 줘요."
        // 〔1.0.25 · B02〕 대결 신청 줄 — 게임 이름을 넣는다(여덟 줄이 같은 글이면 어느 줄이 무엇인지 설명이 못 가른다).
        // 체스 글은 안드로이드 판 10 `NotificationTwoLayer.kindDetail` 과 같다.
        case .chessInvite: return "1:1 체스 대결 신청이 오면 알려 줘요."
        case .tetrisInvite: return "1:1 테트리스 대결 신청이 오면 알려 줘요."
        case .reversiInvite: return "1:1 아잉 뒤집기 대결 신청이 오면 알려 줘요."
        case .crossyDuelInvite: return "1:1 길건너 대결 신청이 오면 알려 줘요."
        case .alkkagiInvite: return "1:1 알까기 대결 신청이 오면 알려 줘요."
        case .rummyInvite: return "아잉 큐브 방에 초대받으면 알려 줘요."
        case .mahjongInvite: return "아잉 마작 방에 초대받으면 알려 줘요."
        }
    }
    package static let pushPrefsUnknown = "알림 종류 설정을 아직 못 읽었어요 — 잠시 뒤 다시 열어 주세요"
    package static let openSystemSettings = "설정 앱에서 켜기"

    // MARK: 화면 모드 (폰만의 문장 — 기기 설정, 서버에 올리지 않는다)

    package static let appearanceSection = "화면 모드"
    /// 위젯은 iOS 가 홈 화면 모드로 그린다 — 앱 설정을 따르지 않는다는 것을 칸 아래 한 줄로 밝힌다.
    package static let appearanceWidgetNote = "위젯은 이 설정과 상관없이 아이폰 설정을 따라요."

    package static func appearanceTitle(_ mode: MobileAppearanceMode) -> String {
        switch mode {
        case .system: return "시스템 설정 따르기"
        case .light: return "라이트"
        case .dark: return "다크"
        }
    }

    package static func appearanceSymbol(_ mode: MobileAppearanceMode) -> String {
        switch mode {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    package static let teamSection = "팀"
    package static let inviteCodeTitle = "팀 코드"
    package static let inviteCodeShare = "팀 코드 공유"
    package static let inviteCodeMissing = "팀 코드를 아직 못 읽었어요"
    package static let centerRowTitle = "소속 센터"
    package static let centerLoadFailed = "소속 센터를 아직 못 읽었어요"

    /// 소속 센터 행의 값 아래 한 줄. 바꾸는 길은 없다(읽기 전용 — 운영자가 고친다). 폰의 배지는 아바타 모서리가 아니라 이름 줄에 서므로
    /// `.chosen` 은 맥 문장("아바타 모서리에…")을 쓰지 않는다. 나머지는 코어 문장 그대로다.
    package static func centerRowCaption(_ state: CenterSettingsRowState) -> String {
        if case .chosen = state { return "이름 줄에 배지로 보여요. 바꾸려면 운영자에게." }
        return state.caption
    }

    package static func inviteShareMessage(teamName: String?, code: String) -> String {
        let team = teamName.map { "「\($0)」 " } ?? ""
        return "\(CheckMobileIdentifiers.appDisplayName) \(team)팀 코드: \(code)\n맥·PC 앱에서 가입할 때 이 코드를 입력하면 같은 팀이 돼요."
    }

    package static let accountSection = "계정"
    package static let signOut = "로그아웃"
    package static let signOutConfirmTitle = "로그아웃할까요?"
    package static let signOutConfirmMessage = "이 폰에서만 로그아웃돼요. 맥·PC 앱은 그대로예요."
    package static let signingOut = "로그아웃하는 중…"
    /// 〔1.0.27 · 9번 · 대표 #d_io31pa62n43h〕 근무 중에 로그아웃 — 맥 B08(#d_flu65MoolPhL)과 같은 세 갈래 · 안드로이드 판 16 과 같은 글.
    package static let signOutWorkingMessage = "지금 근무 중이에요."
    package static let signOutEndingWork = "근무도 끝내고 로그아웃"
    package static let signOutKeepingWork = "근무는 두고 로그아웃"
    /// 근무를 끝내지 못해 로그아웃하지 않았다(연결 · 서버 실패 — 근무가 열린 채 로그아웃하지 않는다).
    package static let signOutWorkStopFailed = "근무를 끝내지 못해 로그아웃하지 않았어요. 연결되면 다시 눌러 주세요"

    // MARK: 계정 삭제 (앱스토어 5.1.1(v) — 폰만의 문장. 맥에는 이 화면이 없다)

    /// 개인정보 처리방침 — 앱스토어 5.1.1(i) 는 스토어 메타데이터와 **앱 안** 둘 다에 링크를 요구한다.
    /// 주소는 저장소 docs/ 를 GitHub Pages 로 켜 만든 것이다(같은 문서가 스토어 제출 폼의 처리방침 URL 이기도 하다).
    package static let privacyPolicy = "개인정보 처리방침"
    package static let privacyPolicyURL = URL(string: "https://yehsung.github.io/check/privacy")!
    /// 이용약관 — 가입 화면에만 있으면 가입 뒤에는 다시 볼 길이 없다(맥 설정 머리 줄과 같은 문서). 주소는 코어 한 곳이다.
    package static let termsOfService = "이용약관"
    package static let termsOfServiceURL = CheckAppLinks.termsOfService

    package static let deleteAccount = "계정 삭제"
    package static let deleteAccountTitle = "계정을 지울까요?"
    /// 무엇이 사라지는지 먼저 말한다 — 목록(`deleteAccountItems`)이 그 아래.
    package static let deleteAccountLede = "이 계정의 모든 것이 서버에서 지워져요."
    /// 지워지는 것(서버 계약 — FK cascade). 순서는 사용자가 아까워할 것부터.
    package static let deleteAccountItems = ["근무 기록", "메시지", "할 일", "캐릭터와 루비", "순위 기록"]
    /// 되돌릴 수 없다는 한 줄. 맥도 같은 계정이라 다음 갱신에서 로그아웃된다.
    package static let deleteAccountIrreversible = "되돌릴 수 없어요. 맥·PC 앱도 같이 로그아웃돼요."
    /// 제보는 `feedback_reports.user_id` 가 set null 이라 내용만 익명으로 남는다(서버 계약 — 의도된 동작). 숨기지 않고 밝힌다.
    package static let deleteAccountFeedbackNote = "보낸 제보는 작성자 없이 내용만 남아요."
    package static let deleteAccountPasswordPrompt = "비밀번호 확인"
    /// 왜 비밀번호를 또 묻는지 — 로그인 상태만으로 지울 수 있으면 잠금 해제된 폰을 집은 사람이 지운다.
    package static let deleteAccountPasswordHelp = "본인 확인을 위해 비밀번호를 다시 입력해 주세요."
    package static let deleteAccountConfirm = "영구 삭제"
    package static let deletingAccount = "지우는 중…"
    /// 〔1.0.20〕 구글 · 애플로만 든 계정에 비밀번호 길로 들어왔을 때(안드로이드 판 10 과 같은 글).
    package static let deleteAccountSocialReauth = "구글·애플로 가입한 계정이에요 · 가입한 계정으로 다시 로그인하면 지워져요"
    /// 〔1.0.20〕 재로그인 창을 닫았다(아무것도 지우지 않았다).
    package static let deleteAccountSocialCancelled = AccountDeletionSocialText.cancelled
    /// 〔1.0.20〕 재로그인이 다른 사람이었다(그 세션만 닫았다).
    package static let deleteAccountSocialMismatch = AccountDeletionSocialText.mismatch
    /// 〔1.0.20 · 안전〕 비밀번호 재인증이 다른 계정이었다(재인증 세션만 닫았다). 세 기기 같은 글자 — 공용 층 한 곳(9물결 956374f0).
    package static let deleteAccountMismatch = AccountDeletionCommonText.accountMismatch

    /// 〔1.0.20〕 소셜 계정 삭제 화면의 본인 확인 줄(비밀번호 칸 자리 — 안드로이드 판 10 과 같은 글).
    package static func deleteAccountSocialHelp(_ provider: SocialProvider) -> String {
        AccountDeletionSocialText.reauthHelp(provider)
    }

    /// 실패 이유 → 문장(세션 스토어는 갈래만 돌려준다). 원인과 할 일을 말하고, 원문 서버 예외는 절대 싣지 않는다.
    package static func deleteAccountFailure(_ reason: MobileAccountDeletionFailure) -> String {
        switch reason {
        case .notSignedIn: return MobileSessionText.signInAgain
        case .alreadyRunning: return deletingAccount
        case .passwordRequired: return "비밀번호를 입력해 주세요"
        case .emailUnknown: return "로그인 이메일을 알 수 없어요 — 로그아웃한 뒤 다시 로그인해서 시도해 주세요"
        case .wrongPassword: return "비밀번호가 맞지 않아요"
        case .reauthRejected(let message): return message
        case .network: return MobileLoadText.checkConnection
        // 앱이 서버 배포보다 먼저 나간 창 — "고장"이 아니라 "아직"이라고 말하고, 기다리는 것 말고 할 수 있는 일(제보)도 준다.
        case .serverNotReady: return "계정 삭제가 아직 서버에 준비되지 않았어요 — 잠시 뒤 다시 시도하거나 제보로 알려 주세요"
        case .rejected: return "계정을 지우지 못했어요 — 잠시 뒤 다시 시도해 주세요"
        case .socialReauthRequired: return deleteAccountSocialReauth
        case .socialReauthCancelled: return deleteAccountSocialCancelled
        case .socialAccountMismatch: return deleteAccountSocialMismatch
        case .accountMismatch: return deleteAccountMismatch
        }
    }

    /// 설정 맨 아래 한 줄. 이름은 **홈 화면과 같은 표시 이름**이다(같은 앱인지 묻게 만들지 않는다).
    package static func versionLine(version: String, build: Int) -> String {
        "\(CheckMobileIdentifiers.appDisplayName) iOS \(version) (\(build))"
    }
}

/// 설정 화면의 알림 권한 머리 줄(권한 값은 푸시 코디네이터 `authorization` — 나 탭이 따로 읽지 않는다).
extension PushAuthorizationStatus {
    package var meTitle: String {
        switch self {
        case .unknown: return "알림 권한 확인 중…"
        case .notDetermined: return "알림 허용을 아직 정하지 않았어요"
        case .denied: return "알림이 꺼져 있어요"
        case .authorized: return "알림이 켜져 있어요"
        case .provisional: return "알림이 조용히 와요"
        case .ephemeral: return "알림이 켜져 있어요"
        }
    }

    package var meDetail: String? {
        switch self {
        // 설정 앱에 뜨는 줄은 **표시 이름**이다 — 이 문장이 옛 이름을 가리키면 사람이 못 찾는다.
        case .denied: return "설정 앱 › \(CheckMobileIdentifiers.appDisplayName) › 알림에서 켤 수 있어요."
        case .notDetermined: return "허용하면 아래 종류별로 고를 수 있어요."
        case .provisional: return "알림 센터에만 조용히 쌓여요. 설정 앱에서 배너로 바꿀 수 있어요."
        case .unknown, .authorized, .ephemeral: return nil
        }
    }
}
