import CheckCore
import Foundation

// 〔1.0.25 · A48 · #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I(스위치 꺼짐)〕 내 주간 목표 한 벌 — '지금' 탭 고리와 설정 줄이 함께 쓴다.
// 정본: 안드로이드 판 14 `WeeklyGoalStore.kt`(1799357f · 0a901637 — `.claude/feature-survey-1206/android/android-v14-a48-done.md` 1~3절),
// 계약 `server/A48-personal-weekly-goal-contract.md` 7절. 와이어 · 판정 · 글은 공용(`WeeklyGoalWire` · `WeeklyGoalRules` · `WeeklyGoalText` — 맥 5688f0a3).
//  - 읽는 때: 처음 group 새로고침 · 앞으로 올 때 · 고른 그룹이 바뀔 때 · 설정을 열 때(아직 못 받았으면) · 저장 뒤 한 번.
//    60초 새로고침 틱 · 당겨서 새로고침마다는 부르지 않는다(서버 셈 함수가 하루씩 일곱 번 돈다).
//  - 받기 전 · 함수 없음(404 · PGRST202 — 되돌린 서버) · 실패면 고리는 **지금 규칙**(`WeeklyGoalRing.current`).
//  - 스위치가 꺼져 있으면 출시 빌드는 설정 줄을 숨기고 고리도 지금 규칙(응답을 쓰지 않는다 — 안드로이드와 같은 표).
//    `preview`(디버그 빌드)만 꺼져 있어도 설정 줄을 보이고 고리를 `effective_when_on` 으로 미리 그린다.

/// 설정 화면 한 줄 알림(저장함 · 비움 · 실패).
package struct WeeklyGoalNotice: Equatable, Sendable {
    package let text: String
    package let isError: Bool
}

