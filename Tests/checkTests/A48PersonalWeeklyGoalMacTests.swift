import AppKit
import Foundation
import SwiftUI
import Testing
import CheckRenderTestSupport
@testable import check
@testable import CheckCore

// A48 내 주간 목표 — 맥 몫(스토어 · 팝오버 머리 고리 · 설정 근무 칸 · 하위 화면). 공용 판정은 `A48WeeklyGoalCoreTests`.
// 정본: 계약 `A48-personal-weekly-goal-contract.md` 7절 · 안드로이드 판 14 `android-v14-a48-done.md`. 이 스위트가 지키는 것:
//  ① 출시 빌드 · 스위치 꺼짐 = 내 목표를 정해 둔 계정이어도 팝오버 · 설정 근무 칸이 **지금 그림 그대로**(켜면 달라진다 — 기준선).
//  ② 부르는 때: 팝오버 열기는 1분에 한 번 · 그룹이 바뀌면 바로 · legacy 0번 · 본문은 고른 그룹(없으면 `{}`).
//  ③ 404 → 줄 숨김 · 고리 지금 규칙 · 그 밖 실패는 받아 둔 값 · 늦게 온 옛 읽기는 저장한 값을 안 덮는다.
//  ④ 저장 · 비우기: `p_hours` 키는 늘(비우기는 null) · 범위 밖은 안 보냄 · ok 면 바로 고리 · 안내 · 다시 읽기.
//  ⑤ 로그아웃 · legacy 로 돌아감은 비운다.
// 네트워크는 `ServerThreeStub`(시험마다 고유 호스트). 그림은 ImageRenderer(창을 띄우지 않는다).

private let a48Me = "00000000-0000-0000-0000-0000000000a8"
private let a48Team = "11111111-0000-0000-0000-0000000000a8"
private let a48Team2 = "22222222-0000-0000-0000-0000000000a8"
private let a48Now = Date(timeIntervalSince1970: 1_796_000_000)
private let a48ReadPath = WeeklyGoalWire.readPath
private let a48SetPath = WeeklyGoalWire.setPath
private let a48Missing = #"{"code":"PGRST202","message":"Could not find the function public.my_weekly_goal in the schema cache"}"#

/// `my_weekly_goal` 응답. 기본: 꺼짐 · 내 목표 30 · 지금 고리 = 그룹 20 · 켜면 내 목표 30.
private func a48Read(enabled: Bool = false, mine: Int? = 30, effective: String = #"{"source":"group","goal_hours":20,"team_id":"\#(a48Team)","team_name":"아잉팀","name_hidden":false}"#,
                     whenOn: String = #"{"source":"personal","goal_hours":30}"#) -> String {
    let goal = mine.map(String.init) ?? "null"
    return #"{"status":"ok","enabled":\#(enabled),"goal_hours":\#(goal),"goal_updated_at":"2026-12-08T00:00:00+00:00","effective":\#(effective),"effective_when_on":\#(whenOn),"groups":[{"team_id":"\#(a48Team)","name":"아잉팀","name_hidden":false,"role":"member","weekly_goal_hours":20,"joined_at":"2026-12-01T00:00:00+00:00"}],"week_start":"2026-12-07","week_seconds":3600,"today_seconds":0,"is_working":false,"working_since":null,"stale":false,"server_now":"2026-12-08T00:00:00+00:00"}"#
}

private func a48Goal(enabled: Bool, mine: Int? = 30, effective: WeeklyGoalChoice = WeeklyGoalChoice(source: .group, hours: 20),
                     whenOn: WeeklyGoalChoice = WeeklyGoalChoice(source: .personal, hours: 30)) -> PersonalWeeklyGoal {
    PersonalWeeklyGoal(enabled: enabled, goalHours: mine, effective: effective, effectiveWhenOn: whenOn, groupCount: 1)
}

