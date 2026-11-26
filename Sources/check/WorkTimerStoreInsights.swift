import Foundation
import CheckCore

// 개인 기록(히트맵·주간 회고·12주 잔디) + 토큰 순위 월 이동의 스토어 계층.
// 데이터 출처는 서버 work_sessions 의 내 완료 세션뿐이고(타인 데이터 미조회), 요일/주 계산은 전부
// CheckWorkInsights 의 순수 함수가 담당한다(스토어는 로딩·상태 반영만).
@MainActor
extension WorkTimerStore {
    /// 개인 기록 조회 창의 폭(주). 12주 잔디(이번 주 + 지난 12주 = 13주)가 가장 넓은 소비자다. 히트맵·회고는
    /// 같은 응답에서 지난주(+그 전주 비교선) 창을 스스로 잘라 쓰므로, 창을 넓혀도 그 둘의 값은 변하지 않는다.
    /// 히트맵이 최근 8주 합산이던 시절엔 8주치를 받아 왔고, 지난주만 보게 되며 2주로 줄였다가 잔디로 다시 넓혔다.
    static let insightsWeeks = WorkDailyGrid.defaultWeeks
    /// 이 주의 회고 배너를 이미 보여줬는지 기록하는 UserDefaults 키의 앞자리(계정별 접미사가 붙는다).
    static let retroBannerShownWeekKey = "check.retro.shownForWeek"
    /// 이 맥의 기기 식별자 UserDefaults 키(토큰 원장 분리용).
    static let deviceIDKey = "check.deviceID"

    /// 개인 기록 조회 창의 시작(KST) = min(회고 비교선인 **그 전주 월요일 00:00**, 잔디의 **12주 전 월요일 00:00**).
    /// 세 계산이 한 번의 조회를 나눠 쓴다 — 어느 한쪽 계산기에서만 얻으면 조회가 다른 소비자의 창보다 짧아져
    /// 그쪽 값이 조용히 0 으로 굳는다(예: 잔디의 앞 10주가 통째로 회색). 그래서 둘 다 물어 더 이른 쪽을 쓴다.
    /// 주별 근무 리듬(2026-11-06)이 넘겨볼 수 있는 가장 이른 날 = 서비스 첫 주 월요일(2026-06-29 00:00 KST).
    /// 세션 조회만 이 날까지 넓힌다(토큰 일별 조회는 잔디 창 그대로). 한 사람 완료 세션이 많아야 수백 건(11-06 실측 최대 572)이라
    /// 응답 상한(5000, 최신부터)에 닿지 않는다 — 닿는 날이 오면 가장 오래된 주부터 빈다(최근 주 · 회고 · 잔디는 그대로).
    static let rhythmHistoryStart = Date(timeIntervalSince1970: 1_782_658_800)

    /// 보고 있는 주를 바꾼다(◀ = +1, ▶ = −1). 범위 밖은 끝에 붙인다.
    func setRhythmWeekOffset(_ offset: Int) {
        let clamped = min(max(0, offset), rhythmWeeks.maxOffset)
        if rhythmWeekOffset != clamped { rhythmWeekOffset = clamped }
    }

    static func insightsWindowStart(now: Date = Date()) -> Date {
        let fallback = TeamWeeklyGoal.koreanWeekStart(for: now)
        let retroStart = WorkInsightsWeekWindow.lastWeek(now: now)?.previousStart ?? fallback
        let gridStart = WorkDailyGrid.windowStart(now: now, weeks: insightsWeeks) ?? fallback
        return min(retroStart, gridStart)
    }

