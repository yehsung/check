@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · B47 · 대표 #d_Iw2EJUy9QWzH〕 잔디 자세히 — 날짜 칸을 누르면 값 막대가 한 단계 펼쳐져 그날 근무 구간.
/// 시각 + 저절로 끝난 까닭만(기기 이름 없음) · 들어올 때 접힘 · 누르면 펼침 · 다시 누르면 접힘 · ‹ › 는 펼침 그대로.
/// 서버 그대로 — 내 근무 조회가 `auto_closed_reason` 도 읽는다. 구간·글은 맥과 같은 코어(WorkDailyGrid.segments · WorkDaySegmentText · 12-18 세 기기 맞춤).
@MainActor
@Suite("1.0.27 — B47 잔디 날짜 칸 → 그날 근무 구간 · 맥과 같은 글 · 펼침 규칙", .serialized)
struct V1027GrassSpansTests {
    static func row(_ start: String, _ end: String?, reason: String? = nil) -> WorkSessionRow {
        WorkSessionRow(id: UUID().uuidString, userId: "u1", startedAt: start, endedAt: end, durationSeconds: nil, autoClosedReason: reason)
    }

    static func kst(_ text: String) -> Date { WorkInsightsDate.parse(text)! }

    /// 기록 계산(폰 MeRecordsOutput 과 같은 길)으로 잔디를 만들고, 그 날 칸의 줄을 맥 규칙으로 뽑는다.
    static func lines(_ rows: [WorkSessionRow], ongoingStart: Date? = nil, now: Date, day: String) throws -> [MeGrassSpanLine] {
        let grid = WorkInsightsComputation.build(rows: rows, now: now, goalSeconds: 0, ongoingStart: ongoingStart).dailyGrid
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: kst(day))
        let offset = try #require(TeamWeeklyGoal.kstCalendar.dateComponents([.day], from: grid.weekStart, to: dayStart).day)
        let (week, weekday) = (offset / 7, offset % 7)
        #expect(grid.date(week: week, weekday: weekday) == dayStart)
        return MeText.grassSpanLines(grid.segments(week: week, weekday: weekday), dayStart: dayStart)
    }

    @Test("글: 맥과 같은 코어 — '09:12 – 12:40'(두 자리 · en dash) · 자정 넘김 두 날 '다음 날'/'전날' · '– 지금' · 까닭은 흐린 글 · 화면 읽기 '부터 … 까지'")
    func lineText() throws {
        let now = Self.kst("2026-12-17T14:05:00+09:00")
        let rows = [
            Self.row("2026-12-16T14:00:00+09:00", "2026-12-16T18:00:00+09:00", reason: "away"),
            Self.row("2026-12-16T09:12:00+09:00", "2026-12-16T12:40:00+09:00"),
            Self.row("2026-12-16T23:00:00+09:00", "2026-12-17T01:30:00+09:00", reason: "sleep"),
            Self.row("2026-12-15T09:00:00+09:00", nil),
        ]
        let ongoing = Self.kst("2026-12-17T13:40:00+09:00")
        let d16 = try Self.lines(rows, ongoingStart: ongoing, now: now, day: "2026-12-16T12:00:00+09:00")
        #expect(d16.map(\.text) == ["09:12 – 12:40", "14:00 – 18:00", "23:00 – 다음 날 01:30"])
        #expect(d16.map(\.note) == [nil, "자리 비움으로 자동 종료", "잠자기로 자동 종료"])
        #expect(d16.map(\.spoken) == ["09:12부터 12:40까지", "14:00부터 18:00까지", "23:00부터 다음 날 01:30까지"])
        let d17 = try Self.lines(rows, ongoingStart: ongoing, now: now, day: "2026-12-17T12:00:00+09:00")
        #expect(d17.map(\.text) == ["전날 23:00 – 01:30", "13:40 – 지금"])
        #expect(d17.map(\.note) == ["잠자기로 자동 종료", nil])
        #expect(d17.last?.spoken == "13:40부터 지금까지")
        // 끝나지 않은 옛 행은 구간이 없다 · 근무 없는 날은 펼칠 것이 없다.
        #expect(try Self.lines(rows, now: now, day: "2026-12-15T12:00:00+09:00").isEmpty)
    }

    @Test("까닭: 네 가지만(코어 WorkDaySegmentText) · 모르는 낱말 · 빈 값 · 손으로 끝냄은 까닭 없음")
    func reasons() throws {
        let now = Self.kst("2026-12-17T14:05:00+09:00")
        let words: [String?] = ["away", "sleep", "long_session", "abandoned", "phone_no_reply", "server_sweep", "", nil]
        let rows = words.enumerated().map { i, word in
            Self.row(String(format: "2026-12-16T%02d:00:00+09:00", 8 + i), String(format: "2026-12-16T%02d:30:00+09:00", 8 + i), reason: word)
        }
        // 여덟 구간이라 다섯 줄 + '외 3개' — 앞 다섯 줄의 까닭만 본다.
        let lines = try Self.lines(rows, now: now, day: "2026-12-16T12:00:00+09:00")
        #expect(lines.prefix(5).map(\.note) == ["자리 비움으로 자동 종료", "잠자기로 자동 종료", "장시간 미확인으로 자동 종료", "연결이 끊겨 자동 종료", nil])
        let tail = (5..<8).map { i in Self.row(String(format: "2026-12-16T%02d:00:00+09:00", 8 + i), String(format: "2026-12-16T%02d:30:00+09:00", 8 + i), reason: words[i]) }
        #expect(try Self.lines(tail, now: now, day: "2026-12-16T12:00:00+09:00").map(\.note) == [nil, nil, nil])
    }

    @Test("넘침: 여섯까지는 다 보이고, 일곱부터 다섯 줄 + '외 N개'(맥 maxLines 6)")
    func overflow() throws {
        let now = Self.kst("2026-12-17T14:05:00+09:00")
        func rows(_ n: Int) -> [WorkSessionRow] {
            (0..<n).map { i in Self.row(String(format: "2026-12-16T%02d:00:00+09:00", 8 + i), String(format: "2026-12-16T%02d:20:00+09:00", 8 + i)) }
        }
        let six = try Self.lines(rows(6), now: now, day: "2026-12-16T12:00:00+09:00")
        #expect(six.count == 6 && !six.contains { $0.text.hasPrefix("외 ") })
        let seven = try Self.lines(rows(7), now: now, day: "2026-12-16T12:00:00+09:00")
        #expect(seven.map(\.text) == ["08:00 – 08:20", "09:00 – 09:20", "10:00 – 10:20", "11:00 – 11:20", "12:00 – 12:20", "외 2개"])
        #expect(seven.last?.note == nil && seven.last?.spoken == "외 2개")
        #expect(WorkDaySegmentText.maxLines == 6)
    }

    @Test("펼침 규칙: 처음 누르면 펼침 · 같은 칸 다시 누르면 접힘 · 또 누르면 펼침 · 다른 칸은 늘 펼침")
    func toggle() {
        let a = ContributionCell(week: 12, weekday: 2)
        let b = ContributionCell(week: 12, weekday: 3)
        #expect(MeGrassSpanToggle.expanded(afterTapping: a, selection: a, expanded: false))   // 들어올 때 자동 선택된 칸을 누름 → 펼침
        #expect(!MeGrassSpanToggle.expanded(afterTapping: a, selection: a, expanded: true))
        #expect(MeGrassSpanToggle.expanded(afterTapping: b, selection: a, expanded: true))
        #expect(MeGrassSpanToggle.expanded(afterTapping: b, selection: a, expanded: false))
        #expect(MeGrassSpanToggle.expanded(afterTapping: b, selection: nil, expanded: false))
    }

    @Test("응답 디코드: auto_closed_reason 칸이 없으면 nil(디코드 안 깨짐) · 있으면 읽음")
    func decoding() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let old = try decoder.decode([WorkSessionRow].self, from: Data(#"[{"id":"s1","user_id":"u1","started_at":"2026-12-16T01:00:00+00:00","ended_at":"2026-12-16T04:00:00+00:00","duration_seconds":10800}]"#.utf8))
        #expect(old.first?.autoClosedReason == nil)
        let new = try decoder.decode([WorkSessionRow].self, from: Data(#"[{"id":"s1","user_id":"u1","started_at":"2026-12-16T01:00:00+00:00","ended_at":"2026-12-16T04:00:00+00:00","duration_seconds":10800,"auto_closed_reason":"long_session"},{"id":"s2","user_id":"u1","started_at":"2026-12-16T05:00:00+00:00","ended_at":null,"duration_seconds":null,"auto_closed_reason":null}]"#.utf8))
        #expect(new.map(\.autoClosedReason) == ["long_session", nil])
    }

    @Test("연결: 내 근무 조회가 맥과 같은 select(까닭 포함) · 기록 잔디가 구간을 들고 · 들어올 때 접힘 · 칸 누르면 tap · ‹ › 는 펼침을 안 건드림")
    func wiring() throws {
        let service = try IntegrationContractTests.code("Sources/CheckCore/SupabaseWorkService.swift").filter { !$0.isWhitespace }
        #expect(service.contains("URLQueryItem(name:\"select\",value:\"id,user_id,started_at,ended_at,duration_seconds,auto_closed_reason\")"))
        #expect(!service.contains("includeAutoClosedReason"))
        let records = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreRecords.swift").filter { !$0.isWhitespace }
        #expect(records.contains("service.fetchMySessions(accessToken:session.accessToken,userID:session.userID,since:min(since,MeText.rhythmHistoryStart))"))
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeGrassDetailView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("@StateprivatevarspansExpanded=false"))
        #expect(view.contains("selection=MeGrassSelection.latest(weeks:store.dailyGrid.weeks,dayCount:store.dailyGrid.days)spansExpanded=false"))
        #expect(view.contains("tap(ContributionCell(week:week,weekday:weekday))"))
        #expect(view.contains("Button{tap(cell)}"))
        #expect(view.contains("ifspansExpanded,letday=store.dailyGrid.date(week:cell.week,weekday:cell.weekday){spanList(MeText.grassSpanLines(store.dailyGrid.segments(week:cell.week,weekday:cell.weekday),dayStart:day))}"))
        #expect(view.contains("Button{ifletnext{selection=next}}"), "‹ › 가 펼침을 바꿨다")
        #expect(!view.lowercased().contains("device"), "기기 이름 · 종류를 보였다")
    }
}
