import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · A48 내 주간 목표 — 대표 #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I(스위치 꺼짐)〕 아이폰 몫(스토어 · 부르기 · 고리 · 위젯).
/// 정본 `.claude/feature-survey-1206/android/android-v14-a48-done.md`(안드로이드 `A48WeeklyGoalNowTest` 를 옮김) · 계약 7절.
/// 와이어 · 표 · 글은 공용(`WeeklyGoalWireTests` — 맥 5688f0a3)이 잰다. 설정 줄 · 화면은 새 디자인 0단계 뒤에 붙인다.
/// ★ 출시 빌드 · 스위치 꺼짐 = 내 주간 목표를 모르는 조립(1.0.24)과 카드 · 연필 · 위젯이 **같다** — 같은 서버로 두 조립을 세워 댄다.
@MainActor
@Suite("1.0.25 A48 — 내 주간 목표: 꺼짐이면 지금 그대로 · 미리 보기 · 켜짐 · 부르는 때 · 저장", .serialized)
struct V1025WeeklyGoalTests {
    static let goalKey = "rpc.my_weekly_goal"
    static let setKey = "rpc.my_weekly_goal_set"

    static func goal(enabled: Bool, mine: Int?, effective: (String, Int?), whenOn: (String, Int?)? = nil) -> MobileStubResponse {
        func choice(_ c: (String, Int?)) -> String {
            let hours = c.1.map(String.init) ?? "null"
            let team = c.0 == "group" ? #","team_id":"g-now","team_name":"지금 그룹""# : ""
            return #"{"source":"\#(c.0)","goal_hours":\#(hours)\#(team)}"#
        }
        let whenOnField = whenOn.map { #","effective_when_on":\#(choice($0))"# } ?? ""
        return .json(#"""
        {"status":"ok","enabled":\#(enabled),"goal_hours":\#(mine.map(String.init) ?? "null"),"effective":\#(choice(effective))\#(whenOnField),
         "groups":[{"team_id":"g-now","name":"지금 그룹","weekly_goal_hours":30}],"week_seconds":7200,"today_seconds":600}
        """#)
    }

    /// 꺼짐 · 내 목표 12 를 정해 둔 계정(서버는 내 목표를 빼고 그룹 30 을 effective 로 — 켠 뒤라면 내 목표 12).
    static let offWithMine = goal(enabled: false, mine: 12, effective: ("group", 30), whenOn: ("personal", 12))

    private func groupServer(_ h: NowHarness, mine: MobileStubResponse = V1021GroupNowTests.teamMine(), goal: MobileStubResponse?) {
        h.server.override("rpc.app_bootstrap", V1021GroupNowTests.groupBoot)
        h.server.override("rpc.team_mine", mine)
        h.server.override("rpc.team_status_board", V1021GroupNowTests.board)
        h.server.override("rpc.my_work_state", V1021GroupNowTests.personalIdle)
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
        h.server.override(Self.goalKey, goal)
    }

    private func launched(mine: MobileStubResponse = V1021GroupNowTests.teamMine(), goal: MobileStubResponse?, preview: Bool = false) async -> NowHarness {
        let h = NowHarness()
        groupServer(h, mine: mine, goal: goal)
        h.store.weeklyGoal.preview = preview
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        await h.activate()
        return h
    }

    private static func body(_ request: MobileStubRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8))) as? [String: Any] ?? [:]
    }

    private static func widgetMe(_ h: NowHarness) -> WidgetSnapshot.Me? {
        (try? WidgetSnapshotCodec.read(from: h.storage.widgetSnapshotURL))?.me
    }

    private struct Face: Equatable {
        let card: NowMyCard?
        let pencil: Bool
        let caption: String?
        let widget: WidgetSnapshot.Me?
    }

    private func face(_ h: NowHarness) -> Face {
        Face(card: h.store.myCard(now: h.clock.now), pencil: h.store.canEditGoalHere, caption: h.store.personalGoalCaption, widget: Self.widgetMe(h))
    }

    // MARK: 꺼짐 = 지금 그대로

    @Test("출시 빌드 · 꺼짐 — 내 목표를 정해 둔 계정이어도 카드 · 연필 · 머리글 · 위젯이 1.0.24 조립(함수 모름)과 같다 · 설정 줄 없음 · 읽기 한 번(고른 그룹)")
    func switchOffLooksLikeToday() async throws {
        for mine in [V1021GroupNowTests.teamMine(), V1021GroupNowTests.teamMine(role: "owner"), V1021GroupNowTests.noGroups] {
            let today = await launched(mine: mine, goal: nil)
            let off = await launched(mine: mine, goal: Self.offWithMine)
            #expect(today.requests(Self.goalKey).count == 1 && today.store.weeklyGoal.isMissing, "전제: 1.0.24 조립 = 함수 모름(404)")
            #expect(off.store.weeklyGoal.goal?.goalHours == 12 && !off.store.weeklyGoal.isMissing, "전제: 꺼짐 응답을 받았다")
            #expect(face(off) == face(today), "꺼짐인데 지금과 다르다: \(face(off)) ≠ \(face(today))")
            #expect(face(off).card != nil)
            #expect(!off.store.weeklyGoal.showsSettingsRow && !off.store.weeklyGoal.showsPreviewNotice, "출시 빌드 · 꺼짐인데 설정 줄이 섰다")
            #expect(off.requests(Self.goalKey).count == 1)
            let expectedBody: Set<String> = off.store.hasNoTeam ? [] : ["p_team_id"]
            let body = Self.body(try #require(off.requests(Self.goalKey).first))
            #expect(Set(body.keys) == expectedBody)
            if !off.store.hasNoTeam { #expect(body["p_team_id"] as? String == V1021GroupNowTests.groupID) }
            #expect(off.store.notice == nil)
            today.tearDown()
            off.tearDown()
        }
    }

    // MARK: 디버그 미리 보기 · 켜짐

    @Test("디버그 미리 보기(꺼짐) — 고리 = effective_when_on 내 목표 12 · 연필 숨김 · 머리글 · 설정 줄 + 미리 보기 안내")
    func debugPreview() async {
        let h = await launched(goal: Self.offWithMine, preview: true)
        defer { h.tearDown() }
        let card = h.store.myCard(now: h.clock.now)
        #expect(card?.goalHours == 12 && card?.hasGoal == true)
        #expect(h.store.ringIsPersonal && !h.store.canEditGoalHere)
        #expect(h.store.personalGoalCaption == "내 목표 · 주 12시간")
        #expect(h.store.weeklyGoal.showsSettingsRow && h.store.weeklyGoal.showsPreviewNotice)
        #expect(h.store.weeklyGoal.rowValue == "주 12시간")
    }

    @Test("그룹장 연필 — 고리가 그룹 목표면 그대로 서고(지금) · 내 목표면 숨는다(내 목표는 설정에서)")
    func ownerPencilHidesOnPersonalRing() async {
        let owner = V1021GroupNowTests.teamMine(role: "owner")
        let today = await launched(mine: owner, goal: Self.offWithMine)
        defer { today.tearDown() }
        if today.model.groups.selectedCard == nil, let id = today.model.groups.items.first?.id { today.model.groups.select(id) }
        _ = await baseWaitUntil { today.store.canEditGoalHere }
        #expect(today.store.canEditGoalHere, "전제: 그룹장에게 그룹 목표 연필이 선다")
        today.store.weeklyGoal.preview = true
        #expect(today.store.ringIsPersonal && !today.store.canEditGoalHere, "고리가 내 목표인데 그룹 목표 연필이 섰다")
        today.store.weeklyGoal.preview = false
        #expect(today.store.canEditGoalHere, "미리 보기를 끄면 연필이 돌아와야 한다")
    }

    @Test("켜짐 — 내 목표 · 그룹 목표(소속 값 우선) · 없음(고리 없음 — 60 · 1 로 안 채움) · 그룹 없이 내 목표(위젯도 목표 고리) · 켜지면 미리 보기 안내 없음")
    func switchedOn() async {
        let personal = await launched(goal: Self.goal(enabled: true, mine: 12, effective: ("personal", 12)), preview: true)
        #expect(personal.store.myCard(now: personal.clock.now)?.goalHours == 12 && personal.store.ringIsPersonal)
        #expect(personal.store.weeklyGoal.showsSettingsRow && !personal.store.weeklyGoal.showsPreviewNotice, "켜진 뒤에도 미리 보기 안내가 남았다")
        personal.tearDown()

        let group = await launched(goal: Self.goal(enabled: true, mine: nil, effective: ("group", 25)))
        #expect(group.store.myCard(now: group.clock.now)?.goalHours == 30, "그룹 목표는 소속 값(30)이 먼저다")
        #expect(!group.store.ringIsPersonal && group.store.personalGoalCaption == nil)
        #expect(group.store.weeklyGoal.showsSettingsRow, "켜지면 출시 빌드도 설정 줄이 선다")
        group.tearDown()

        let none = await launched(goal: Self.goal(enabled: true, mine: nil, effective: ("none", nil)))
        let noneCard = none.store.myCard(now: none.clock.now)
        #expect(noneCard?.hasGoal == false && noneCard?.goalHours == 0, "목표 없음인데 고리를 그렸다: \(String(describing: noneCard))")
        #expect(Self.widgetMe(none)?.noGoal == true && Self.widgetMe(none)?.goalHours == 0, "위젯이 목표를 채웠다")
        none.tearDown()

        let alone = await launched(mine: V1021GroupNowTests.noGroups, goal: Self.goal(enabled: true, mine: 9, effective: ("personal", 9)))
        defer { alone.tearDown() }
        let aloneCard = alone.store.myCard(now: alone.clock.now)
        #expect(alone.store.isPersonalInGroupMode && aloneCard?.hasGoal == true && aloneCard?.goalHours == 9, "그룹 없이 내 목표만 있는데 고리가 없다")
        #expect(Self.widgetMe(alone)?.goalHours == 9 && Self.widgetMe(alone)?.noGoal == nil, "위젯에 내 목표 고리가 안 실렸다")
    }

    // MARK: 부르는 때

    @Test("부르는 때 — 틱 · 당겨서 새로고침마다 안 부름 · 앞으로 올 때 한 번 · 실패면 받아 둔 값 유지 · 다음 틱에 다시 안 부름 · 그룹이 바뀌면 다시")
    func readTiming() async {
        let h = await launched(goal: Self.goal(enabled: true, mine: 12, effective: ("personal", 12)))
        defer { h.tearDown() }
        #expect(h.requests(Self.goalKey).count == 1)
        h.store.refresh()
        await h.settle()
        await h.store.refreshNow()
        #expect(h.requests(Self.goalKey).count == 1, "틱 · 당겨서 새로고침마다 불렀다")
        await h.activate()
        #expect(h.requests(Self.goalKey).count == 2, "앞으로 올 때 다시 읽지 않았다")
        h.server.override(Self.goalKey, .json(#"{"message":"boom"}"#, status: 500))
        await h.activate()
        #expect(h.requests(Self.goalKey).count == 3)
        #expect(h.store.weeklyGoal.goal?.goalHours == 12 && h.store.myCard(now: h.clock.now)?.goalHours == 12, "실패에 받아 둔 값을 버렸다")
        h.store.refresh()
        await h.settle()
        #expect(h.requests(Self.goalKey).count == 3, "실패 뒤 틱마다 다시 읽었다")
        #expect(!h.store.weeklyGoal.needsLoad(teamID: V1021GroupNowTests.groupID) && h.store.weeklyGoal.needsLoad(teamID: "g-other"),
                "고른 그룹이 바뀌어도 다시 읽지 않는다")
        #expect(!h.store.weeklyGoal.needsLoad(teamID: V1021GroupNowTests.groupID.uppercased()), "대소문자만 다른 id 를 다른 그룹으로 봤다")
    }

    @Test("함수 없음(되돌린 서버) → 설정 줄 숨김 · 고리 지금 규칙 · 다음 앞으로 올 때 돌아오면 풀림 · 받은 뒤 함수 없음이면 값을 버린다")
    func missingFunction() async {
        let h = await launched(goal: nil, preview: true)
        defer { h.tearDown() }
        #expect(h.store.weeklyGoal.isMissing && !h.store.weeklyGoal.showsSettingsRow && h.store.ringGoal == .current)
        h.server.override(Self.goalKey, Self.offWithMine)
        await h.activate()
        #expect(!h.store.weeklyGoal.isMissing && h.store.weeklyGoal.showsSettingsRow, "돌아온 서버에서 풀리지 않았다")
        h.server.override(Self.goalKey, .missingFunction("my_weekly_goal"))
        await h.activate()
        #expect(h.store.weeklyGoal.isMissing && h.store.weeklyGoal.goal == nil && h.store.ringGoal == .current)
    }

    @Test("legacy 는 부르지 않는다 · group → legacy 로 바뀌면 받아 둔 목표를 비운다 · 로그아웃도 비운다")
    func legacyAndSignOut() async {
        let legacy = NowHarness()
        await legacy.launch()
        await legacy.activate()
        #expect(legacy.requests(Self.goalKey).isEmpty, "legacy 에서 내 주간 목표를 불렀다")
        legacy.tearDown()

        let h = await launched(goal: Self.offWithMine)
        defer { h.tearDown() }
        #expect(h.store.weeklyGoal.goal != nil)
        h.server.override("rpc.app_bootstrap", .json(#"{"status":"ok","contract":1,"mode":"legacy","gate":"off"}"#))
        _ = await h.model.session.refreshBootstrap(joinsRunning: false)?.value
        #expect(!h.model.session.serverMode.isGroup, "전제: legacy 로 바뀌었다")
        h.store.refresh()
        await h.settle()
        #expect(h.store.weeklyGoal.goal == nil, "legacy 로 바뀌었는데 목표가 남았다")
        #expect(h.requests(Self.goalKey).count == 1)

        // 로그아웃 — 앱 모델의 지금 탭(설정이 함께 쓰는 한 벌)이 받아 둔 목표를 비우고 다음 로그인에서 다시 읽는다.
        let again = await launched(goal: Self.offWithMine)
        defer { again.tearDown() }
        again.model.me.settingsDidAppear()
        await again.model.now.weeklyGoal.pendingLoad?.value
        #expect(again.model.now.weeklyGoal.goal != nil, "전제: 앱 모델의 한 벌이 받았다")
        await again.model.session.signOut()
        _ = await baseWaitUntil { again.model.now.weeklyGoal.goal == nil }
        #expect(again.model.now.weeklyGoal.goal == nil, "로그아웃 뒤 목표가 남았다")
        #expect(again.model.now.weeklyGoal.needsLoad(teamID: V1021GroupNowTests.groupID), "로그아웃 뒤 다음 로그인에서 다시 읽지 않는다")
    }

    // MARK: 저장 · 비우기

    @Test("저장 — 본문 {p_hours:N} · 그 값으로 바로 · 다시 읽기 한 번 · 위젯 다시 씀 · 안내 / 비우기 {p_hours:null}(키 있음) / 범위 밖은 안 보냄")
    func saveAndClear() async throws {
        let h = await launched(goal: Self.goal(enabled: true, mine: nil, effective: ("group", 30)))
        defer { h.tearDown() }
        let store = h.store.weeklyGoal
        #expect(store.suggestedHours == 30, "처음 놓는 값은 고리의 그룹 목표")
        h.server.override(Self.setKey, .json(#"{"status":"ok","goal_hours":20}"#))
        h.server.override(Self.goalKey, Self.goal(enabled: true, mine: 20, effective: ("personal", 20)))
        #expect(await store.save(hours: 20))
        let saveBody = try #require(h.requests(Self.setKey).last).bodyText
        #expect(saveBody.replacingOccurrences(of: " ", with: "") == #"{"p_hours":20}"#)
        #expect(store.goal?.goalHours == 20 && store.notice == WeeklyGoalNotice(text: "저장했어요.", isError: false))
        #expect(h.requests(Self.goalKey).count == 2, "저장 뒤 다시 읽지 않았다")
        #expect(Self.widgetMe(h)?.goalHours == 20, "저장 뒤 위젯 스냅숏을 다시 쓰지 않았다")
        #expect(h.store.myCard(now: h.clock.now)?.goalHours == 20 && !h.store.canEditGoalHere)

        h.server.override(Self.setKey, .json(#"{"status":"ok","goal_hours":null}"#))
        h.server.override(Self.goalKey, Self.goal(enabled: true, mine: nil, effective: ("group", 30)))
        #expect(await store.save(hours: nil))
        let clearBody = try #require(h.requests(Self.setKey).last).bodyText
        #expect(clearBody.replacingOccurrences(of: " ", with: "") == #"{"p_hours":null}"#, "비우기에 p_hours 키를 뺐다(404): \(clearBody)")
        #expect(store.notice?.text == "내 목표를 없앴어요." && store.goal?.goalHours == nil)

        // 저장 ok 뒤 다시 읽기가 실패해도 화면은 저장한 값(그 값으로 바로 그린다).
        h.server.override(Self.setKey, .json(#"{"status":"ok","goal_hours":25}"#))
        h.server.override(Self.goalKey, .json(#"{"message":"boom"}"#, status: 500))
        #expect(await store.save(hours: 25))
        #expect(store.goal?.goalHours == 25 && h.store.myCard(now: h.clock.now)?.goalHours == 25, "저장한 값으로 바로 그리지 않았다")

        let sent = h.requests(Self.setKey).count
        for bad in [0, 169, -3] {
            #expect(!(await store.save(hours: bad)))
            #expect(store.notice == WeeklyGoalNotice(text: "1시간에서 168시간 사이로 정해 주세요.", isError: true))
        }
        #expect(h.requests(Self.setKey).count == sent, "범위 밖을 보냈다")
    }

    @Test("저장 실패 — invalid · 모르는 답 · 5xx · 망 끊김 · 함수 없음 · 저장 중 두 번째 누름은 안 보냄")
    func saveFailures() async {
        let h = await launched(goal: Self.goal(enabled: true, mine: 12, effective: ("personal", 12)))
        defer { h.tearDown() }
        let store = h.store.weeklyGoal
        let cases: [(MobileStubResponse, String)] = [
            (.json(#"{"status":"invalid"}"#), "1시간에서 168시간 사이로 정해 주세요."),
            (.json(#"{"status":"unauthorized"}"#), "목표를 저장하지 못했어요. 잠시 뒤 다시 해 주세요."),
            (.json(#"{"message":"boom"}"#, status: 500), "목표를 저장하지 못했어요. 잠시 뒤 다시 해 주세요."),
            (.networkFailure(), NowText.networkFailed),
        ]
        for (response, text) in cases {
            h.server.override(Self.setKey, response)
            #expect(!(await store.save(hours: 30)))
            #expect(store.notice == WeeklyGoalNotice(text: text, isError: true), "\(text)")
            #expect(store.goal?.goalHours == 12 && !store.isSaving, "실패인데 값을 바꿨다")
        }
        h.server.override(Self.setKey, .json(#"{"status":"ok","goal_hours":30}"#, delay: 0.3))
        let before = h.requests(Self.setKey).count
        let first = Task { await store.save(hours: 30) }
        // 첫 저장 요청이 가짜 서버에 **닿은 뒤** 센다(바쁜 맥에서 isSaving 만 보고 세면 요청이 닿기 전이라 한 건 모자라게 센다).
        _ = await baseWaitUntil { store.isSaving && h.requests(Self.setKey).count == before + 1 }
        let sent = h.requests(Self.setKey).count
        #expect(sent == before + 1, "첫 저장 요청이 나가지 않았다")
        #expect(!(await store.save(hours: 31)), "저장 중인데 또 보냈다")
        #expect(await first.value)
        #expect(h.requests(Self.setKey).count == sent)
        h.server.override(Self.setKey, .missingFunction("my_weekly_goal_set"))
        #expect(!(await store.save(hours: 40)))
        #expect(store.isMissing && !store.showsSettingsRow)
    }

    @Test("늦은 읽기 — 저장 전에 떠난 읽기가 저장 뒤에 와도 저장한 값을 덮지 않는다(차례 번호)")
    func lateReadDoesNotOverwriteSave() async {
        let h = await launched(goal: Self.goal(enabled: true, mine: 12, effective: ("personal", 12)))
        defer { h.tearDown() }
        let store = h.store.weeklyGoal
        h.server.override(Self.goalKey, .json(#"{"status":"ok","enabled":true,"goal_hours":12,"effective":{"source":"personal","goal_hours":12}}"#, delay: 0.5))
        let slow = Task { await store.load(teamID: V1021GroupNowTests.groupID) }
        _ = await baseWaitUntil { h.requests(Self.goalKey).count == 2 }
        h.server.override(Self.setKey, .json(#"{"status":"ok","goal_hours":40}"#))
        h.server.override(Self.goalKey, Self.goal(enabled: true, mine: 40, effective: ("personal", 40)))
        #expect(await store.save(hours: 40))
        await slow.value
        #expect(store.goal?.goalHours == 40, "늦게 온 옛 읽기(12)가 저장한 값(40)을 덮었다")
    }

    @Test("설정을 열면 — 아직 못 받았으면 한 번(group 모드 · 지금 탭 소속) · 받아 둔 값이 있으면 안 부름")
    func settingsDidAppear() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        groupServer(h, goal: Self.offWithMine)
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        let now = h.model.now
        #expect(h.requests(Self.goalKey).isEmpty, "전제: 아직 안 읽었다")
        h.model.me.settingsDidAppear()
        await now.weeklyGoal.pendingLoad?.value
        #expect(h.requests(Self.goalKey).count == 1 && now.weeklyGoal.goal?.goalHours == 12)
        h.model.me.settingsDidAppear()
        await now.weeklyGoal.pendingLoad?.value
        #expect(h.requests(Self.goalKey).count == 1, "받아 둔 값이 있는데 또 불렀다")
    }

    @Test("조립 — 미리 보기는 디버그 빌드(live)만 · 기본(출시 · 시험 · 데모)은 거짓 · 모델이 지금 탭에 넘긴다")
    func previewAssembly() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let env = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/App/MobileEnvironment.swift"), encoding: .utf8)
            .filter { !$0.isWhitespace }
        #expect(env.contains("packagevarweeklyGoalPreview=false"))
        #expect(env.contains("#ifDEBUGenv.weeklyGoalPreview=true#endif"), "미리 보기가 디버그 빌드에만 묶이지 않았다")
        let model = try String(contentsOf: root.appendingPathComponent("Sources/CheckMobileKit/App/MobileAppModel.swift"), encoding: .utf8)
            .filter { !$0.isWhitespace }
        #expect(model.contains("now.weeklyGoal.preview=env.weeklyGoalPreview"))
        let h = NowHarness()
        defer { h.tearDown() }
        #expect(!h.model.now.weeklyGoal.preview && !h.store.weeklyGoal.preview)
    }

    @Test("저장 직후 모습 — 정하면 켠 뒤 고르기 = 내 목표(켜졌으면 고리도) · 비우면 내 목표만 비움(다시 읽기가 맞춘다)")
    func applySaved() {
        let off = PersonalWeeklyGoal(enabled: false, goalHours: nil, effective: WeeklyGoalChoice(source: .group, hours: 30),
                                     effectiveWhenOn: WeeklyGoalChoice(source: .group, hours: 30))
        let savedOff = MobileWeeklyGoalStore.applySaved(off, hours: 20)
        #expect(savedOff.goalHours == 20 && savedOff.effectiveWhenOn == WeeklyGoalChoice(source: .personal, hours: 20) && savedOff.effective == off.effective)
        var on = off
        on.enabled = true
        #expect(MobileWeeklyGoalStore.applySaved(on, hours: 20).effective == WeeklyGoalChoice(source: .personal, hours: 20))
        var mine = on
        mine.goalHours = 20
        let cleared = MobileWeeklyGoalStore.applySaved(mine, hours: nil)
        #expect(cleared.goalHours == nil && cleared.effective == mine.effective)
    }
}