    /// 이 맥의 기기 식별자를 읽고, 없으면 한 번 만들어 저장한다(결함1 — 맥별 토큰 원장 분리 키).
    /// init 에서만 부르며, 이후 재실행에도 같은 값이 유지돼 같은 기기의 행이 계속 갱신된다.
    ///
    /// **새로 만든 ID 는 저장이 확인됐을 때만 돌려준다. 확인 못 하면 nil = 신원 없음이다.**
    /// 2026-09-22 사고: CFPrefs 가 죽은 맥에서 읽기가 nil 을 주자 이 함수가 새 UUID 를 만들었고,
    /// `defaults.set` 도 조용히 실패해(앱 로그 `Couldn't write values for keys ("check.deviceID") …
    /// Path not accessible`) 실행마다 새 ID 가 났다. 그 유령 ID 로 토큰 사용량이 올라가
    /// `token_usage_board` 의 기기 합산(group by user_id)이 128.9억을 258억으로 두 배 부풀렸다.
    /// 유령 기기 행 하나가 순위표를 두 배로 만드는 데 비해, 그 실행에서 집계를 한 번 거르는 비용은 싸다.
    ///
    /// 확인은 두 단계다. 되읽기만으로는 부족하다 — CFPrefs 는 디스크 쓰기가 실패해도 방금 `set` 한 값을
    /// 메모리 캐시에서 그대로 돌려줄 수 있어, 그 경우 되읽기는 "성공"으로 보인다. 그래서 디스크까지
    /// 내려갔는지를 `synchronize()` 로 먼저 묻고(쓰기 실패 시 false), 그 다음 되읽어 값까지 대조한다.
    /// 둘 다 통과해야 '다음 실행에도 살아 있는 신원'이다. (되읽기 쪽이 테스트가 못 박는 계약이고,
    /// synchronize 는 사고 당시의 정확한 반환값을 재현하지 못했으므로 보조 신호로만 둔다.)
    /// 한쪽만 통과한 실행은 신원 없이 지나가고, 값이 실제로는 디스크에 닿았다면 다음 실행이 그것을 읽어
    /// 스스로 낫는다 — 영구 손실이 아니라 그 실행 한 번의 집계 유예다.
    ///
    /// **저장소를 이중화하지 않는다**(Application Support 사본 등). 이 사고는 "저장소가 하나뿐이라
    /// 잃었다"가 아니라 "쓰기 실패를 성공으로 읽었다"이고, 이중화는 "두 값이 다를 때 무엇을 믿는가"라는
    /// 새 분기를 만든다.
    static func resolveDeviceID(defaults: UserDefaults) -> String? {
        if let stored = defaults.string(forKey: deviceIDKey), !stored.isEmpty {
            return stored
        }
        let generated = UUID().uuidString
        defaults.set(generated, forKey: deviceIDKey)
        guard defaults.synchronize(), defaults.string(forKey: deviceIDKey) == generated else {
            // 저장이 확인되지 않았다 = 이 UUID 는 이번 실행에서만 존재하는 유령이다. 쓰지 않는다.
            return nil
        }
        return generated
    }

    /// 개인 기록 패널 로드 래퍼(Task 발사). 패널을 여는 순간·팝오버 재오픈에서 호출한다.
    func loadInsights() {
        Task { @MainActor in await performLoadInsights() }
    }

