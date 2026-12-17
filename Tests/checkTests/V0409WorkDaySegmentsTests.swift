import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// B47 · 12-18 대표 #d_Iw2EJUy9QWzH "시각과 '저절로 끝남'까지만 보이기" — 내 기록 잔디 날짜 칸을 누르면 그날 근무 구간.
// 그림은 CHECK_B47_RENDER_DIR 이 있을 때만 남긴다: b47-before · b47-day · b47-midnight · b47-many.

private func kst(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    TeamWeeklyGoal.kstCalendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
}

private func iso(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f.string(from: date)
}

private func row(_ start: Date, _ end: Date, _ reason: String? = nil) -> WorkSessionRow {
    WorkSessionRow(id: UUID().uuidString, userId: "00000000-0000-0000-0000-000000000002",
                   startedAt: iso(start), endedAt: iso(end), durationSeconds: Int(end.timeIntervalSince(start)),
                   autoClosedReason: reason)
}

private let now = kst(2026, 12, 18, 15, 0)
private let ongoing = kst(2026, 12, 18, 9, 5)

/// 그림용 기록: 지난 12주는 평일마다 고른 근무, 이번 주는 B47 사례(사람이 끝냄 · 잠자기 · 자정 넘김 · 여러 번).
private func sampleRows() -> [WorkSessionRow] {
    var rows: [WorkSessionRow] = []
    let cal = TeamWeeklyGoal.kstCalendar
    for back in 4...84 {
        let day = cal.date(byAdding: .day, value: -back, to: kst(2026, 12, 18))!
        let weekday = cal.component(.weekday, from: day) // 1=일 … 7=토
        guard weekday != 1, weekday != 7 else { continue }
        let hours = [3, 5, 6, 8, 9, 4, 7][back % 7]
        let start = cal.date(byAdding: .hour, value: 9, to: day)!
        rows.append(row(start, start.addingTimeInterval(TimeInterval(hours * 3600))))
    }
    // 12-15(화): 사람이 끝낸 오전 + 잠자기로 끝난 오후
    rows.append(row(kst(2026, 12, 15, 9, 12), kst(2026, 12, 15, 12, 40)))
    rows.append(row(kst(2026, 12, 15, 13, 30), kst(2026, 12, 15, 18, 2), "sleep"))
    // 12-16(수) 밤 → 12-17(목) 새벽: 자리 비움으로 끝남
    rows.append(row(kst(2026, 12, 16, 10, 0), kst(2026, 12, 16, 16, 45)))
    rows.append(row(kst(2026, 12, 16, 22, 10), kst(2026, 12, 17, 1, 20), "away"))
    // 12-17(목): 짧게 여러 번(일곱) — 여섯째 줄이 '외 2개'로 접힌다
    let starts = [(9, 0), (10, 30), (11, 40), (13, 10), (14, 20), (15, 50), (17, 5)]
    for (i, s) in starts.enumerated() {
        let b = kst(2026, 12, 17, s.0, s.1)
        rows.append(row(b, b.addingTimeInterval(50 * 60), i == 3 ? "long_session" : (i == 6 ? "abandoned" : nil)))
    }
    return rows
}

private func grid() -> WorkDailyGrid {
    WorkInsightsComputation.build(rows: sampleRows(), now: now, goalSeconds: 40 * 3600, ongoingStart: ongoing).dailyGrid
}

private func cell(_ grid: WorkDailyGrid, _ date: Date) -> ContributionGridView.Cell {
    let offset = TeamWeeklyGoal.kstCalendar.dateComponents([.day], from: grid.weekStart, to: date).day!
    return .init(week: offset / 7, weekday: offset % 7)
}

@Test
func segmentsArePerDaySortedWithReasonsAndMidnightOnBothDays() {
    let g = grid()
    let tue = cell(g, kst(2026, 12, 15)), wed = cell(g, kst(2026, 12, 16)), thu = cell(g, kst(2026, 12, 17))
    let today = cell(g, kst(2026, 12, 18))
    let t = g.segments(week: tue.week, weekday: tue.weekday)
    #expect(t.count == 2)
    #expect(t[0].reason == nil && t[1].reason == .sleep)
    // 자정을 넘긴 근무는 두 날 모두에 원래 시각 그대로.
    #expect(g.segments(week: wed.week, weekday: wed.weekday).last?.start == kst(2026, 12, 16, 22, 10))
    #expect(g.segments(week: thu.week, weekday: thu.weekday).first?.start == kst(2026, 12, 16, 22, 10))
    #expect(g.segments(week: thu.week, weekday: thu.weekday).count == 8)
    // 오늘은 진행 중 근무(끝 없음).
    let s = g.segments(week: today.week, weekday: today.weekday)
    #expect(s.count == 1 && s[0].end == nil && s[0].start == ongoing)
    // 형이 어긋난 칸은 빈 배열.
    #expect(g.segments(week: 99, weekday: 0).isEmpty && WorkDailyGrid.empty.segments(week: 0, weekday: 0).isEmpty)
}