@MainActor
private func a48Store(_ host: String, groupMode: Bool = true, team: String? = a48Team, function: String = #function) -> WorkTimerStore {
    ServerThreeStub.reset(host)
    let store = WorkTimerStore(
        service: ServerThreeStub.service(host),
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: CheckTestScratch.defaults(host, function: function)
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: a48Me)
    store.appBootstrap = groupMode ? GroupScreensFixture.bootstrap() : nil
    store.currentTeamID = team
    store.teamName = "아잉팀"
    store.teamGoalSeconds = 20 * 3600
    store.weeklyGoalPreview = false
    // 시계를 고정한다 — 팝오버 티커가 실제 시각으로 `displayNow` 를 옮기면 그림 사이에 타이머 · 주간 글자가 달라진다.
    store.clock = { a48Now }
    return store
}

private func a48Sent(_ host: String, _ path: String) -> [ServerThreeStub.Sent] {
    ServerThreeStub.log(host).filter { $0.path == path }
}

@MainActor
private func a48Settle(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<300 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

private func a48Quiet() async {
    try? await Task.sleep(for: .milliseconds(150))
}

private func a48LooksSame(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksSame == true
}

private func a48LooksDifferent(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksDifferent == true
}

/// 팝오버(머리 카드의 주간 줄 포함). 요청은 전부 이 시험 호스트로 간다.
@MainActor
private func a48Popover(_ store: WorkTimerStore) throws -> NSBitmapImageRep {
    store.displayNow = a48Now
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600)
    store.startedAt = a48Now.addingTimeInterval(-3_600)
    let view = CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    // 첫 그림은 버린다 — 첫 그림의 `.task` 가 시계 · 상태를 한 번 맞춰 놓아(실측: 타이머 13:06 → 01:00) 이 기능과 상관없이 다르다.
    _ = CheckRenderSettle.bitmap(view, scale: 2)
    return try #require(CheckRenderSettle.bitmap(view, scale: 2), "팝오버를 못 그렸다")
}

@MainActor
private func a48Work(_ store: WorkTimerStore) throws -> NSBitmapImageRep {
    _ = try SettingsPaneTestKit.bitmap(store, .work)
    return try SettingsPaneTestKit.bitmap(store, .work)
}

@MainActor
@Suite("A48 내 주간 목표 — 맥(팝오버 고리 · 설정 근무 칸 · 하위 화면)", .serialized)
struct A48PersonalWeeklyGoalMacTests {

    // 없으면: 스위치가 꺼진 동안(지금 운영) 내 목표를 정해 둔 사람의 팝오버 고리 · 설정이 바뀌어 켜기 전에 기능이 새는 결함, 반대로 켠 뒤에도
    // 고리 · 줄이 안 바뀌는 결함이 초록.
    @Test("꺼짐(출시): 내 목표가 있어도 팝오버 · 근무 칸이 지금 그림 그대로 · 켜면 고리 '내 목표' · '주간 목표' 줄(기준선: 그림이 달라진다)")
    func switchOffLooksExactlyLikeToday() async throws {
        let store = a48Store("a48-off.test")
        let popoverBefore = try a48Popover(store)
        let workBefore = try a48Work(store)

        store.personalWeeklyGoal = a48Goal(enabled: false)
        #expect(store.personalWeeklyGoalRing == .current, "꺼짐인데 응답을 고리에 썼다")
        #expect(!store.weeklyGoalSettingsRowShown, "꺼짐인데 설정 줄이 섰다")
        #expect(a48LooksSame(popoverBefore, try a48Popover(store)), "꺼짐인데 팝오버 그림이 지금과 다르다")
        #expect(a48LooksSame(workBefore, try a48Work(store)), "꺼짐인데 근무 칸 그림이 지금과 다르다")

        store.personalWeeklyGoal = a48Goal(enabled: true, effective: WeeklyGoalChoice(source: .personal, hours: 30))
        #expect(store.personalWeeklyGoalRing == .personal(hours: 30))
        #expect(store.weeklyGoalSettingsRowShown)
        #expect(a48LooksDifferent(popoverBefore, try a48Popover(store)), "기준선: 켜면 고리(/ 30시간 · '내 목표')가 달라져야 한다")
        let workOn = try a48Work(store)
        #expect(a48LooksDifferent(workBefore, workOn) && workOn.pixelsHigh > workBefore.pixelsHigh, "기준선: 켜면 근무 칸에 줄이 서야 한다")

        // 디버그 미리 보기: 꺼져 있어도 켠 뒤 모습(effective_when_on).
        store.personalWeeklyGoal = a48Goal(enabled: false)
        store.weeklyGoalPreview = true
        #expect(store.personalWeeklyGoalRing == .personal(hours: 30) && store.weeklyGoalSettingsRowShown && store.weeklyGoalPreviewNoticeShown)
    }