    /// 내 최근 완료 세션을 받아 히트맵/회고/12주 잔디를 계산해 반영한다. 같은 창의 내 일별 토큰 행도 함께 받아 토큰 잔디를 만든다
    /// (독립 실패 — 토큰 조회가 죽어도 근무 쪽은 그대로).
    /// 표준 로딩 관례: session 가드 → sessionGeneration 캡처 → withSessionRetry → 응답 반영 시 generation 재확인
    /// → 등호 가드 대입 → 취소 에러 조용히. 실패해도 문구를 흔들지 않는다(다음 재오픈에서 재시도).
    func performLoadInsights() async {
        guard session != nil else { return }
        let generation = sessionGeneration
        let since = Self.insightsWindowStart()
        // 주 경계를 넘긴 뒤의 재계산이라면, 손에 든 heatmap/retro 는 '지난주'가 아니라 지지난주 집계다 — 먼저 버린다.
        discardInsightsIfWeekRolledOver()
        // 재시도가 시작되면 직전 실패 표시를 내린다 — 패널이 다시 "불러오는 중…"으로 돌아가야
        // 사용자가 [다시 시도]를 눌렀다는 사실이 화면에 보인다.
        if insightsFailed { insightsFailed = false }
        do {
            let rows = try await withSessionRetry { activeSession in
                try await service.fetchMySessions(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID,
                    // 주별 근무 리듬이 첫 주까지 넘겨보므로 세션만 서비스 첫 주부터 받는다(토큰 일별은 아래에서 since 그대로).
                    since: min(since, Self.rhythmHistoryStart)
                )
            }
            guard generation == sessionGeneration else { return }
            // 토큰 잔디(v0.2.41)의 서버 몫 — 같은 창의 내 일별 행. **독립 실패**다: 못 받아도(표 미배포·네트워크) 아래 근무 잔디·회고·
            // 히트맵은 그대로 계산·표시된다. 수집 거부자는 서버에 행이 없고(purge) 섹션도 숨기므로 조회 자체를 건너뛴다.
            var tokenRows: [TokenUsageDailyRow]?
            let collectsTokens = tokenUsageCollect
            if collectsTokens {
                do {
                    tokenRows = try await withSessionRetry { activeSession in
                        try await service.fetchMyTokenDaily(
                            accessToken: activeSession.accessToken,
                            userID: activeSession.userID,
                            since: TokenDailyGrid.dayString(since)
                        )
                    }
                } catch {
                    if case .cancelled = classifyAuthError(error) { return }
                    tokenRows = nil
                }
                guard generation == sessionGeneration else { return }
            }
            let now = Date()
            // 토큰 잔디의 로컬 몫(이 맥의 일별 맵 + 계정 버킷)과, 서버 조회가 실패했을 때 물려줄 직전 잔디.
            let localTokenUsage = tokenUsage.currentMonthUsage
            let accountSnapshot = codexAccount.snapshot
            let previousTokenGrid = tokenDailyGrid
            // 공유 Codex 계정 사용자의 **계정 버킷**을 내 몫으로 줄이는 비율(v0.3.36). 메인액터에서 미리 계산해
            // 아래 detached 로 값만 캡처한다(스토어를 그 안에서 읽지 않는다).
            //
            // 왜 잔디도 같이 고치나: 팝오버 총합만 고치면 **같은 화면에서** 잔디가 계정 전체 사용량을 그린다 —
            // 공유 사용자의 '내 잔디'가 사실 '계정의 잔디'였다. 비공유 사용자는 비율이 정확히 1.0 이라 산술 무변화다.
            //
            // 근사임을 밝혀 둔다: 잔디 창은 13주(≈3개월)인데 이 비율은 **이번 달** 보드 행에서 나온다. 공유 관계는
            // 상시적이라 지난 달에도 대체로 같은 비율이라고 보고, 지난 달 보드를 두 번 더 부르지 않는다(무료 플랜).
            let tokenShareRatio = TokenRowDisplayRule.accountShareRatio(
                server: myTokenRow, account: accountSnapshot, currentMonth: TokenUsageMonthKey.current()
            )
            // 계산은 메인액터 밖에서 한다. 히트맵·회고는 세션마다 타임스탬프를 파싱하고 시간/일 경계로 쪼개는
            // 순수 CPU 작업이라, 세션이 많은 계정(자리 비움 자동 마감이 잦으면 수백~수천 건)에서는
            // 메인액터에 올려 두면 응답이 도착하는 순간 UI 가 통째로 멈춘다 — 서버 limit 상한인 2000행에서
            // 350ms(60Hz 기준 21프레임) 이상 점유했다. 결과만 받아 대입하므로 메인액터 점유는 상수 시간이다.
            let goalSeconds = insightsGoalSeconds
            // 진행 중인 내 세션은 서버 조회(ended_at not null)에 안 잡히므로 여기서 얹어 준다 — 주말을 넘겨
            // 아직 끝나지 않은 근무(일요일 밤 시작)의 지난주 몫이 통째로 빠지지 않게. 이 값을 넘겨도 이중
            // 계상은 없다 — 그 세션이 끝나 완료 행이 되면 startedAt 은 이미 nil 이다.
            let ongoingStart = startedAt
            let (computed, tokenGrid) = await Task.detached(priority: .userInitiated) {
                let insights = WorkInsightsComputation.build(rows: rows, now: now, goalSeconds: goalSeconds, ongoingStart: ongoingStart)
                // 토큰 잔디: 날짜별 max(서버 기기 합, 로컬). 서버 조회가 **실패**했으면 로컬 몫으로 새로 지은 잔디에 직전 잔디를
                // 칸별 max 로 얹는다(overlaying) — 직전 잔디를 통째로 물려주면 그 사이 자란 오늘 칸의 로컬 값이 반영되지 않아
                // 잔디가 얼어붙고, 로컬만 쓰면 지난 달·다른 기기 몫(서버만 아는 값)이 사라진다. 직전 잔디가 없거나 창이 다르면
                // (주가 바뀌면 discardInsightsIfWeekRolledOver 가 먼저 비운다) 로컬 몫만으로 선다.
                let tokenGrid: TokenDailyGrid
                if !collectsTokens {
                    tokenGrid = .empty
                } else {
                    let local = TokenDailyMerge.localTotals(usage: localTokenUsage, account: accountSnapshot, accountShareRatio: tokenShareRatio)
                    if let tokenRows {
                        tokenGrid = TokenDailyGrid.build(daily: TokenDailyMerge.merged(server: TokenDailyMerge.serverTotals(tokenRows, accountShareRatio: tokenShareRatio), local: local), now: now)
                    } else {
                        tokenGrid = TokenDailyGrid.build(daily: local, now: now).overlaying(previousTokenGrid)
                    }
                }
                return (insights, tokenGrid)
            }.value
            // 계산 동안 로그아웃/재로그인이 끼어들 수 있다 — 대입 직전에 세대를 한 번 더 확인한다.
            guard generation == sessionGeneration else { return }
            if heatmap != computed.heatmap { heatmap = computed.heatmap }
            if retro != computed.retro { retro = computed.retro }
            if dailyGrid != computed.dailyGrid { dailyGrid = computed.dailyGrid }
            if rhythmWeeks != computed.rhythmWeeks { rhythmWeeks = computed.rhythmWeeks }
            if rhythmWeekOffset > rhythmWeeks.maxOffset { rhythmWeekOffset = rhythmWeeks.maxOffset }
            if tokenDailyGrid != tokenGrid { tokenDailyGrid = tokenGrid }
            if !insightsLoaded { insightsLoaded = true }
            if insightsFailed { insightsFailed = false }
            // 이 결과가 어느 주 기준인지 남긴다 — 앱을 켜 둔 채 주가 바뀌면 팝오버 오픈 훅이 재계산을 건다.
            insightsWeekKey = RetroWeekKey.current(now)
            evaluateRetroBanner()
        } catch {
            // 취소(팝오버 빨리 닫기 등)는 실패가 아니다 — 표시를 흔들지 않고 조용히 빠져나간다.
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            // 그 외 실패는 반드시 표시로 남긴다. 예전엔 아무 상태도 세우지 않아 패널이 "불러오는 중…"에
            // 영원히 멈춰(진행중과 실패가 같은 문구) 사용자가 재시도할 방법도, 판단할 근거도 없었다.
            // 토큰 보드가 이미 쓰는 대칭(진행중 vs 로드완료 vs 실패)을 개인 기록에도 맞춘다.
            if !insightsFailed { insightsFailed = true }
        }
    }

