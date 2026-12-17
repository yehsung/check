@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit
@testable import CheckWidgetsKit

/// 〔1.0.27 · 기능 조사 12-18 5번 · 대표 #d_MLDlyb896lxD '지금 하기'〕 홈 화면 위젯이 멈춘 시계나 이미 끝난 근무를 계속 보이지 않게.
/// 안드로이드와 같은 규칙: 시계는 스스로 흐르고, 폰이 연 근무는 다음 확인 시각 + 10분에서, 맥 · PC 근무는 마지막으로 받은 뒤 2시간 30분에서 멈춘다.
/// 멈춘 뒤에는 근무 줄 대신 '앱을 열면 새로 받아요'. 위젯은 망에서 받지 않는다 — 멈춤 때에 타임라인 칸을 끊고 그 뒤는 그 글로.
@MainActor
@Suite("1.0.27 — 위젯 멈춤 때: 폰 근무 확인 + 10분 · 맥/PC 2시간 30분 · 지난 뒤 '앱을 열면 새로 받아요' · 타임라인 칸", .serialized)
struct V1027WidgetStopTests {
    nonisolated static let now = MobileClock.demoInstant   // 14:05 KST

    static func working(tickUntil: Date? = nil, started: Bool = true) -> WidgetSnapshot.Me {
        .init(working: true, sessionStartedAt: started ? now.addingTimeInterval(-3_600) : nil, todaySeconds: 3_600, weekSeconds: 20_000,
              goalHours: 40, status: started ? .working : .disconnected, tickUntil: tickUntil)
    }

    @Test("맥 · PC(tickUntil 없음): 2시간 30분까지 세고 그 지점에서 멈춤 · 지난 뒤 isExpired · 표정은 '연결 끊김'과 같게")
    func macStopsAfterTwoAndHalfHours() {
        let me = Self.working()
        let before = AingWidgetMe(me: me, generatedAt: Self.now, at: Self.now.addingTimeInterval(9_000 - 60))
        #expect(before.isTicking && !before.isExpired && before.todaySeconds == 3_600 + 8_940)
        #expect(before.timerEnd(at: Self.now.addingTimeInterval(8_940)) == Self.now.addingTimeInterval(9_000), "시계 끝이 멈춤 때가 아니다")
        let after = AingWidgetMe(me: me, generatedAt: Self.now, at: Self.now.addingTimeInterval(9_000 + 3_600))
        #expect(!after.isTicking && after.isExpired)
        #expect(after.todaySeconds == 3_600 + 9_000 && after.weekSeconds == 20_000 + 9_000, "멈춤 때에서 서지 않았다")
        #expect(after.timerStart(at: Self.now.addingTimeInterval(12_600)) == nil)
        #expect(after.displayStatus == .disconnected && after.mood == AingWidgetMood(.disconnected))
        // 근무 안 함은 멈춤 · 만료와 무관.
        let idle = AingWidgetMe(me: .init(working: false, sessionStartedAt: nil, todaySeconds: 10, weekSeconds: 10, goalHours: 40), generatedAt: Self.now,
                                at: Self.now.addingTimeInterval(20_000))
        #expect(!idle.isExpired && idle.displayStatus == .off)
    }