    // 없으면: 고리 표의 갈래(그룹 목표는 소속 값 먼저 · 없음은 고리 없음)를 맥이 다르게 그리는 결함이 초록.
    @Test("고리 갈래: 그룹 → 소속 값(연필 그대로) · 없음 → 고리 없음(그림이 그룹 고리와 다르다) · 그룹 없이 내 목표")
    func ringBranches() async throws {
        let store = a48Store("a48-ring.test")
        store.teamGoalSeconds = 25 * 3600
        store.personalWeeklyGoal = a48Goal(enabled: true, mine: nil, effective: WeeklyGoalChoice(source: .group, hours: 20))
        #expect(store.personalWeeklyGoalRing == .group(hours: 25), "그룹 목표는 소속 값(막 고친 값)이 먼저다")
        let group = try a48Popover(store)
        store.personalWeeklyGoal = a48Goal(enabled: true, mine: nil, effective: .none)
        #expect(store.personalWeeklyGoalRing == WeeklyGoalRing.none)
        #expect(a48LooksDifferent(group, try a48Popover(store)), "고리 없음인데 그룹 고리가 남았다")

        let solo = a48Store("a48-ring-solo.test", team: nil)
        solo.personalWeeklyGoal = a48Goal(enabled: true, effective: WeeklyGoalChoice(source: .personal, hours: 12))
        #expect(solo.personalWeeklyGoalRing == .personal(hours: 12), "그룹 없이 내 목표만 있어도 고리가 선다")
    }

    // 없으면: 내 목표 고리인데 그룹장 · 부그룹장에게 연필이 서서(고리는 내 목표 시간, 연필은 그룹 목표를 고침) 무엇을 고치는지
    // 헷갈리는 결함이 초록 — 내 목표는 설정 › 근무 › 주간 목표에서만 고친다.
    @Test("내 목표 고리면 그룹장에게도 연필 대신 '내 목표' 표 — 그룹원과 같은 그림(기준선: 그룹 고리면 그룹장만 연필이 있어 다르다)")
    func personalRingHidesPencilForLeaders() async throws {
        let leader = a48Store("a48-pencil-leader.test")
        leader.teamRole = "owner"
        let member = a48Store("a48-pencil-member.test")
        member.teamRole = "member"
        #expect(leader.canEditSelectedGroupGoal && !member.canEditSelectedGroupGoal, "시험 준비: 그룹장만 그룹 목표를 고칠 수 있어야 한다")

        for store in [leader, member] {
            store.personalWeeklyGoal = a48Goal(enabled: true, mine: nil, effective: WeeklyGoalChoice(source: .group, hours: 20))
        }
        #expect(a48LooksDifferent(try a48Popover(leader), try a48Popover(member)), "기준선: 그룹 고리면 그룹장에게만 연필이 있어 그림이 달라야 한다")

        for store in [leader, member] {
            store.personalWeeklyGoal = a48Goal(enabled: true, effective: WeeklyGoalChoice(source: .personal, hours: 30))
        }
        #expect(leader.personalWeeklyGoalRing == .personal(hours: 30))
        #expect(a48LooksSame(try a48Popover(leader), try a48Popover(member)), "내 목표 고리인데 그룹장에게 연필이 섰다")
    }

