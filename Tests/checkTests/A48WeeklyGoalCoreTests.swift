import Foundation
import Testing
@testable import CheckCore

// A48 내 주간 목표 — 공용 몫(CheckCore `WeeklyGoalWire` · `WeeklyGoalRules` · `WeeklyGoalText`). 맥 · 아이폰이 같이 쓴다.
// 정본: 계약 `A48-personal-weekly-goal-contract.md` · 안드로이드 `android-v14-a48-done.md`.
// ★ 가장 중요한 줄: 스위치가 꺼진 동안(출시 빌드) 고리는 응답을 **쓰지 않는다**(`.current`) · 설정 줄이 없다.

/// 계약 '응답 꼴' 그대로 — 스위치 꺼짐 · 내 목표 30 · 지금은 그룹 50 · 켜면 내 목표 30.
private let a48OffWithGoal = """
{"status":"ok","enabled":false,"goal_hours":30,"goal_updated_at":"2026-12-07T14:39:53.812+00:00",
 "effective":{"source":"group","goal_hours":50,"team_id":"aaaaaaaa-0000-0000-0000-000000000001","team_name":"이름","name_hidden":false},
 "effective_when_on":{"source":"personal","goal_hours":30,"team_id":null,"team_name":null,"name_hidden":false},
 "groups":[{"team_id":"aaaaaaaa-0000-0000-0000-000000000001","name":"이름","name_hidden":false,"role":"owner","weekly_goal_hours":50,"joined_at":"2026-12-01T00:00:00+00:00"}],
 "week_start":"2026-12-07","week_seconds":3600,"today_seconds":600,"is_working":false,"working_since":null,"stale":false,
 "server_now":"2026-12-07T14:39:53.812+00:00"}
"""

@Suite("A48 공용 — 읽기 · 저장 본문 · 갈래")
struct A48WeeklyGoalCoreTests {
    @Test("읽기: 계약 응답 그대로 · 고른 그룹 있으면 p_team_id 하나 · 없으면 {}")
    func readsGoalAndBodies() async throws {
        let host = "a48-core-read.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, WeeklyGoalWire.readPath, a48OffWithGoal)
        let service = ServerThreeStub.service(host)
        let fetch = try await service.fetchMyWeeklyGoal(accessToken: "t", teamID: "AAAA-1")
        guard case let .loaded(goal) = fetch else { Issue.record("loaded 가 아니다: \(fetch)"); return }
        #expect(!goal.enabled)
        #expect(goal.goalHours == 30)
        #expect(goal.goalUpdatedAt != nil)
        #expect(goal.effective == WeeklyGoalChoice(source: .group, hours: 50, teamID: "aaaaaaaa-0000-0000-0000-000000000001", teamName: "이름"))
        #expect(goal.effectiveWhenOn == WeeklyGoalChoice(source: .personal, hours: 30))
        #expect(goal.groupCount == 1)
        _ = try await service.fetchMyWeeklyGoal(accessToken: "t", teamID: nil)
        _ = try await service.fetchMyWeeklyGoal(accessToken: "t", teamID: "  ")
        let log = ServerThreeStub.log(host)
        #expect(log.map(\.path) == Array(repeating: "/rest/v1/rpc/my_weekly_goal", count: 3))
        #expect(log[0].keys == ["p_team_id"])
        #expect(log[0].json?["p_team_id"] as? String == "AAAA-1")
        #expect(log[1].keys.isEmpty && String(decoding: log[1].body, as: UTF8.self) == "{}", "그룹이 없으면 빈 본문")
        #expect(log[2].keys.isEmpty, "빈칸 그룹 id 도 뺀다")
    }