@Test
func segmentTextReadsPlainTimesAndShortReasons() {
    let day = kst(2026, 12, 16)
    #expect(WorkDaySegmentText.range(.init(start: kst(2026, 12, 16, 9, 12), end: kst(2026, 12, 16, 12, 40), reason: nil), dayStart: day) == "09:12 – 12:40")
    #expect(WorkDaySegmentText.range(.init(start: kst(2026, 12, 16, 22, 10), end: kst(2026, 12, 17, 1, 20), reason: .away), dayStart: day) == "22:10 – 다음 날 01:20")
    #expect(WorkDaySegmentText.range(.init(start: kst(2026, 12, 16, 22, 10), end: kst(2026, 12, 17, 1, 20), reason: .away), dayStart: kst(2026, 12, 17)) == "전날 22:10 – 01:20")
    #expect(WorkDaySegmentText.range(.init(start: kst(2026, 12, 18, 9, 5), end: nil, reason: nil), dayStart: kst(2026, 12, 18)) == "09:05 – 지금")
    #expect(WorkDaySegmentText.reason(.away) == "자리 비움으로 자동 종료")
    #expect(WorkDaySegmentText.reason(.sleep) == "잠자기로 자동 종료")
    #expect(WorkDaySegmentText.reason(.longSession) == "장시간 미확인으로 자동 종료")
    #expect(WorkDaySegmentText.reason(.abandoned) == "연결이 끊겨 자동 종료")
}

@MainActor
@Test
func detailLinesFoldOverflowAndSkipEmptyDays() {
    let g = grid()
    let thu = cell(g, kst(2026, 12, 17))
    let lines = InsightsPanel.workDayDetailLines(g, week: thu.week, weekday: thu.weekday)
    #expect(lines.count == WorkDaySegmentText.maxLines)
    #expect(lines.last == ContributionDetailLine(text: "외 3개"))
    #expect(lines.first == ContributionDetailLine(text: "전날 22:10 – 01:20", note: "자리 비움으로 자동 종료"))
    let sun = cell(g, kst(2026, 12, 13))
    #expect(InsightsPanel.workDayDetailLines(g, week: sun.week, weekday: sun.weekday).isEmpty)
}

@Test
func tapRuleOpensTogglesAndClosesOnEmpty() {
    let a = ContributionGridView.Cell(week: 3, weekday: 1), b = ContributionGridView.Cell(week: 4, weekday: 2)
    #expect(ContributionGridView.nextPinned(current: nil, tapped: a, hasDetail: true) == a)
    #expect(ContributionGridView.nextPinned(current: a, tapped: a, hasDetail: true) == nil)
    #expect(ContributionGridView.nextPinned(current: a, tapped: b, hasDetail: true) == b)
    #expect(ContributionGridView.nextPinned(current: a, tapped: b, hasDetail: false) == nil)
    #expect(ContributionGridView.nextPinned(current: a, tapped: nil, hasDetail: false) == nil)
}

@Test
func sessionsQueryAsksForTheAutoCloseReason() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CheckCore/SupabaseWorkService.swift")
    let source = try String(contentsOf: url, encoding: .utf8)
    #expect(source.contains("\"id,user_id,started_at,ended_at,duration_seconds,auto_closed_reason\""))
}

// MARK: - 그림

@MainActor
private func panel(_ g: WorkDailyGrid, pinned: ContributionGridView.Cell?) -> some View {
    let c = WorkInsightsComputation.build(rows: sampleRows(), now: now, goalSeconds: 40 * 3600, ongoingStart: ongoing)
    return InsightsPanel(
        heatmap: c.heatmap, retro: c.retro, dailyGrid: g,
        initialPinnedGrassCell: pinned,
        rhythmWeeks: WorkRhythmWeeks.build(parsed: WorkInsightsDate.parseSessions(sampleRows()), now: now),
        rhythmOffset: 0, liveStart: ongoing, onRhythmOffset: { _ in }, rhythmNow: now,
        hasLoaded: true, extraChromeHeight: -5000, onBack: {}
    )
    .frame(width: 316)
    .fixedSize()
    .background(CheckTheme.background)
}

@MainActor
@Test
func rendersTheDayCardOnlyWhenPinned() throws {
    let g = grid()
    let shots: [(String, ContributionGridView.Cell?)] = [
        ("b47-before", nil),
        ("b47-day", cell(g, kst(2026, 12, 15))),
        ("b47-midnight", cell(g, kst(2026, 12, 16))),
        ("b47-many", cell(g, kst(2026, 12, 17))),
    ]
    var reps: [String: NSBitmapImageRep] = [:]
    for (name, pin) in shots {
        reps[name] = try #require(CheckRenderSettle.bitmap(panel(g, pinned: pin), scale: 2))
    }
    // 펼쳐도 패널 크기는 그대로(말풍선은 overlay — 내 기록 높이 예산이 흔들리지 않는다).
    for name in ["b47-day", "b47-midnight", "b47-many"] {
        #expect(reps[name]!.pixelsWide == reps["b47-before"]!.pixelsWide)
        #expect(reps[name]!.pixelsHigh == reps["b47-before"]!.pixelsHigh)
        #expect(reps[name]!.tiffRepresentation != reps["b47-before"]!.tiffRepresentation)
    }
    if let dir = ProcessInfo.processInfo.environment["CHECK_B47_RENDER_DIR"] {
        for (name, rep) in reps {
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