    // 없으면: 팝오버를 열 때마다(또는 틱마다) 서버 셈 함수를 두드리거나 · 그룹을 바꿔도 앞 그룹 기준이 남거나 · legacy 서버에 없는 함수를 부르는 결함이 초록.
    @Test("부르는 때: 1분에 한 번 · 그룹이 바뀌면 바로 · 본문 p_team_id(그룹 없으면 {}) · legacy 0번 · 팝오버를 열면 묻는다")
    func readCadence() async throws {
        let host = "a48-cadence.test"
        let store = a48Store(host)
        var now = a48Now
        store.clock = { now }
        ServerThreeStub.reply(host, a48ReadPath, a48Read())
        store.refreshPersonalWeeklyGoalIfStale()
        #expect(await a48Settle { store.personalWeeklyGoal != nil })
        #expect(a48Sent(host, a48ReadPath).count == 1)
        #expect(a48Sent(host, a48ReadPath).first?.json?["p_team_id"] as? String == a48Team)
        #expect(a48Sent(host, a48ReadPath).first?.keys == ["p_team_id"])

        now = a48Now.addingTimeInterval(30)
        store.refreshPersonalWeeklyGoalIfStale()
        await a48Quiet()
        #expect(a48Sent(host, a48ReadPath).count == 1, "1분 안에 또 물었다")

        now = a48Now.addingTimeInterval(61)
        store.refreshPersonalWeeklyGoalIfStale()
        #expect(await a48Settle { a48Sent(host, a48ReadPath).count == 2 }, "1분이 지났는데 안 물었다")

        store.currentTeamID = a48Team2
        store.refreshPersonalWeeklyGoalIfStale()
        #expect(await a48Settle { a48Sent(host, a48ReadPath).count == 3 }, "그룹을 바꿨는데 바로 안 물었다")
        #expect(a48Sent(host, a48ReadPath).last?.json?["p_team_id"] as? String == a48Team2)

        store.currentTeamID = nil
        store.refreshPersonalWeeklyGoalIfStale()
        #expect(await a48Settle { a48Sent(host, a48ReadPath).count == 4 })
        #expect(a48Sent(host, a48ReadPath).last?.keys == [], "그룹 없으면 본문은 {}")

        // 팝오버 열기(닫힘 → 열림)가 부르는 자리다.
        now = a48Now.addingTimeInterval(200)
        store.setMenuPresented(false)
        store.setMenuPresented(true)
        #expect(await a48Settle { a48Sent(host, a48ReadPath).count == 5 }, "팝오버를 열었는데 안 물었다")

        let legacy = "a48-cadence-legacy.test"
        let old = a48Store(legacy, groupMode: false)
        old.refreshPersonalWeeklyGoalIfStale()
        old.loadPersonalWeeklyGoal()
        old.selectSettingsPane(.work)
        await a48Quiet()
        #expect(a48Sent(legacy, a48ReadPath).isEmpty, "legacy 서버에 물었다")
    }