    /// 주가 바뀐 뒤 남아 있는 '이전 주 기준' 계산 결과를 버린다(재계산 시작 시 1회).
    /// WeeklyRetro 는 계산 시점의 now 로 대상 주를 확정하므로, 앱을 켜 둔 채 주말을 넘기면 store.retro 는
    /// 지지난주 집계가 된다. 예전엔 재계산이 실패해도(월요일 아침 Wi-Fi 미연결 등) 그 값을 그대로 뒀는데,
    /// 뷰는 (로드 완료 + 누적>0) 이면 실패 표시도 [다시 시도]도 없이 본문을 그리고(InsightsEmptyMessage.text),
    /// 회고 카드에는 대상 주 날짜가 어디에도 없어 2주 전 합계가 "지난주 8시간 40분"으로 **지난주인 척** 보였다.
    /// 그래서 낡은 값은 조회를 시작하는 순간 버린다 — 성공하면 새 주 기준으로 다시 채워지고, 실패하면
    /// 0건 상태와 같은 경로("기록을 불러오지 못했어요" + [다시 시도])로 떨어진다.
    func discardInsightsIfWeekRolledOver(now: Date = Date()) {
        guard let key = insightsWeekKey, key != RetroWeekKey.current(now) else { return }
        insightsWeekKey = nil
        // 이 스냅샷은 더 이상 '로드된 결과'가 아니다 — 실패 시 뷰가 로딩/실패 문구 쪽으로 갈라지게 한다.
        if insightsLoaded { insightsLoaded = false }
        if heatmap != .empty { heatmap = .empty }
        if retro != nil { retro = nil }
        // 잔디도 계산 시점의 '오늘'에 고정된 값이다(마지막 열 = 그때의 이번 주). 남겨 두면 새 주의 첫 화면에
        // 지난주가 마지막 열인 채로 그려지고, 재계산이 실패하면 그 상태가 '오늘'인 척 굳는다.
        if dailyGrid != .empty { dailyGrid = .empty }
        // 주별 리듬도 계산 시점의 '이번 주'가 마지막 원소다 — 새 주에 지난주를 '이번 주'로 그리지 않게 버린다.
        if rhythmWeeks != .empty { rhythmWeeks = .empty }
        if rhythmWeekOffset != 0 { rhythmWeekOffset = 0 }
        // 토큰 잔디도 같은 이유로 버린다(마지막 열 = 계산 시점의 이번 주). 서버 조회가 실패했을 때 직전 잔디를 물려주는 규칙이
        // 여기 걸려, 새 주에 지난주 기준 잔디를 '오늘'인 척 남기지 못한다.
        if tokenDailyGrid != .empty { tokenDailyGrid = .empty }
        // 배너도 내린다 — [보기]를 눌러도 지금 보여 줄 회고가 없다. 이번 주 키는 소비하지 않으므로
        // 재계산이 성공하면 evaluateRetroBanner 가 새 회고로 다시 판정한다.
        if showsRetroBanner { showsRetroBanner = false }
    }

