@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit
@testable import CheckWidgetsKit

/// 〔1.0.27 · A10 · 대표 #d_nCq1boJMwepR〕 잠금 화면 위젯 — 새 위젯 없이 '내 오늘' 에 네모 · 동그라미 · 한 줄, '지금 근무 중' 에 동그라미.
/// 자료는 홈 위젯과 같은 스냅숏, 멈춤 · 낡음은 1.0.27 5번 규칙(`tickUntil` · 2시간 30분) 그대로. 그룹 수는 지금 탭에서 고른 그룹(teammate).
@MainActor
@Suite("1.0.27 — A10 잠금 화면 위젯: 값 · 글 · 낡음 '–' · 크기 연결", .serialized)
struct V1027LockWidgetTests {
    nonisolated static let now = MobileClock.demoInstant

    static func snapshot(me: WidgetSnapshot.Me?, teammates: Int, others: Int = 1, generatedAt: Date = now) -> WidgetSnapshot {
        var people: [WidgetSnapshot.WorkingPerson] = (0..<teammates).map {
            .init(name: "그룹\($0)", center: "seoul", teammate: true, startedAt: now.addingTimeInterval(-600))
        }
        people += (0..<others).map { .init(name: "남\($0)", center: "busan", teammate: false, startedAt: nil) }
        return WidgetSnapshot(generatedAt: generatedAt, me: me, working: people, todosPreview: [], characterID: "fox")
    }