    @Test("폰이 연 근무(tickUntil = 다음 확인 + 10분): 그때까지 세고 멈춤 · 끊긴 세션(시작 시각 없음)도 그때 만료 · 이상한 값은 자름")
    func phoneStopsAtCheckPlusGrace() {
        let until = Self.now.addingTimeInterval(2 * 3_600 + 600)   // 다음 확인 2시간 뒤 + 10분
        let me = Self.working(tickUntil: until)
        #expect(AingWidgetMe(me: me, generatedAt: Self.now, at: until.addingTimeInterval(-1)).isTicking)
        let after = AingWidgetMe(me: me, generatedAt: Self.now, at: until.addingTimeInterval(60))
        #expect(!after.isTicking && after.isExpired && after.todaySeconds == 3_600 + 7_800)
        let lost = AingWidgetMe(me: Self.working(tickUntil: until, started: false), generatedAt: Self.now, at: until)
        #expect(lost.isExpired && !lost.isTicking && lost.todaySeconds == 3_600)
        // 과거 값 → 스냅샷 시각, 아주 먼 값 → 12시간에서 자른다.
        #expect(AingWidgetMe.stopAt(me: Self.working(tickUntil: Self.now.addingTimeInterval(-60)), generatedAt: Self.now) == Self.now)
        #expect(AingWidgetMe.stopAt(me: Self.working(tickUntil: Self.now.addingTimeInterval(86_400)), generatedAt: Self.now)
                == Self.now.addingTimeInterval(12 * 3_600))
    }

    @Test("지금 근무 중 명단: 스냅샷 뒤 2시간 30분부터 낡음(명단 대신 '앱을 열면 새로 받아요')")
    func rosterStale() {
        #expect(!AingWidgetWorking.isStale(generatedAt: Self.now, at: Self.now.addingTimeInterval(9_000 - 1)))
        #expect(AingWidgetWorking.isStale(generatedAt: Self.now, at: Self.now.addingTimeInterval(9_000)))
        #expect(AingWidgetText.reopenToRefresh == "앱을 열면 새로 받아요")
    }

    @Test("타임라인: 1분 칸은 첫 멈춤 때 앞까지 · 멈춤 때마다 칸 하나(지평 밖이어도) · 지난 멈춤 때는 없음 · 멈춤이 없으면 지금 그대로")
    func timelineCutsAtStops() {
        let base = AingWidgetTimelinePlan.entryDates(now: Self.now)
        #expect(AingWidgetTimelinePlan.entryDates(now: Self.now, stops: []) == base)
        #expect(AingWidgetTimelinePlan.entryDates(now: Self.now, stops: [Self.now.addingTimeInterval(-60)]) == base)

        let soon = Self.now.addingTimeInterval(5 * 60 + 30)
        let far = Self.now.addingTimeInterval(9_000)
        let dates = AingWidgetTimelinePlan.entryDates(now: Self.now, stops: [far, soon])
        #expect(dates.first == Self.now && dates.contains(soon) && dates.contains(far))
        #expect(dates.filter { $0 > soon && $0 < far }.isEmpty, "첫 멈춤 뒤에도 1분 칸을 깔았다")
        #expect(dates == dates.sorted() && Set(dates).count == dates.count)

        var snapshot = WidgetSnapshot(generatedAt: Self.now)
        #expect(AingWidgetTimelinePlan.stopDates(snapshot: snapshot) == [Self.now.addingTimeInterval(9_000)])
        snapshot.me = Self.working(tickUntil: soon)
        #expect(Set(AingWidgetTimelinePlan.stopDates(snapshot: snapshot)) == [Self.now.addingTimeInterval(9_000), soon])
        #expect(AingWidgetTimelinePlan.stopDates(snapshot: nil).isEmpty)
    }

    @Test("스냅샷: tickUntil 은 더하기만(옛 파일은 nil · 모양이 틀리면 nil · 되읽기 그대로)")
    func snapshotField() throws {
        var snapshot = WidgetSnapshot(generatedAt: Self.now)
        snapshot.me = Self.working(tickUntil: Self.now.addingTimeInterval(600))
        let data = try WidgetSnapshotCodec.encode(snapshot)
        #expect(WidgetSnapshotCodec.decode(data)?.me?.tickUntil == Self.now.addingTimeInterval(600))
        let text = String(decoding: data, as: UTF8.self)
        let old = text.replacingOccurrences(of: #","tickUntil":\d+"#, with: "", options: .regularExpression)
        #expect(old != text)
        #expect(WidgetSnapshotCodec.decode(Data(old.utf8))?.me?.tickUntil == nil)
        let odd = text.replacingOccurrences(of: #""tickUntil":\d+"#, with: #""tickUntil":"x""#, options: .regularExpression)
        let decoded = WidgetSnapshotCodec.decode(Data(odd.utf8))
        #expect(decoded?.me?.working == true && decoded?.me?.tickUntil == nil)
    }

    @Test("앱: 폰이 연 근무의 늦은 끝 = 다음 확인 시각 + 유예(없으면 10분) · 맥 · PC · 확인 시각 모름은 nil")
    func phoneSessionLatestEnd() {
        let check = Self.now.addingTimeInterval(7_200)
        #expect(NowPhoneSession(id: "s", origin: .phone, checkAt: check).latestEnd == check.addingTimeInterval(600))
        #expect(NowPhoneSession(id: "s", origin: .phone, checkAt: check, graceSeconds: 300).latestEnd == check.addingTimeInterval(300))
        #expect(NowPhoneSession(id: "s", origin: .mac, checkAt: check).latestEnd == nil)
        #expect(NowPhoneSession(id: "s", origin: .phone).latestEnd == nil)
    }

    @Test("앱 → 위젯: 폰이 연 근무 중이면 스냅샷에 tickUntil(확인 + 유예) · 근무 안 함이면 nil")
    func appWritesTickUntil() async throws {
        let h = NowHarness()
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_touch", .json(NowPhoneWorkTests.touchPhone))   // check_at 07:35Z · grace 600 · S1 phone
        h.server.override("work_sessions.active", .json(#"[{"id":"S1","user_id":"u-me","started_at":"2026-09-17T01:20:00Z","ended_at":null}]"#))
        await h.launch()
        await h.activate()
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(h.store.isMyWorkOpen && h.store.phoneSession?.origin == .phone)
        h.store.refresh()
        await h.settle()
        let me = try #require(h.model.widgetSnapshots.current?.me)
        let check = try #require(NowStore.parseServerDate("2026-09-17T07:35:00+00:00"))
        #expect(me.tickUntil == check.addingTimeInterval(600), "\(String(describing: me.tickUntil))")
    }

    @Test("소스 계약: 타임라인이 멈춤 때로 칸을 깐다 · 내 오늘은 만료면 '앱을 열면 새로 받아요' · 시계 끝 = 멈춤 때 · 명단도 낡으면 그 글")
    func wiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgets.swift").filter { !$0.isWhitespace }
        #expect(code.contains("AingWidgetTimelinePlan.entryDates(now:now,stops:stops)"))
        #expect(code.contains("ifme.isExpired{Text(AingWidgetText.reopenToRefresh)"))
        #expect(code.contains("me.timerEnd(at:entry.date)"))
        #expect(code.contains("ifAingWidgetWorking.isStale(generatedAt:snapshot.generatedAt,at:entry.date)"))
    }
}