    /// 팀 목표가 뒤늦게 확정/변경됐을 때 이미 계산해 둔 회고의 목표선을 따라가게 한다.
    /// teamGoalSeconds 는 UserDefaults 에 남지 않아 기본값(TeamWeeklyGoal.defaultGoalSeconds)으로 시작하고
    /// 멤버십 응답에서야 서버값이 되는데, 팝오버 오픈 훅은 그보다 먼저 loadInsights 를 발사한다 — 그렇게 굳은
    /// retro 는 insightsWeekKey 때문에 그 주 내내 재계산되지 않아 '목표 달성'이 '몇 시간 부족'으로 뒤집혔다(회귀 지점).
    /// 목표에 의존하는 값은 goalSeconds/metGoal 뿐이라 세션 재조회 없이 사본으로 갈아 끼운다.
    func reconcileInsightsGoal() {
        let goal = insightsGoalSeconds
        guard let current = retro, current.goalSeconds != goal else { return }
        retro = current.withGoal(goal)
    }

    /// 회고(내 기록)의 목표선. 그룹 개편 개인(그룹 없음 — PR-04 '그룹 없는 개인은 목표 진행 고리가 없음')은 0 = 목표 없음:
    /// '목표 달성' · 목표 대비 % · 진행 바를 그리지 않는다(헤더도 목표 줄 대신 '이번 주' 누적만 — `HeaderGoalSection`).
    /// 팀 칸 기본값(60시간)이 개인 회고에 새어 드는 것을 막는다(검토 ui#10). legacy · 그룹은 지금처럼 팀 목표.
    var insightsGoalSeconds: Int { showsPersonalHome ? 0 : teamGoalSeconds }

    /// 이 계정의 '이번 주 회고 배너 봤음' 키. 회고는 명백히 계정별 상태인데 전역 키 하나를 쓰던 시절엔,
    /// 같은 맥에서 A 로 배너를 소비하고 로그아웃한 뒤 같은 주에 B 로 로그인하면 B 가 그 주 내내 회고 배너를
    /// 한 번도 못 받았다(로그아웃은 이 키를 지우지 않는다 — 지워 버리면 반대로 A 가 같은 주에 또 받는다).
    /// 세션이 없을 때는(로그인 전) 예전 전역 키를 그대로 쓴다 — 그 상태에선 배너를 띄울 회고 자체가 없다.
    var retroBannerShownWeekKeyForCurrentUser: String {
        guard let userID = session?.userID, !userID.isEmpty else { return Self.retroBannerShownWeekKey }
        return "\(Self.retroBannerShownWeekKey).\(userID)"
    }

