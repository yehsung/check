@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.27 · A11 · 대표 #d_tovf0RgIypgx · 서버 계약 A11-focus-schedule-contract〕 집중 모드 시간 정해 두기.
// 설정 집중 모드 줄 아래 '시간 정해 두기' 줄(스위치 `focus_schedule_on` 켜짐일 때만) · 정하는 화면 · 예약으로 켜지면 집중 줄 설명 자리 한 줄.
// 켜고 끄는 길은 그대로(`set_focus_mode`) — 앱은 `my_focus_schedule` · `set_focus_schedule` 만 더 부른다.

private enum FsFx {
    static let boot = MobileStubResponse.json(#"{"status":"ok","mode":"group","server_bundle":9}"#)
    static let okDetail = #"{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":true,"by_schedule":true,"until":"2026-09-17T22:00:00+00:00","server_now":"2026-09-17T05:05:00+00:00"}"#
    static let okNone = #"{"status":"ok","schedule":null,"focus_mode":false,"by_schedule":false,"until":null}"#
    static func json(_ text: String) -> @Sendable (MobileStubRequest) -> MobileStubResponse? { { _ in .json(text) } }
}

@MainActor
private func fsHarness(myFocus: Bool = false, schedule: (@Sendable (MobileStubRequest) -> MobileStubResponse?)?,
                       set: (@Sendable (MobileStubRequest) -> MobileStubResponse?)? = nil) async -> MessagesHarness {
    let h = await MessagesHarness.make { server in
        server.override("app_bootstrap") { _ in FsFx.boot }
        server.setMyFocus(.json(#"[{"focus_mode":\#(myFocus)}]"#))
        if let schedule { server.override("my_focus_schedule", schedule) }
        if let set { server.override("set_focus_schedule", set) }
    }
    _ = await h.model.session.refreshBootstrap()?.value
    await h.settle()
    return h
}

private func fsBody(_ text: String) -> [String: Any] {
    ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
}

@Suite("1.0.27 — A11 집중 모드 시간 정해 두기: 글 · 규칙")
struct V1027FocusScheduleRuleTests {
    @Test("글: 인계 문서 그대로")
    func texts() {
        #expect(FocusScheduleText.row == "시간 정해 두기")
        #expect(FocusScheduleText.off == "꺼짐")
        #expect(FocusScheduleText.description == "정한 시간이 되면 집중 모드가 저절로 켜지고, 끝나면 꺼져요. 한국 시각 기준이에요.")
        #expect(FocusScheduleText.start == "시작" && FocusScheduleText.end == "끝" && FocusScheduleText.days == "요일")
        #expect(FocusScheduleText.nextDay == "다음 날")
        #expect(FocusScheduleText.manualNote == "정한 시간 중에 손으로 끄면, 그 시간이 끝날 때까지 다시 켜지지 않아요.")
        #expect(FocusScheduleText.save == "저장" && FocusScheduleText.turnOff == "정한 시간 끄기")
        #expect(FocusScheduleRules.weekdays == ["월", "화", "수", "목", "금", "토", "일"])
        #expect(FocusScheduleText.weekdaySpoken(0) == "월요일" && FocusScheduleText.weekdaySpoken(6) == "일요일")
    }

    @Test("줄 값: '평일 22:00 ~ 7:00' · 매일 · 주말 · '월 · 수 · 금' · 예약 없음 · 꺼 둠 · 요일 0 은 '꺼짐'")
    func summary() {
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true)) == "평일 22:00 ~ 7:00")
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 540, endMin: 1080, days: 127, enabled: true)) == "매일 9:00 ~ 18:00")
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 0, endMin: 65, days: 96, enabled: true)) == "주말 0:00 ~ 1:05")
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 1320, endMin: 420, days: 1 | 4 | 16, enabled: true)) == "월 · 수 · 금 22:00 ~ 7:00")
        #expect(FocusScheduleText.summary(nil) == "꺼짐")
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: false)) == "꺼짐")
        #expect(FocusScheduleText.summary(FocusSchedule(startMin: 1320, endMin: 420, days: 0, enabled: true)) == "꺼짐")
    }

    @Test("규칙: 요일 비트(월=1 … 일=64) · 자정 넘김 '다음 날' · 저장 막음(요일 없음 · 시작 = 끝) · 한국 시각 분")
    func rules() {
        #expect(FocusScheduleRules.bit(0) == 1 && FocusScheduleRules.bit(6) == 64)
        #expect(FocusScheduleRules.toggled(31, 4) == 15 && FocusScheduleRules.toggled(15, 6) == 79)
        #expect(FocusScheduleRules.contains(31, 0) && !FocusScheduleRules.contains(31, 5))
        #expect(FocusScheduleRules.crossesMidnight(startMin: 1320, endMin: 420))
        #expect(!FocusScheduleRules.crossesMidnight(startMin: 540, endMin: 1080))
        #expect(FocusScheduleRules.canSave(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true)))
        #expect(!FocusScheduleRules.canSave(FocusSchedule(startMin: 1320, endMin: 420, days: 0, enabled: true)))
        #expect(!FocusScheduleRules.canSave(FocusSchedule(startMin: 600, endMin: 600, days: 31, enabled: true)))
        #expect(FocusScheduleRules.suggested == FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
        // 고르개 Date ↔ 한국 시각 분(기기 시간대와 상관없이).
        let date = FocusScheduleRules.date(minute: 1320, reference: MobileClock.demoInstant)
        #expect(FocusScheduleRules.minuteOfDay(date) == 1320)
        #expect(FocusScheduleRules.minuteOfDay(MobileClock.demoInstant) == 14 * 60 + 5)
        #expect(FocusScheduleText.onBySchedule(until: ServerInstant(raw: "2026-12-18T22:00:00+00:00").date!) == "정한 시간이라 7:00까지 켜져 있어요")
    }

    @Test("응답 읽기: 모르는 status · 이상한 예약 칸 · 시각 칸은 그 칸만 nil(응답 전체를 버리지 않는다)")
    func decodingIsLenient() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let ok = try decoder.decode(FocusScheduleResponse.self, from: Data(FsFx.okDetail.utf8))
        #expect(ok.status == .ok && ok.schedule == FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
        #expect(ok.bySchedule == true && ok.focusMode == true && ok.until?.date != nil)
        let odd = try decoder.decode(FocusScheduleResponse.self, from: Data(#"{"status":"brand_new","schedule":{"start_min":"x"},"until":5}"#.utf8))
        #expect(odd.status?.rawValue == "brand_new" && odd.schedule == nil && odd.until == nil)
        let invalid = try decoder.decode(FocusScheduleResponse.self, from: Data(#"{"status":"invalid","field":"p_days"}"#.utf8))
        #expect(invalid.status == .invalid && invalid.field == "p_days")
    }
}

@MainActor
@Suite("1.0.27 — A11 집중 모드 시간 정해 두기: 스토어 · 서버 · 배선", .serialized)
struct V1027FocusScheduleStoreTests {
    @Test("줄 세우기: 설정을 열면 my_focus_schedule 한 번 — ok 면 줄 · not_enabled · 함수 없음 · unauthorized · 모르는 답은 숨김")
    func availability() async {
        for (responder, shows) in [
            (FsFx.json(FsFx.okNone), true),
            (FsFx.json(#"{"status":"not_enabled"}"#), false),
            (FsFx.json(#"{"status":"unauthorized"}"#), false),
            (FsFx.json(#"{"status":"brand_new"}"#), false),
            (nil, false),
        ] as [((@Sendable (MobileStubRequest) -> MobileStubResponse?)?, Bool)] {
            let h = await fsHarness(schedule: responder)
            defer { h.tearDown() }
            #expect(h.store.focusScheduleAvailable == nil, "설정을 열기 전에 물었다")
            #expect(h.count("my_focus_schedule") == 0)
            h.store.focusSettingsDidAppear()
            await h.settle()
            #expect(h.count("my_focus_schedule") == 1)
            #expect((h.store.focusScheduleAvailable == true) == shows)
            #expect(h.store.focusSchedule == nil)
            #expect(h.count("set_focus_mode") == 0 && h.count("set_focus_schedule") == 0)
        }
    }

    @Test("예약으로 켜짐: 집중 줄 설명 '정한 시간이라 7:00까지 켜져 있어요' · 끝이 지났거나 손으로 켰으면 지금 설명 · 집중 값도 들인다")
    func detailWhenOnBySchedule() async {
        let h = await fsHarness(myFocus: false, schedule: FsFx.json(FsFx.okDetail))
        defer { h.tearDown() }
        h.store.focusSettingsDidAppear()
        await h.settle()
        #expect(h.store.focusScheduleAvailable == true)
        #expect(h.store.focusSchedule == FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
        #expect(h.store.myFocusMode == true)
        let now = MobileClock.demoInstant
        #expect(h.store.focusScheduleDetail(now: now) == "정한 시간이라 7:00까지 켜져 있어요")
        #expect(h.store.focusScheduleDetail(now: ServerInstant(raw: "2026-09-17T22:00:01+00:00").date!) == nil, "끝이 지났는데 그대로")
        h.server.override("my_focus_schedule", FsFx.json(#"{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":true,"by_schedule":false,"until":null}"#))
        h.store.refreshFocusSchedule()
        await h.settle()
        #expect(h.store.focusScheduleDetail(now: now) == nil, "손으로 켠 집중에 예약 한 줄")
    }

    @Test("저장: 본문 {p_start_min · p_end_min · p_days · p_enabled} · ok 면 줄 값이 바뀜 · 끄기는 값 남기고 p_enabled=false")
    func saveOK() async {
        let h = await fsHarness(schedule: FsFx.json(FsFx.okNone),
                                set: { request in
                                    let body = fsBody(request.bodyText)
                                    let enabled = (body["p_enabled"] as? Bool) ?? true
                                    let start = (body["p_start_min"] as? Int) ?? 0, end = (body["p_end_min"] as? Int) ?? 0, days = (body["p_days"] as? Int) ?? 0
                                    return .json(#"{"status":"ok","schedule":{"start_min":\#(start),"end_min":\#(end),"days":\#(days),"enabled":\#(enabled)},"focus_mode":false,"by_schedule":false,"until":null}"#)
                                })
        defer { h.tearDown() }
        h.store.focusSettingsDidAppear()
        await h.settle()
        let saved = await h.store.saveFocusSchedule(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
        #expect(saved)
        let body = fsBody(h.bodies("set_focus_schedule").last ?? "")
        #expect(body["p_start_min"] as? Int == 1320 && body["p_end_min"] as? Int == 420 && body["p_days"] as? Int == 31 && body["p_enabled"] as? Bool == true)
        #expect(FocusScheduleText.summary(h.store.focusSchedule) == "평일 22:00 ~ 7:00")
        #expect(!h.store.isSavingFocusSchedule && h.store.focusScheduleNotice == nil)
        let off = await h.store.saveFocusSchedule(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: false))
        #expect(off)
        let offBody = fsBody(h.bodies("set_focus_schedule").last ?? "")
        #expect(offBody["p_enabled"] as? Bool == false && offBody["p_start_min"] as? Int == 1320)
        #expect(FocusScheduleText.summary(h.store.focusSchedule) == "꺼짐")
        #expect(!h.requests.contains { $0.path == "/rest/v1/profiles" && $0.method != "GET" }, "profiles 를 썼다")
        h.expectNoForbiddenCalls()
    }

    @Test("저장 거절 · 실패: invalid(p_days → 요일 한 줄 · 그 밖 → 시작 끝 한 줄) · 망 실패 · unauthorized · 모르는 답 → 일반 한 줄 · not_enabled → 줄 숨김")
    func saveFailures() async {
        let cases: [(MobileStubResponse, String?, Bool)] = [
            (.json(#"{"status":"invalid","field":"p_days"}"#), FocusScheduleText.noDays, true),
            (.json(#"{"status":"invalid","field":"p_end_min"}"#), FocusScheduleText.invalid, true),
            (.networkFailure(), FocusScheduleText.saveFailed, true),
            (.json(#"{"status":"unauthorized"}"#), FocusScheduleText.saveFailed, true),
            (.json(#"{"status":"brand_new"}"#), FocusScheduleText.saveFailed, true),
            (.json(#"{"status":"not_enabled"}"#), nil, false),
        ]
        for (response, notice, stillShown) in cases {
            let h = await fsHarness(schedule: FsFx.json(FsFx.okNone), set: { _ in response })
            defer { h.tearDown() }
            h.store.focusSettingsDidAppear()
            await h.settle()
            let saved = await h.store.saveFocusSchedule(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
            #expect(!saved)
            #expect(h.store.focusScheduleNotice == notice)
            #expect((h.store.focusScheduleAvailable == true) == stillShown)
            h.store.focusScheduleDidDisappear()
            #expect(h.store.focusScheduleNotice == nil)
        }
    }

    @Test("저장 막음: 요일 없음 · 시작 = 끝은 요청 0 · 줄이 없으면(스위치 꺼짐) 요청 0")
    func saveGuards() async {
        let h = await fsHarness(schedule: FsFx.json(FsFx.okNone), set: FsFx.json(FsFx.okNone))
        defer { h.tearDown() }
        let early = await h.store.saveFocusSchedule(FocusSchedule(startMin: 1320, endMin: 420, days: 31, enabled: true))
        #expect(!early, "줄도 없는데 저장")
        h.store.focusSettingsDidAppear()
        await h.settle()
        let noDays = await h.store.saveFocusSchedule(FocusSchedule(startMin: 1320, endMin: 420, days: 0, enabled: true))
        #expect(!noDays)
        #expect(h.store.focusScheduleNotice == FocusScheduleText.noDays)
        let same = await h.store.saveFocusSchedule(FocusSchedule(startMin: 600, endMin: 600, days: 31, enabled: true))
        #expect(!same)
        #expect(h.store.focusScheduleNotice == FocusScheduleText.invalid)
        #expect(h.count("set_focus_schedule") == 0)
    }

    @Test("집중을 손으로 켜고 끄면 예약을 다시 읽는다(줄 설명이 맞게) — 예약을 받는 서버일 때만")
    func toggleRereadsSchedule() async {
        let h = await fsHarness(schedule: FsFx.json(FsFx.okDetail))
        defer { h.tearDown() }
        h.server.override("set_focus_mode") { _ in .json(#"{"status":"ok","focus_mode":false}"#) }
        await h.store.setMyFocusMode(false)
        await h.settle()
        #expect(h.count("my_focus_schedule") == 0, "예약 줄을 모르는데 물었다")
        h.store.focusSettingsDidAppear()
        await h.settle()
        h.server.override("my_focus_schedule", FsFx.json(#"{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":false,"by_schedule":false,"until":null}"#))
        await h.store.setMyFocusMode(false)
        await h.settle()
        #expect(h.count("my_focus_schedule") == 2)
        #expect(h.store.focusScheduleUntil == nil && h.store.focusScheduleDetail(now: MobileClock.demoInstant) == nil)
    }

    @Test("로그아웃(reset): 예약 상태를 모두 비운다")
    func resetClears() async {
        let h = await fsHarness(schedule: FsFx.json(FsFx.okDetail))
        defer { h.tearDown() }
        h.store.focusSettingsDidAppear()
        await h.settle()
        #expect(h.store.focusScheduleAvailable == true)
        h.store.reset()
        #expect(h.store.focusScheduleAvailable == nil && h.store.focusSchedule == nil && h.store.focusScheduleUntil == nil)
    }

    @Test("실시간 focus_update 는 메시지 조회(drain) 대신 집중 다시 읽기 · 배선 소스 계약(설정 줄 · 화면 · 길)")
    func wiring() throws {
        #expect(MobileRealtimeRunner.isFocusUpdate(.transport(.broadcast(event: "focus_update"))))
        #expect(!MobileRealtimeRunner.isFocusUpdate(.transport(.broadcast(event: "message_reaction"))))
        let runner = try IntegrationContractTests.code("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift").filter { !$0.isWhitespace }
        #expect(runner.contains("ifchatUpdate||reaction||focusUpdate{effects.removeAll{$0==.drain}}"))
        #expect(runner.contains("iffocusUpdate{forhandlerinfocusUpdateHandlers.values{handler()}}"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("registrations.append(context.onFocusUpdate{[weakself]inself?.realtimeFocusUpdate()})"))
        let settings = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeSettingsView.swift").filter { !$0.isWhitespace }
        #expect(settings.contains("letshowsSchedule=messages.focusScheduleAvailable==true"))
        #expect(settings.contains("detail:messages.focusScheduleDetail(now:store.context.clock.now())??MessagesFocusText.settingsDetail"))
        #expect(settings.contains("ifshowsSchedule{focusScheduleRow(messages,dividerBelow:notice!=nil)}"))
        #expect(settings.contains("store.context.router.push(MeDestination.focusSchedule,on:.me)"))
        #expect(settings.contains("Text(FocusScheduleText.summary(messages.focusSchedule))"))
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("case.focusSchedule:ifletmessages=store.context.links.messages{MeFocusScheduleView(messages:messages)}"))
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeFocusScheduleView.swift").filter { !$0.isWhitespace }
        #expect(screen.contains(".environment(\\.timeZone,TeamWeeklyGoal.kstCalendar.timeZone)"))
        #expect(screen.contains("ifcrossesMidnight{Text(FocusScheduleText.nextDay)"))
        #expect(screen.contains(".disabled(!FocusScheduleRules.canSave(draft)||messages.isSavingFocusSchedule)"))
        #expect(screen.contains("ifletsaved=messages.focusSchedule,saved.enabled{AingButton(FocusScheduleText.turnOff"))
        // 지금 탭 '집중 중' 단추는 그대로(예약 한 줄은 설정 집중 줄에만).
        let nowViews = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesFocusToggleViews.swift").filter { !$0.isWhitespace }
        #expect(!nowViews.contains("focusScheduleDetail") && !nowViews.contains("FocusScheduleText"))
    }
}