    static let workingMe = WidgetSnapshot.Me(working: true, sessionStartedAt: now.addingTimeInterval(-4_350), todaySeconds: 4_290,
                                             weekSeconds: 89_280, goalHours: 40, status: .working)
    static let idleMe = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 13_320, weekSeconds: 89_280, goalHours: 40)
    static let personalMe = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 600, weekSeconds: 89_280, goalHours: 0,
                                              noGoal: true)

    @Test("글: 네모 첫 줄 '오늘 · 근무 중' / '오늘' · 셋째 줄 '이번 주 24.8/40시간' · 목표 없으면 '이번 주 24.8시간' · 한 줄 '오늘 1:12'")
    func texts() throws {
        #expect(AingLockText.header(ticking: true) == "오늘 · 근무 중" && AingLockText.header(ticking: false) == "오늘")
        let me = try #require(AingLockModel.me(snapshot: Self.snapshot(me: Self.workingMe, teammates: 0), at: Self.now))
        #expect(me.isTicking)
        #expect(AingLockText.week(me.weekCaption) == "이번 주 24.8/40시간")
        #expect(AingLockText.inline(me.todaySeconds) == "오늘 1:11")
        let later = try #require(AingLockModel.me(snapshot: Self.snapshot(me: Self.workingMe, teammates: 0), at: Self.now.addingTimeInterval(60)))
        #expect(AingLockText.inline(later.todaySeconds) == "오늘 1:12", "한 줄은 칸 시각만큼 흐른다")
        let personal = try #require(AingLockModel.me(snapshot: Self.snapshot(me: Self.personalMe, teammates: 0), at: Self.now))
        #expect(!personal.hasGoal && AingLockText.week(personal.weekCaption) == "이번 주 24.8시간")
        #expect(AingLockFormat.clock(0) == "0:00" && AingLockFormat.clock(36_000 + 300) == "10:05" && AingLockFormat.clock(-5) == "0:00")
        #expect(AingLockText.inline(nil) == "오늘 –")
        #expect(AingLockText.people(4) == "4명" && AingLockText.working == "근무 중" && AingLockText.weekUnit == "이번 주")
        #expect(AingLockText.goalSpoken(62) == "이번 주 목표 62%")
    }

    @Test("나를 못 그리는 때: 로그아웃 · 아직 모름 · 소속 없음 → nil(네모는 홈 위젯 글 · 동그라미 '–')")
    func meUnavailable() {
        #expect(AingLockModel.me(snapshot: nil, at: Self.now) == nil)
        #expect(AingLockModel.me(snapshot: Self.snapshot(me: nil, teammates: 2), at: Self.now) == nil)
        let noTeam = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 0, weekSeconds: 0, goalHours: 0)
        #expect(AingLockModel.me(snapshot: Self.snapshot(me: noTeam, teammates: 0), at: Self.now) == nil)
    }

    @Test("근무 중 수: 고른 그룹(teammate)만 · 나는 빼고 · 다른 그룹은 세지 않음 · 0명은 0")
    func groupCount() {
        #expect(AingLockModel.groupWorkingCount(snapshot: Self.snapshot(me: Self.idleMe, teammates: 4, others: 3), at: Self.now) == 4)
        #expect(AingLockModel.groupWorkingCount(snapshot: Self.snapshot(me: Self.workingMe, teammates: 0, others: 2), at: Self.now) == 0)
        #expect(AingLockText.workingSpoken(4) == "근무 중 4명")
    }

    @Test("근무 중 수 '–': 명단이 스냅숏 + 2시간 30분 지남(1.0.27 5번) · 그룹 없음 · 소속 없음 · 내 상태 모름 · 로그아웃")
    func groupCountUnknown() {
        let snap = Self.snapshot(me: Self.idleMe, teammates: 3)
        #expect(AingLockModel.groupWorkingCount(snapshot: snap, at: Self.now.addingTimeInterval(9_000 - 1)) == 3)
        #expect(AingLockModel.groupWorkingCount(snapshot: snap, at: Self.now.addingTimeInterval(9_000)) == nil, "낡은 명단을 지금 값처럼 보였다")
        #expect(AingLockModel.groupWorkingCount(snapshot: Self.snapshot(me: Self.personalMe, teammates: 0), at: Self.now) == nil)
        let noTeam = WidgetSnapshot.Me(working: false, sessionStartedAt: nil, todaySeconds: 0, weekSeconds: 0, goalHours: 0)
        #expect(AingLockModel.groupWorkingCount(snapshot: Self.snapshot(me: noTeam, teammates: 0), at: Self.now) == nil)
        #expect(AingLockModel.groupWorkingCount(snapshot: Self.snapshot(me: nil, teammates: 2), at: Self.now) == nil)
        #expect(AingLockModel.groupWorkingCount(snapshot: nil, at: Self.now) == nil)
        #expect(AingLockText.unknown == "–" && AingLockText.workingSpoken(nil) == "근무 중 인원 모름")
    }

    @Test("네모 시계는 멈춤 때(tickUntil · 2시간 30분)에서 선다 · 지난 뒤엔 세지 않음(머리 '오늘')")
    func rectangularStops() throws {
        let snap = Self.snapshot(me: Self.workingMe, teammates: 0)
        let before = try #require(AingLockModel.me(snapshot: snap, at: Self.now.addingTimeInterval(60)))
        #expect(before.timerEnd(at: Self.now.addingTimeInterval(60)) == Self.now.addingTimeInterval(9_000))
        let after = try #require(AingLockModel.me(snapshot: snap, at: Self.now.addingTimeInterval(10_000)))
        #expect(!after.isTicking && after.timerStart(at: Self.now.addingTimeInterval(10_000)) == nil)
        #expect(AingLockText.header(ticking: after.isTicking) == "오늘")
    }

    @Test("연결: '내 오늘' 에 네모 · 동그라미 · 한 줄, '지금 근무 중' 에 동그라미 · 새 위젯 kind 없음 · 잠금 화면은 배경색 없음 · 색 없는 단계만")
    func wiring() throws {
        let widgets = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingWidgets.swift").filter { !$0.isWhitespace }
        #expect(widgets.contains(".supportedFamilies([.systemSmall,.systemMedium,.accessoryCircular])"))
        #expect(widgets.contains(".supportedFamilies([.systemSmall,.accessoryRectangular,.accessoryCircular,.accessoryInline])"))
        #expect(widgets.contains("iffamily==.accessoryCircular{AingLockGroupWorkingCircular(entry:entry)"))
        #expect(widgets.contains("iffamily.isAingAccessory{AingLockMyTodayContent(entry:entry,family:family)"))
        #expect(widgets.contains("family.isAingAccessory?Color.clear:AingWidgetColors.background"))
        #expect(AingWidgetKind.all == ["AingWorkingNow", "AingMyToday", "AingTodos", "AingAILimits"])
        let lock = try IntegrationContractTests.code("Sources/CheckWidgetsKit/Widgets/AingLockScreenWidgets.swift").filter { !$0.isWhitespace }
        #expect(lock.contains("Text(timerInterval:start...end,countsDown:false)"))
        #expect(lock.contains(".gaugeStyle(.accessoryCircularCapacity)"))
        #expect(lock.contains("Image(systemName:\"person.2.fill\")"))
        #expect(!lock.contains("AingWidgetColors") && !lock.contains("AingWidgetPalette"), "잠금 화면에 색을 칠했다")
    }
}