    /// 팝오버 열림 시 회고 배너 노출 여부를 판정한다(주당 1회, 지난주 근무가 있을 때만).
    /// 보여줄 회고가 없거나 이번 주 키를 이미 소비했으면 배너를 내린다.
    /// 개인 기록 패널을 이미 보고 있으면 배너를 띄우지 않는다 — 회고 카드가 그 패널 안에 상시 있어 중복이고,
    /// 배너가 겹치면 팝오버 높이만 밀어 올린다(이번 주 키는 소비 처리해 다시 뜨지 않게 한다).
    func evaluateRetroBanner() {
        guard !isInsightsPanelVisible else {
            // 회고가 실제로 있을 때만 '봤음'으로 소비한다(빈 패널을 열어 둔 것만으로 이번 주 안내를 잃지 않게).
            if retro != nil {
                markRetroBannerSeen()
            } else if showsRetroBanner {
                showsRetroBanner = false
            }
            return
        }
        guard retro != nil else {
            if showsRetroBanner { showsRetroBanner = false }
            return
        }
        guard defaults.string(forKey: retroBannerShownWeekKeyForCurrentUser) != RetroWeekKey.current() else {
            // 이번 주 몫은 이미 소비됐다. 다만 지금 팝오버에 떠 있는 배너가 바로 그 노출이라면(같은 세션에서
            // markRetroBannerDisplayed 가 기록한 직후) 도중에 걷어내지 않는다 — 팝오버가 닫힐 때 내려간다.
            if showsRetroBanner, isMenuPresented { return }
            if showsRetroBanner { showsRetroBanner = false }
            return
        }
        if !showsRetroBanner { showsRetroBanner = true }
    }

    /// 회고 배너가 팝오버에 **실제로 그려진** 순간 이번 주 몫을 소비한다(뷰의 onAppear 가 부른다).
    /// 예전엔 어디에서도 소비하지 않아, 사용자가 [보기]나 X 를 누르지 않으면 팝오버를 열 때마다(setMenuPresented →
    /// evaluateRetroBanner) 같은 배너가 다시 떴다 — '주당 1회' 계약 위반이자, '배너는 한 번에 하나' 규칙 때문에
    /// 회고가 상주하는 동안 새 버전 안내 배너(앱 안에서 업데이트로 가는 유일한 경로)가 그 주 내내 막혔다.
    /// 판정(evaluateRetroBanner)이 아니라 **표시** 시점에 소비하는 이유는, 더 급한 배너가 그 자리를 이겨
    /// 회고가 화면에 뜨지도 못한 팝오버에서 이번 주 안내를 잃지 않게 하기 위해서다(밀린 배너는 다음에 뜬다).
    func markRetroBannerDisplayed() {
        guard showsRetroBanner else { return }
        defaults.set(RetroWeekKey.current(), forKey: retroBannerShownWeekKeyForCurrentUser)
    }

    /// 회고 배너를 이번 주에 본 것으로 기록하고 감춘다(배너 닫기/개인 기록 패널 진입 공통 경로).
    func markRetroBannerSeen() {
        defaults.set(RetroWeekKey.current(), forKey: retroBannerShownWeekKeyForCurrentUser)
        if showsRetroBanner { showsRetroBanner = false }
    }

    /// 토큰 순위판 월 이동(-1=과거, +1=미래). 이동 후 그 달 보드를 다시 로드한다.
    /// 현재 월보다 미래로는 못 가므로(네비게이터가 클램프) 값이 그대로면 아무 요청도 발사하지 않는다.
    func stepTokenBoardMonth(by delta: Int) {
        let next = TokenBoardMonthNavigator.step(tokenBoardMonth, by: delta)
        guard next != tokenBoardMonth else { return }
        tokenBoardMonth = next
        // 이전 달 행이 잠깐 남아 '이번 달인 척' 보이지 않도록 비우고 로드 전 상태로 되돌린다.
        tokenBoard = []
        tokenBoardLoaded = false
        // 응답이 오기 전 빈 목록 자리에 동기화 문구("동기화됨")가 아니라 "불러오는 중…"이 뜨게 한다.
        // (loadTokenBoard 가 Task 를 발사하므로 여기서 먼저 세워야 첫 프레임부터 올바른 문구가 보인다.)
        tokenBoardLoading = true
        // 직전 달에서 실패한 표시도 함께 내린다 — 새 달 조회의 첫 프레임에 남의 실패 문구를 물려주지 않는다.
        if tokenBoardFailed { tokenBoardFailed = false }
        loadTokenBoard()
    }
}