    @Test("저장 본문: p_hours 키를 늘 싣는다 — 비우기는 JSON null")
    func setBodyAlwaysCarriesKey() async throws {
        let host = "a48-core-set.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, WeeklyGoalWire.setPath, #"{"status":"ok","goal_hours":42,"updated_at":"2026-12-07T14:39:53+00:00"}"#)
        ServerThreeStub.reply(host, WeeklyGoalWire.setPath, #"{"status":"ok","goal_hours":null,"updated_at":"2026-12-07T14:40:00+00:00"}"#)
        let service = ServerThreeStub.service(host)
        #expect(try await service.setMyWeeklyGoal(accessToken: "t", hours: 42) == .saved(hours: 42))
        #expect(try await service.setMyWeeklyGoal(accessToken: "t", hours: nil) == .saved(hours: nil))
        let log = ServerThreeStub.log(host)
        #expect(log.map(\.path) == ["/rest/v1/rpc/my_weekly_goal_set", "/rest/v1/rpc/my_weekly_goal_set"])
        #expect(log[0].keys == ["p_hours"] && log[0].json?["p_hours"] as? Int == 42)
        #expect(log[1].keys == ["p_hours"], "비우기도 키를 싣는다(빼면 PGRST202)")
        #expect(log[1].json?["p_hours"] is NSNull)
    }

    @Test("갈래: invalid · unauthorized · 모르는 status · 범위 밖 · 모르는 source · effective_when_on 없는 옛 응답")
    func branches() throws {
        let parse: (String) -> Date? = { _ in nil }
        #expect(WeeklyGoalWire.outcome(.init(status: "invalid", goalHours: nil, updatedAt: nil)) == .invalid)
        #expect(WeeklyGoalWire.outcome(.init(status: "unauthorized", goalHours: nil, updatedAt: nil)) == .unusable)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        func fetch(_ json: String) throws -> MyWeeklyGoalFetch {
            WeeklyGoalWire.fetch(try decoder.decode(MyWeeklyGoalResponse.self, from: Data(json.utf8)), parseDate: parse)
        }
        #expect(try fetch(#"{"status":"unauthorized"}"#) == .unusable)
        #expect(try fetch(#"{"status":"새값"}"#) == .unusable)
        guard case let .loaded(odd) = try fetch(#"{"status":"ok","enabled":true,"goal_hours":200,"effective":{"source":"robot","goal_hours":10}}"#)
        else { Issue.record("loaded 가 아니다"); return }
        #expect(odd.goalHours == nil, "범위 밖 내 목표는 없음으로")
        #expect(odd.effective == .none, "모르는 source 는 none")
        #expect(odd.effectiveWhenOn == .none, "칸이 없는 옛 응답은 지금 것과 같다")
        guard case let .loaded(outOfRange) = try fetch(#"{"status":"ok","enabled":true,"effective":{"source":"group","goal_hours":0}}"#)
        else { Issue.record("loaded 가 아니다"); return }
        #expect(outOfRange.effective.source == .group && outOfRange.effective.hours == nil)
    }

    @Test("되돌린 서버(404 PGRST202)는 던지고 '함수 없음'으로 접힌다")
    func missingFunctionThrows() async {
        let host = "a48-core-404.test"
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, WeeklyGoalWire.readPath, status: 404, ServerThreeStub.missingFunction)
        do {
            _ = try await ServerThreeStub.service(host).fetchMyWeeklyGoal(accessToken: "t", teamID: nil)
            Issue.record("던지지 않았다")
        } catch {
            #expect(ServerCapability.isMissingFunction(error))
        }
    }
}

@Suite("A48 공용 — 고리 판정 · 설정 줄 · 글(꺼짐이면 지금 그대로)")
struct A48WeeklyGoalRulesTests {
    private func goal(enabled: Bool, mine: Int? = 30, effective: WeeklyGoalChoice, whenOn: WeeklyGoalChoice) -> PersonalWeeklyGoal {
        PersonalWeeklyGoal(enabled: enabled, goalHours: mine, effective: effective, effectiveWhenOn: whenOn)
    }

    @Test("꺼짐 · 출시: 응답이 무엇이든 고리는 지금 규칙(.current) — 서버 effective 에 결함이 있어도")
    func switchedOffReleaseIsCurrent() {
        let off = goal(enabled: false, effective: .init(source: .none, hours: nil), whenOn: .init(source: .personal, hours: 30))
        #expect(WeeklyGoalRules.ringGoal(off, preview: false, groupGoalHours: 50) == .current)
        #expect(WeeklyGoalRules.ringGoal(nil, preview: false, groupGoalHours: 50) == .current)
        #expect(WeeklyGoalRules.ringGoal(nil, preview: true, groupGoalHours: 50) == .current, "못 받았으면 미리 보기도 지금 규칙")
        #expect(!WeeklyGoalRules.settingsRowShown(off, missing: false, preview: false))
        #expect(!WeeklyGoalRules.previewNoticeShown(off, preview: false))
    }

    @Test("꺼짐 · 디버그 미리 보기: effective_when_on 을 쓴다 · 설정 줄과 안내가 선다")
    func previewUsesWhenOn() {
        let off = goal(enabled: false, effective: .init(source: .group, hours: 50), whenOn: .init(source: .personal, hours: 30))
        #expect(WeeklyGoalRules.ringGoal(off, preview: true, groupGoalHours: 50) == .personal(hours: 30))
        #expect(WeeklyGoalRules.settingsRowShown(off, missing: false, preview: true))
        #expect(WeeklyGoalRules.previewNoticeShown(off, preview: true))
        #expect(!WeeklyGoalRules.settingsRowShown(off, missing: true, preview: true), "함수 없음이면 미리 보기도 숨김")
    }