    // 없으면: 되돌린 서버에서 줄이 남거나 · 한 번 실패로 받아 둔 목표가 사라지거나 · 늦게 온 옛 읽기가 방금 저장한 값을 되돌리는 결함이 초록.
    @Test("읽기: 404 → 줄 숨김 · 고리 지금 규칙 · 500 은 받아 둔 값 · 저장 뒤 늦게 온 옛 읽기는 무시")
    func readFailures() async throws {
        let host = "a48-fail.test"
        let store = a48Store(host)
        store.personalWeeklyGoal = a48Goal(enabled: true, effective: WeeklyGoalChoice(source: .personal, hours: 30))

        ServerThreeStub.reply(host, a48ReadPath, status: 500, #"{"message":"boom"}"#)
        await store.performLoadPersonalWeeklyGoal()
        #expect(store.personalWeeklyGoal?.goalHours == 30 && !store.personalWeeklyGoalMissing, "한 번 실패로 받아 둔 값을 버렸다")

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a48ReadPath, status: 404, a48Missing)
        store.showsWeeklyGoalInSettings = true
        await store.performLoadPersonalWeeklyGoal()
        #expect(store.personalWeeklyGoalMissing && store.personalWeeklyGoal == nil)
        #expect(!store.weeklyGoalSettingsRowShown && store.personalWeeklyGoalRing == .current && store.settingsSubpage == nil)

        // 함수가 돌아오면 풀린다.
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a48ReadPath, a48Read(enabled: true, effective: #"{"source":"personal","goal_hours":30}"#))
        await store.performLoadPersonalWeeklyGoal()
        #expect(!store.personalWeeklyGoalMissing && store.weeklyGoalSettingsRowShown)

        // 늦은 옛 읽기(내 목표 30) vs 저장(45): 저장한 값이 남는다.
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a48ReadPath, delay: 0.3, a48Read(enabled: true, effective: #"{"source":"personal","goal_hours":30}"#))
        ServerThreeStub.reply(host, a48ReadPath, a48Read(enabled: true, mine: 45, effective: #"{"source":"personal","goal_hours":45}"#))
        ServerThreeStub.reply(host, a48SetPath, #"{"status":"ok","goal_hours":45,"updated_at":"2026-12-08T01:00:00+00:00"}"#)
        let slow = Task { await store.performLoadPersonalWeeklyGoal() }
        try? await Task.sleep(for: .milliseconds(60))
        await store.performSetPersonalWeeklyGoal(hours: 45)
        await slow.value
        await a48Quiet()
        #expect(store.personalWeeklyGoal?.goalHours == 45, "늦게 온 옛 읽기가 저장한 값을 덮었다")
    }

    // 없으면: 비우기에서 p_hours 키를 빼(404) 영영 못 비우거나 · 범위 밖을 보내거나 · 저장 뒤 고리 · 안내 · 다시 읽기가 없거나 · 같은 값으로 [저장]이
    // 눌리는 결함이 초록.
    @Test("저장 · 비우기: {p_hours: N} · {p_hours: null}(키 있음) · ok 면 바로 고리 · 안내 · 다시 읽기 · invalid · 범위 밖은 안 보냄 · 같은 값 잠김")
    func saveAndClear() async throws {
        let host = "a48-save.test"
        let store = a48Store(host)
        store.personalWeeklyGoal = a48Goal(enabled: true, mine: nil, effective: WeeklyGoalChoice(source: .group, hours: 20),
                                           whenOn: WeeklyGoalChoice(source: .group, hours: 20))
        store.openWeeklyGoalSettings()
        #expect(store.settingsPane == .work && store.settingsSubpage == .weeklyGoal)
        #expect(store.personalWeeklyGoalDraft == 20, "처음 값은 고리의 그룹 목표다")
        store.stepPersonalWeeklyGoalDraft(by: 10)
        #expect(store.personalWeeklyGoalDraft == 30 && store.canSavePersonalWeeklyGoal)
        #expect(!store.canClearPersonalWeeklyGoal, "내 목표가 없는데 [없애기]가 눌린다")

        ServerThreeStub.reply(host, a48SetPath, #"{"status":"ok","goal_hours":30,"updated_at":"2026-12-08T01:00:00+00:00"}"#)
        ServerThreeStub.reply(host, a48ReadPath, a48Read(enabled: true, effective: #"{"source":"personal","goal_hours":30}"#))
        await store.performSetPersonalWeeklyGoal(hours: store.personalWeeklyGoalDraft)
        let saved = a48Sent(host, a48SetPath)
        #expect(saved.count == 1 && saved.first?.keys == ["p_hours"] && saved.first?.json?["p_hours"] as? Int == 30)
        #expect(store.personalWeeklyGoal?.goalHours == 30 && store.personalWeeklyGoalRing == .personal(hours: 30), "저장했는데 고리가 그대로다")
        #expect(store.personalWeeklyGoalNotice == WeeklyGoalText.saved && !store.personalWeeklyGoalNoticeIsError)
        #expect(await a48Settle { a48Sent(host, a48ReadPath).count == 1 }, "저장하고 다시 읽지 않았다")
        #expect(!store.canSavePersonalWeeklyGoal, "같은 값인데 [저장]이 눌린다")

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a48SetPath, #"{"status":"ok","goal_hours":null,"updated_at":null}"#)
        ServerThreeStub.reply(host, a48ReadPath, a48Read(enabled: true, mine: nil))
        await store.performSetPersonalWeeklyGoal(hours: nil)
        let cleared = try #require(a48Sent(host, a48SetPath).first)
        #expect(cleared.keys == ["p_hours"], "비우기에서 p_hours 키를 뺐다(서버가 404)")
        #expect(cleared.json?["p_hours"] is NSNull)
        #expect(store.personalWeeklyGoal?.goalHours == nil && store.personalWeeklyGoalNotice == WeeklyGoalText.cleared)
        #expect(store.personalWeeklyGoalRing != .personal(hours: 30), "비웠는데 내 목표 고리가 남았다")

        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, a48SetPath, #"{"status":"invalid"}"#)
        await store.performSetPersonalWeeklyGoal(hours: 50)
        #expect(store.personalWeeklyGoalNotice == WeeklyGoalText.invalid && store.personalWeeklyGoalNoticeIsError)

        ServerThreeStub.reset(host)
        await store.performSetPersonalWeeklyGoal(hours: 169)
        await store.performSetPersonalWeeklyGoal(hours: 0)
        #expect(a48Sent(host, a48SetPath).isEmpty, "범위 밖을 보냈다")
        #expect(store.personalWeeklyGoalNotice == WeeklyGoalText.invalid)

        ServerThreeStub.reply(host, a48SetPath, status: 500, #"{"message":"boom"}"#)
        await store.performSetPersonalWeeklyGoal(hours: 31)
        #expect(store.personalWeeklyGoalNotice == WeeklyGoalText.failed && store.personalWeeklyGoalNoticeIsError)
        #expect(!store.personalWeeklyGoalSaving)

        store.personalWeeklyGoalDraft = 168
        store.stepPersonalWeeklyGoalDraft(by: 1)
        #expect(store.personalWeeklyGoalDraft == 168)
        store.personalWeeklyGoalDraft = 1
        store.stepPersonalWeeklyGoalDraft(by: -1)
        #expect(store.personalWeeklyGoalDraft == 1)
    }

    // 없으면: 다음 사람이 앞 사람의 목표 · 고리를 보거나 · legacy 로 돌아간 뒤에도 응답이 고리에 남는 결함이 초록.
    @Test("로그아웃 · legacy 로 돌아감은 받아 둔 목표 · 화면 · 박자를 비운다")
    func resetsOnSignOutAndLegacy() async throws {
        let store = a48Store("a48-reset.test")
        store.personalWeeklyGoal = a48Goal(enabled: true)
        store.showsWeeklyGoalInSettings = true
        store.personalWeeklyGoalReadAt = a48Now
        store.signOut(notifyServer: false)
        #expect(store.personalWeeklyGoal == nil && !store.showsWeeklyGoalInSettings && store.personalWeeklyGoalReadAt == .distantPast)

        let back = a48Store("a48-reset-legacy.test")
        back.personalWeeklyGoal = a48Goal(enabled: true)
        back.dropGroupListForLegacy()
        #expect(back.personalWeeklyGoal == nil && back.personalWeeklyGoalRing == .current)
    }

    // 없으면: 하위 화면이 칸 높이(432)를 넘거나 · 미리 보기 안내가 켠 뒤에도 남는 결함이 초록.
    @Test("하위 화면: 칸 높이 안 · 미리 보기 안내는 디버그 · 꺼짐일 때만")
    func pageFitsBudget() async throws {
        let store = a48Store("a48-page.test")
        store.personalWeeklyGoal = a48Goal(enabled: false)
        store.weeklyGoalPreview = true
        store.openWeeklyGoalSettings()
        store.personalWeeklyGoalNotice = WeeklyGoalText.invalid
        let view = CheckWeeklyGoalSettingsPage(store: store)
            .frame(width: SettingsPaneTestKit.width)
            .background(SettingsLook.background)
        _ = try SettingsPaneTestKit.render(view)
        let height = CGFloat(try SettingsPaneTestKit.render(view).pixelsHigh) / 2
        #expect(height <= SettingsPaneTestKit.budget, "하위 화면이 칸을 넘는다: \(height)")
        #expect(store.weeklyGoalPreviewNoticeShown)
        store.personalWeeklyGoal = a48Goal(enabled: true)
        #expect(!store.weeklyGoalPreviewNoticeShown, "켠 뒤에도 미리 보기 안내가 남았다")
    }
}