@MainActor
@Observable
package final class MobileWeeklyGoalStore {
    @ObservationIgnored private let context: MobileContext

    /// 디버그 빌드 '켠 뒤 미리 보기'(`MobileEnvironment.weeklyGoalPreview`). 출시 빌드 · 시험 기본은 거짓.
    package var preview = false

    /// 받아 둔 응답(못 받음 · 함수 없음이면 nil).
    package private(set) var goal: PersonalWeeklyGoal?
    /// 함수가 없는 서버(되돌림) — 설정 줄 숨김 · 고리는 지금 규칙. 다음 읽기가 성공하면 풀린다.
    package private(set) var isMissing = false
    package private(set) var isSaving = false
    package private(set) var notice: WeeklyGoalNotice?

    /// 저장 성공 뒤(다시 읽기까지 끝난 뒤) — 지금 탭이 위젯 스냅숏을 다시 쓴다.
    @ObservationIgnored package var onChanged: @MainActor () -> Void = {}

    /// 읽기 · 저장의 차례 번호 — 늦게 온 옛 읽기가 새 읽기 · 저장을 덮지 못하게.
    @ObservationIgnored private var loadSerial = 0
    @ObservationIgnored private var loadedTeamID: String?
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var stale = true
    /// 시험이 기다리는 설정 화면 읽기.
    @ObservationIgnored package private(set) var pendingLoad: Task<Void, Never>?

    package init(context: MobileContext) {
        self.context = context
    }

    /// 설정 '내 주간 목표' 줄(절)이 서나.
    package var showsSettingsRow: Bool {
        WeeklyGoalRules.settingsRowShown(goal, missing: isMissing, preview: preview)
    }

    /// 화면 맨 위 미리 보기 안내 한 줄(디버그 · 꺼짐일 때만).
    package var showsPreviewNotice: Bool { WeeklyGoalRules.previewNoticeShown(goal, preview: preview) }

    /// 설정 줄 오른쪽 "주 30시간" / "없음".
    package var rowValue: String { WeeklyGoalText.rowValue(goal?.goalHours) }

    /// 고르개에 처음 놓는 값(내 목표 → 고리의 그룹 목표 → 40). **[저장] 전엔 서버에 쓰지 않는다.**
    package var suggestedHours: Int { WeeklyGoalRules.suggestedHours(goal) }

    package func canSave(_ hours: Int) -> Bool { WeeklyGoalRules.canSave(hours, goal: goal, saving: isSaving) }

    /// 고리 목표(표는 공용 `WeeklyGoalRules.ringGoal`). `groupGoalHours` = 지금 탭이 아는 고른 그룹 목표.
    package func ring(groupGoalHours: Int?) -> WeeklyGoalRing {
        WeeklyGoalRules.ringGoal(goal, preview: preview, groupGoalHours: groupGoalHours)
    }

    /// 다음 새로고침에서 한 번 다시 읽게 한다(앞으로 올 때).
    package func markStale() { stale = true }

    /// 이 새로고침에서 읽어야 하나 — 처음 · 표시가 섰을 때 · 고른 그룹이 바뀌었을 때만.
    package func needsLoad(teamID: String?) -> Bool {
        !hasLoaded || stale || loadedTeamID?.lowercased() != teamID?.lowercased()
    }

    /// 설정 화면이 떴다 — 아직 못 받았으면 한 번(group 모드만). 받아 둔 값이 있으면 부르지 않는다.
    package func settingsDidAppear(teamID: String?) {
        guard context.session.serverMode.isGroup, goal == nil, !isMissing, !isSaving, context.session.isSignedIn else { return }
        pendingLoad = Task { [weak self] in await self?.load(teamID: teamID) }
    }

    /// `my_weekly_goal(p_team_id)` 한 번. 망 실패 · 모르는 답은 받아 둔 값을 둔다(처음이면 지금 규칙) —
    /// 다시 묻는 것은 다음 '읽는 때'(앞으로 올 때 · 그룹을 바꿀 때)이고 60초 새로고침마다 되풀이하지 않는다.
    package func load(teamID: String?) async {
        guard context.session.isSignedIn else { return }
        #if DEBUG
        if demoPinned { return }
        #endif
        let generation = context.generation
        loadSerial &+= 1
        let serial = loadSerial
        stale = false
        hasLoaded = true
        loadedTeamID = teamID
        let service = context.service
        do {
            let fetched = try await context.withMobileSessionRetry { session in
                try await service.fetchMyWeeklyGoal(accessToken: session.accessToken, teamID: teamID)
            }
            guard generation == context.generation, serial == loadSerial else { return }
            switch fetched {
            case .loaded(let next):
                isMissing = false
                goal = next
            case .unusable:
                break
            }
        } catch {
            guard generation == context.generation, serial == loadSerial else { return }
            if MobileDeviceRPC.isMissingFunction(error) {
                isMissing = true
                goal = nil
            }
        }
    }

    /// 내 목표 정하기(1~168) · 비우기(nil). 성공하면 그 값으로 바로 그리고 한 번 다시 읽는다(위젯도 다시 쓴다).
    @discardableResult
    package func save(hours: Int?) async -> Bool {
        guard !isSaving, context.session.isSignedIn else { return false }
        if let hours, !WeeklyGoalWire.hoursRange.contains(hours) {
            notice = WeeklyGoalNotice(text: WeeklyGoalText.invalid, isError: true)
            return false
        }
        let generation = context.generation
        let service = context.service
        isSaving = true
        notice = nil
        let outcome: WeeklyGoalSetOutcome
        do {
            outcome = try await context.withMobileSessionRetry { session in
                try await service.setMyWeeklyGoal(accessToken: session.accessToken, hours: hours)
            }
        } catch {
            guard generation == context.generation else { return false }
            isSaving = false
            if AuthErrorRules.classify(error) == .cancelled { return false }
            if MobileDeviceRPC.isMissingFunction(error) {
                isMissing = true
                goal = nil
                return false
            }
            notice = WeeklyGoalNotice(text: error is URLError ? NowText.networkFailed : WeeklyGoalText.failed, isError: true)
            return false
        }
        guard generation == context.generation else { return false }
        isSaving = false
        switch outcome {
        case .saved(let saved):
            // 앞서 떠난 읽기는 버린다(저장 전 값으로 덮지 않게).
            loadSerial &+= 1
            goal = goal.map { Self.applySaved($0, hours: saved) }
            notice = WeeklyGoalNotice(text: saved == nil ? WeeklyGoalText.cleared : WeeklyGoalText.saved, isError: false)
        case .invalid:
            notice = WeeklyGoalNotice(text: WeeklyGoalText.invalid, isError: true)
            return false
        case .unusable:
            notice = WeeklyGoalNotice(text: WeeklyGoalText.failed, isError: true)
            return false
        }
        await load(teamID: loadedTeamID)
        if generation == context.generation { onChanged() }
        return true
    }

    package func clearNotice() { notice = nil }

    #if DEBUG
    /// 데모 캡처 전용(`-AingCheckDemoWeeklyGoal mine|none`) — 받은 값처럼 놓고 고정한다(이후 읽기가 데모 404 로 지우지 않게 ·
    /// 데모 로그인의 reset 뒤에도 다시 놓는다).
    @ObservationIgnored private var demoPinned = false
    /// 데모 값이 놓였나 — 지금 탭 고리가 데모에서도 새 규칙(그룹 서버 모드)으로 그리게 한다(`NowStore.ringGoal`).
    package var isDemoPinned: Bool { demoPinned }
    @ObservationIgnored private var demoGoal: PersonalWeeklyGoal?
    package func demoApply(_ goal: PersonalWeeklyGoal) {
        demoGoal = goal
        self.goal = goal
        isMissing = false
        hasLoaded = true
        stale = false
        demoPinned = true
    }
    #endif

    /// 로그아웃 · 모드 바뀜(group ↔ legacy) — 받아 둔 값을 비운다.
    package func reset() {
        loadSerial &+= 1
        goal = nil
        isMissing = false
        isSaving = false
        notice = nil
        loadedTeamID = nil
        hasLoaded = false
        stale = true
        pendingLoad = nil
        #if DEBUG
        if let demoGoal { demoApply(demoGoal) }
        #endif
    }

    /// 저장 직후 다시 읽기 전 모습 — 내 목표를 정했으면 켠 뒤 고르기는 내 목표(스위치가 켜졌으면 고리도). 비웠으면 다시 읽기가 맞춘다.
    package nonisolated static func applySaved(_ current: PersonalWeeklyGoal, hours: Int?) -> PersonalWeeklyGoal {
        var next = current
        next.goalHours = hours
        guard let hours else { return next }
        let personal = WeeklyGoalChoice(source: .personal, hours: hours)
        next.effectiveWhenOn = personal
        if current.enabled { next.effective = personal }
        return next
    }
}