    @Test("켜짐: personal → 내 목표 · group → 소속 값 우선 · 소속 모르면 응답 값 · none → 고리 없음")
    func switchedOn() {
        let personal = goal(enabled: true, effective: .init(source: .personal, hours: 30), whenOn: .init(source: .group, hours: 99))
        #expect(WeeklyGoalRules.ringGoal(personal, preview: false, groupGoalHours: 50) == .personal(hours: 30), "켜지면 effective 를 쓴다")
        let group = goal(enabled: true, mine: nil, effective: .init(source: .group, hours: 50), whenOn: .init(source: .group, hours: 50))
        #expect(WeeklyGoalRules.ringGoal(group, preview: false, groupGoalHours: 45) == .group(hours: 45), "그룹 연필로 막 고친 값이 먼저")
        #expect(WeeklyGoalRules.ringGoal(group, preview: false, groupGoalHours: nil) == .group(hours: 50))
        #expect(WeeklyGoalRules.ringGoal(group, preview: false, groupGoalHours: 0) == .group(hours: 50), "범위 밖 소속 값은 버린다")
        let none = goal(enabled: true, mine: nil, effective: .none, whenOn: .none)
        #expect(WeeklyGoalRules.ringGoal(none, preview: false, groupGoalHours: nil) == .none, "60 · 1 로 채우지 않는다")
        let brokenPersonal = goal(enabled: true, effective: .init(source: .personal, hours: nil), whenOn: .none)
        #expect(WeeklyGoalRules.ringGoal(brokenPersonal, preview: false, groupGoalHours: 50) == .none)
        #expect(WeeklyGoalRules.settingsRowShown(none, missing: false, preview: false))
        #expect(!WeeklyGoalRules.previewNoticeShown(none, preview: true), "켜졌으면 미리 보기 안내 없음")
    }

    @Test("고르개 처음 값 · 저장 가능 · 범위 자르기")
    func pickerRules() {
        let mine = goal(enabled: true, mine: 30, effective: .init(source: .personal, hours: 30), whenOn: .none)
        let groupOnly = goal(enabled: true, mine: nil, effective: .init(source: .group, hours: 50), whenOn: .none)
        let nothing = goal(enabled: true, mine: nil, effective: .none, whenOn: .none)
        #expect(WeeklyGoalRules.suggestedHours(mine) == 30)
        #expect(WeeklyGoalRules.suggestedHours(groupOnly) == 50)
        #expect(WeeklyGoalRules.suggestedHours(nothing) == 40)
        #expect(WeeklyGoalRules.suggestedHours(nil) == 40)
        #expect(!WeeklyGoalRules.canSave(30, goal: mine, saving: false), "같은 값은 저장 안 함")
        #expect(WeeklyGoalRules.canSave(31, goal: mine, saving: false))
        #expect(!WeeklyGoalRules.canSave(31, goal: mine, saving: true))
        #expect(!WeeklyGoalRules.canSave(0, goal: nothing, saving: false))
        #expect(!WeeklyGoalRules.canSave(169, goal: nothing, saving: false))
        #expect(WeeklyGoalRules.canSave(168, goal: nothing, saving: false))
        #expect(WeeklyGoalRules.clamped(0) == 1 && WeeklyGoalRules.clamped(500) == 168 && WeeklyGoalRules.clamped(40) == 40)
    }

    @Test("글(세 기기 같은 글)")
    func texts() {
        #expect(WeeklyGoalText.section == "주간 목표")
        #expect(WeeklyGoalText.row == "내 주간 목표")
        #expect(WeeklyGoalText.rowValue(30) == "주 30시간" && WeeklyGoalText.rowValue(nil) == "없음")
        #expect(WeeklyGoalText.description == "그룹 목표와 따로 한 주에 일할 시간을 정해요. 정하면 '지금' 탭 고리가 이 목표를 따라요. 다른 사람에게는 보이지 않아요.")
        #expect(WeeklyGoalText.noGoalLine == "지금은 내 목표가 없어요. 그룹 목표가 있으면 그 목표로 고리를 그려요.")
        #expect(WeeklyGoalText.saved == "저장했어요." && WeeklyGoalText.cleared == "내 목표를 없앴어요.")
        #expect(WeeklyGoalText.invalid == "1시간에서 168시간 사이로 정해 주세요.")
        #expect(WeeklyGoalText.failed == "목표를 저장하지 못했어요. 잠시 뒤 다시 해 주세요.")
        #expect(WeeklyGoalText.previewNotice == "디버그 빌드 미리 보기 — 서버 스위치가 꺼져 있어 사용자에게는 아직 안 보여요.")
        #expect(WeeklyGoalText.perWeek == "한 주에" && WeeklyGoalText.hours(30) == "30시간")
        #expect(WeeklyGoalText.save == "저장" && WeeklyGoalText.clear == "내 목표 없애기")
        #expect(WeeklyGoalText.personalCaption(30) == "내 목표 · 주 30시간")
    }
}
