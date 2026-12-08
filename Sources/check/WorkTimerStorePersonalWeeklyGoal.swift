import Foundation
import CheckCore

// MARK: - 내 주간 목표 시간(그룹과 따로 · A48 12-08 · 맥 0.4.6)
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/A48-personal-weekly-goal-contract.md` 7절 · 안드로이드 판 14
// `android-v14-a48-done.md` 1~3절. 판정 · 글은 공용 `WeeklyGoalRules` · `WeeklyGoalText`(CheckCore — 아이폰과 같은 표)다.
//
// ── 한 줄 ──
// 서버 스위치가 꺼져 있는 동안(출시 빌드) 팝오버 고리 · 설정 창은 **지금과 한 점도 다르지 않다**(내 목표를 정해 둔 계정이어도).
// 켜지면 설정 › 근무에 '주간 목표 › 내 주간 목표 · 주 N시간 ›' → 고르고 [저장] · [내 목표 없애기]. 팝오버 고리는 내 목표가 있으면 그것,
// 없으면 지금처럼 고른 그룹 목표, 그것도 없으면 고리 없음. 디버그 빌드만 꺼져 있어도 '켠 뒤 미리 보기'.
//
// ── 부르는 때(맥) ──
// · 팝오버를 열 때 — 1분에 한 번 넘지 않게, 고른 그룹이 바뀌었으면 바로(`refreshPersonalWeeklyGoalIfStale`).
// · 그룹을 고를 때 · `team` 신호 뒤 · 설정 근무 칸을 열 때(못 받았을 때만) · 저장 뒤 한 번.
// · legacy(켜는 날 전 서버 모드)는 0번. 60초 틱 · 30초 폴링마다는 안 부른다(서버 셈 함수가 하루씩 일곱 번 돈다).
//
// ── 맥에서 다른 곳 ──
// · 고리는 팝오버 머리 카드의 주간 진행 줄 하나다(그룹 화면의 그룹원 막대 · 1인당 평균 · 달성 축하 · 내 기록은 그룹 목표 그대로 — 계약 7절).
// · 내 목표가 고리일 때: 연필 자리에 '내 목표' 표(말풍선 "내 목표 · 주 N시간") — 연필은 숨긴다(내 목표는 설정에서).
// · 고리 없음: 그룹 없는 사람의 지금 줄('이번 주 N시간' + 연속 칩)과 같은 줄.

extension WorkTimerStore {
    static let personalWeeklyGoalThrottleSeconds: TimeInterval = 60

    // MARK: 파생값

    /// 팝오버 고리 목표(세 기기 같은 표). 못 받음 · 꺼짐(출시) → `.current`(지금 규칙 그대로).
    var personalWeeklyGoalRing: WeeklyGoalRing {
        let groupGoalHours: Int? = (currentTeamID != nil && !showsPersonalHome) ? teamGoalSeconds / 3600 : nil
        return WeeklyGoalRules.ringGoal(personalWeeklyGoal, preview: weeklyGoalPreview, groupGoalHours: groupGoalHours)
    }

    /// 설정 근무 칸에 '주간 목표' 절을 세우나 — 받았고 · 함수가 있고 · 켜짐(또는 디버그 미리 보기).
    var weeklyGoalSettingsRowShown: Bool {
        session != nil && WeeklyGoalRules.settingsRowShown(personalWeeklyGoal, missing: personalWeeklyGoalMissing, preview: weeklyGoalPreview)
    }

    /// 하위 화면 맨 위 미리 보기 안내(디버그 · 꺼짐일 때만).
    var weeklyGoalPreviewNoticeShown: Bool {
        WeeklyGoalRules.previewNoticeShown(personalWeeklyGoal, preview: weeklyGoalPreview)
    }

    var canSavePersonalWeeklyGoal: Bool {
        session != nil && WeeklyGoalRules.canSave(personalWeeklyGoalDraft, goal: personalWeeklyGoal, saving: personalWeeklyGoalSaving)
    }

    var canClearPersonalWeeklyGoal: Bool {
        session != nil && !personalWeeklyGoalSaving && personalWeeklyGoal?.goalHours != nil
    }

    // MARK: 받기

    /// 팝오버 열기 · 그룹 고르기. 1분 안이고 같은 그룹이면 묻지 않는다.
    func refreshPersonalWeeklyGoalIfStale() {
        guard session != nil, isGroupMode else { return }
        let sameTeam = personalWeeklyGoalReadTeamID == currentTeamID
        guard !sameTeam || clock().timeIntervalSince(personalWeeklyGoalReadAt) >= Self.personalWeeklyGoalThrottleSeconds else { return }
        loadPersonalWeeklyGoal()
    }

    func loadPersonalWeeklyGoal() {
        guard session != nil, isGroupMode else { return }
        Task { @MainActor in await performLoadPersonalWeeklyGoal() }
    }

    func performLoadPersonalWeeklyGoal() async {
        guard session != nil, isGroupMode else { return }
        let generation = sessionGeneration
        personalWeeklyGoalSerial += 1
        let serial = personalWeeklyGoalSerial
        let teamID = currentTeamID
        personalWeeklyGoalReadAt = clock()
        personalWeeklyGoalReadTeamID = teamID
        do {
            let fetch = try await withSessionRetry { activeSession in
                try await service.fetchMyWeeklyGoal(accessToken: activeSession.accessToken, teamID: teamID)
            }
            guard generation == sessionGeneration, serial == personalWeeklyGoalSerial else { return }
            // unauthorized · 모르는 답은 받아 둔 값을 둔다(처음이면 지금 규칙).
            if case let .loaded(goal) = fetch {
                if personalWeeklyGoal != goal { personalWeeklyGoal = goal }
                if personalWeeklyGoalMissing { personalWeeklyGoalMissing = false }
            }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration, serial == personalWeeklyGoalSerial else { return }
            // 되돌린 서버 → 줄을 숨기고 고리는 지금 규칙. 그 밖 실패는 받아 둔 값을 둔다(바로 다시 묻지 않는다 — 1분 박자).
            if ServerCapability.isMissingFunction(error) { markPersonalWeeklyGoalMissing() }
        }
    }

    private func markPersonalWeeklyGoalMissing() {
        if !personalWeeklyGoalMissing { personalWeeklyGoalMissing = true }
        if personalWeeklyGoal != nil { personalWeeklyGoal = nil }
        closeWeeklyGoalSettings()
    }

    // MARK: 화면

    /// 근무 › 내 주간 목표를 연다. 고르개는 내 목표 → 고리의 그룹 목표 → 40.
    func openWeeklyGoalSettings() {
        guard session != nil else { return }
        if settingsPane != .work { settingsPane = .work }
        personalWeeklyGoalDraft = WeeklyGoalRules.suggestedHours(personalWeeklyGoal)
        personalWeeklyGoalNotice = nil
        personalWeeklyGoalNoticeIsError = false
        showsWeeklyGoalInSettings = true
        if personalWeeklyGoal == nil { loadPersonalWeeklyGoal() }
    }

    func closeWeeklyGoalSettings() {
        if showsWeeklyGoalInSettings { showsWeeklyGoalInSettings = false }
        if personalWeeklyGoalNotice != nil { personalWeeklyGoalNotice = nil }
    }

    /// [−] · [+](1~168 안으로).
    func stepPersonalWeeklyGoalDraft(by delta: Int) {
        let next = WeeklyGoalRules.clamped(personalWeeklyGoalDraft + delta)
        if personalWeeklyGoalDraft != next { personalWeeklyGoalDraft = next }
    }

    // MARK: 저장 · 비우기

    func savePersonalWeeklyGoal() {
        guard canSavePersonalWeeklyGoal else { return }
        let hours = personalWeeklyGoalDraft
        Task { @MainActor in await performSetPersonalWeeklyGoal(hours: hours) }
    }

    func clearPersonalWeeklyGoal() {
        guard canClearPersonalWeeklyGoal else { return }
        Task { @MainActor in await performSetPersonalWeeklyGoal(hours: nil) }
    }

    /// `my_weekly_goal_set` — `p_hours` 키는 늘 싣는다(비우기도 JSON null). 범위 밖은 보내지 않고 안내.
    func performSetPersonalWeeklyGoal(hours: Int?) async {
        guard session != nil, !personalWeeklyGoalSaving else { return }
        if let hours, !WeeklyGoalWire.hoursRange.contains(hours) {
            showPersonalWeeklyGoalNotice(WeeklyGoalText.invalid, isError: true)
            return
        }
        let generation = sessionGeneration
        personalWeeklyGoalSaving = true
        personalWeeklyGoalNotice = nil
        // 저장 전에 떠난 읽기가 늦게 와도 저장한 값을 덮지 않게.
        personalWeeklyGoalSerial += 1
        defer { if generation == sessionGeneration, personalWeeklyGoalSaving { personalWeeklyGoalSaving = false } }
        do {
            let outcome = try await withSessionRetry { activeSession in
                try await service.setMyWeeklyGoal(accessToken: activeSession.accessToken, hours: hours)
            }
            guard generation == sessionGeneration else { return }
            switch outcome {
            case let .saved(savedHours):
                applySavedPersonalWeeklyGoal(savedHours)
                showPersonalWeeklyGoalNotice(savedHours == nil ? WeeklyGoalText.cleared : WeeklyGoalText.saved, isError: false)
                personalWeeklyGoalDraft = WeeklyGoalRules.suggestedHours(personalWeeklyGoal)
                personalWeeklyGoalSaving = false
                loadPersonalWeeklyGoal()
            case .invalid:
                showPersonalWeeklyGoalNotice(WeeklyGoalText.invalid, isError: true)
            case .unusable:
                showPersonalWeeklyGoalNotice(WeeklyGoalText.failed, isError: true)
            }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            if ServerCapability.isMissingFunction(error) {
                markPersonalWeeklyGoalMissing()
            } else {
                showPersonalWeeklyGoalNotice(WeeklyGoalText.failed, isError: true)
            }
        }
    }

    /// 저장 `ok` — 다시 읽기 전에 그 값으로 바로 그린다(고리의 내 목표 갈래 포함).
    private func applySavedPersonalWeeklyGoal(_ hours: Int?) {
        guard var goal = personalWeeklyGoal else { return }
        goal.goalHours = hours
        goal.goalUpdatedAt = clock()
        if let hours {
            let mine = WeeklyGoalChoice(source: .personal, hours: hours)
            if goal.enabled { goal.effective = mine }
            goal.effectiveWhenOn = mine
        } else {
            // 비웠으면 내 목표 갈래만 접는다(그룹 목표 · 없음은 다시 읽기가 알려 준다).
            if goal.effective.source == .personal { goal.effective = .none }
            if goal.effectiveWhenOn.source == .personal { goal.effectiveWhenOn = .none }
        }
        if personalWeeklyGoal != goal { personalWeeklyGoal = goal }
    }

    private func showPersonalWeeklyGoalNotice(_ text: String, isError: Bool) {
        personalWeeklyGoalNotice = text
        personalWeeklyGoalNoticeIsError = isError
    }

    // MARK: 비우기

    /// 로그아웃 · legacy 로 돌아감.
    func resetPersonalWeeklyGoalState() {
        personalWeeklyGoal = nil
        personalWeeklyGoalMissing = false
        showsWeeklyGoalInSettings = false
        personalWeeklyGoalSaving = false
        personalWeeklyGoalNotice = nil
        personalWeeklyGoalNoticeIsError = false
        personalWeeklyGoalSerial += 1
        personalWeeklyGoalReadAt = .distantPast
        personalWeeklyGoalReadTeamID = nil
    }
}
