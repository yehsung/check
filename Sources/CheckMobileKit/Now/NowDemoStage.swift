#if DEBUG
import CheckCore
import Foundation

/// 데모 스크린샷용 장면(DEBUG 전용 — Release 에서 컴파일되지 않는다). 데모 라우트 `now` 위에 실행 인자로 한 장면을 더 연다:
///
///     simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute now -AingCheckDemoNow goal|undo|edit|old|working|streak(쉼표로 여러 개)
///
/// - goal: 주간 목표 시트 · undo: 첫 할 일을 지운 뒤 되돌리기 토스트(닫히지 않게 붙잡음) · edit: 둘째 할 일 수정 중 · old: 오래된 항목 펼침
/// - working: 지금 근무 중 절까지 스크롤
/// - streak: 타이머 줄의 연속 근무 칩(`now` 장면엔 미션 픽스처가 없어 값을 넣는다 — 나 탭 장면 `_me` 의 미션 픽스처는 `streak_days` 를 싣는다)
///
/// 무소속 합류 카드(라우트 `now/teamless` — 소속 픽스처가 빈 배열이다):
///
///     simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute now/teamless -AingCheckDemoNow teamjoin|teamcreate
///
/// - teamjoin: 팀 코드를 채우고 미리보기("팀 아잉 데모팀 · 6명 · 주 40시간")까지 · teamcreate: 팀 만들기 칸(이름 · 주간 목표)
///
/// 우리 팀 전체 명단은 라우트 `now/team…` 이 연다(`MobileDemoTeamRosterRoute` — 깃발 없이 라우트만으로).
@MainActor
enum NowDemoStage {
    static let argument = "-AingCheckDemoNow"

    /// 쉼표로 여러 장면을 함께 연다(예: `old,working`).
    static func stages(arguments: [String] = ProcessInfo.processInfo.arguments) -> Set<String> {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return [] }
        return Set(arguments[index + 1].lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    }

    /// 데이터가 올 때까지(최대 6초) 기다린다.
    static func waitForData(_ store: NowStore) async -> Bool {
        for _ in 0..<120 {
            if store.hasLoadedTeam, !store.todos.items.isEmpty { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    /// 첫 새로고침이 끝날 때까지(성공 · 실패 무관, 최대 6초). 실패 장면(픽스처를 503 으로 바꾼 빌드)에서도 스크롤이 움직이게.
    static func waitForAttempt(_ store: NowStore) async -> Bool {
        for _ in 0..<120 {
            if store.workingLoadState != .loading, !store.todos.items.isEmpty { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    /// 무소속(팀 없음)으로 설 때까지. 합류 카드 장면은 팀 상태·할 일이 오지 않으므로 `waitForData` 를 못 쓴다.
    static func waitForTeamless(_ store: NowStore) async -> Bool {
        for _ in 0..<120 {
            if store.hasNoTeam { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    /// 데모 라우트 `now/team…` 이 명단 화면을 쌓았는가(탭으로 돌아올 때마다 다시 쌓지 않게).
    private static var didOpenTeamRoster = false

    /// 명단 화면을 쌓는다. 앱 모델이 라우트를 연 **뒤**여야 한다 — `router.open` 이 쌓인 경로를 비운다.
    private static func openTeamRosterIfRouted(store: NowStore) async {
        let arguments = ProcessInfo.processInfo.arguments
        guard store.context.isDemo, !didOpenTeamRoster,
              let index = arguments.firstIndex(of: "-AingCheckDemoRoute"), arguments.indices.contains(index + 1),
              MobileDemoTeamRosterRoute(demoRoute: arguments[index + 1])?.opensRoster == true
        else { return }
        didOpenTeamRoster = true
        for _ in 0..<120 {
            if store.context.router.lastOpenedRoute != nil {
                store.openTeamRoster()
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// 탭 화면 단 장면(시트 · 토스트 · 무소속 합류 카드 · 명단 화면).
    static func apply(store: NowStore, openGoalSheet: () -> Void) async {
        await openTeamRosterIfRouted(store: store)
        await apply1027(store: store)
        let stages = stages()
        guard store.context.isDemo, !stages.isEmpty else { return }
        if stages.contains("teamjoin") || stages.contains("teamcreate") {
            await applyTeamJoin(store: store, stages: stages)
            return
        }
        guard await waitForData(store) else { return }
        if stages.contains("goal") {
            openGoalSheet()
        }
        if stages.contains("undo") {
            store.demoHoldsUndo = true
            if let first = store.todoRows().main.first {
                store.deleteTodo(first.id)
            }
        }
        await applyStreak(store: store, stages: stages)
    }

    /// 〔1.0.27 · 출시 전 실제 화면〕 캡처 전용(`-AingCheckDemo1027 autoend|undelivered`).
    /// autoend: 근무 안 함일 때 근무 단추 아래 '자리 비움으로 13:40에 자동 종료됐어요'(13번 · 그룹 모드 개인 — 라우트 now/teamless + `-AingCheckDemoGroups solo`).
    /// undelivered: 근무 중 '근무 확인을 보내지 못했어요. 연결되면 다시 보낼게요'(2번 · 라우트 now).
    static func apply1027(store: NowStore) async {
        guard store.context.isDemo, let scene = MobileDemoGroups.scene1027() else { return }
        switch scene {
        case "autoend":
            for _ in 0..<120 where !store.hasNoTeam { try? await Task.sleep(for: .milliseconds(50)) }
            try? await Task.sleep(for: .seconds(3))
            store.lastAutoEnd = MyLastAutoEnd(endedAt: ServerInstant(raw: "2026-09-17T04:40:00Z"), reason: "away")
        case "undelivered":
            _ = await waitForData(store)
            store.workCheckUndelivered = true
        default: break
        }
    }

    /// 데모 연속 근무일(칩의 폭을 재기에 두 자리가 맞다).
    static let demoStreakDays = 12

    /// 연속 근무 알약(나 탭 '이번 주 근무' 카드 — B2). 실제 화면이 읽는 값을 세운다 — 나 탭 미션 값을 진짜 길(`applyAchievementStatus`)로 넣어 `MeStore.streakDays` 가 그대로 읽는다.
    static func applyStreak(store: NowStore, stages: Set<String>) async {
        if stages.contains("streak"), let me = store.context.links.me {
            // 떠 있는 조회가 픽스처 없음(404)으로 끝나면 값을 지운다 — 끝난 뒤에 넣는다.
            for _ in 0..<120 {
                guard me.achievementsState.isLoading else { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            me.applyAchievementStatus(AchievementStatus(streakDays: demoStreakDays))
        }
    }

    /// 무소속 합류 카드를 채운다(앱스토어 스크린샷). 합류·생성 **왕복은 내지 않는다** — 카드가 화면에 남아 있어야 찍는다.
    private static func applyTeamJoin(store: NowStore, stages: Set<String>) async {
        guard await waitForTeamless(store) else { return }
        let join = store.teamJoin
        if stages.contains("teamcreate") {
            join.toggleCreateTeamMode()
            join.form.createTeamName = "새벽 러너스"
            join.form.createTeamGoalHours = 50
            return
        }
        join.form.teamCode = "AING7K2Q"
        await join.form.previewTeamCode().value
    }
}
#endif
