@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · B47 · 대표 #d_Iw2EJUy9QWzH〕 잔디 자세히 — 날짜 칸을 누르면 값 막대가 한 단계 펼쳐져 그날 근무 구간.
/// 시각 + 저절로 끝난 까닭만(기기 이름 없음) · 들어올 때 접힘 · 누르면 펼침 · 다시 누르면 접힘 · ‹ › 는 펼침 그대로.
/// 서버 그대로 — `auto_closed_reason` 을 같은 GET 에서 더 읽고, 칸이 없는 응답(옛 서버)은 까닭 없이.
@MainActor
@Suite("1.0.27 — B47 잔디 날짜 칸 → 그날 근무 구간 · 까닭 · 펼침 규칙 · 옛 서버", .serialized)
struct V1027GrassSpansTests {
    static func row(_ start: String, _ end: String?, reason: String? = nil) -> WorkSessionRow {
        WorkSessionRow(id: UUID().uuidString, userId: "u1", startedAt: start, endedAt: end, durationSeconds: nil, autoClosedReason: reason)
    }

    static func kst(_ text: String) -> Date { WorkInsightsDate.parse(text)! }

    @Test("글: 'H:mm ~ H:mm'(24시간 · 앞 0 없음) · 진행 중 '~ 지금' · 화면 읽기 '부터 … 까지'")
    func rangeText() {
        let span = MeWorkSpan(start: Self.kst("2026-12-16T09:05:00+09:00"), end: Self.kst("2026-12-16T13:00:00+09:00"), autoClosedReason: nil)
        #expect(MeText.grassSpanRange(span) == "9:05 ~ 13:00")
        let open = MeWorkSpan(start: Self.kst("2026-12-16T13:40:00+09:00"), end: nil, autoClosedReason: nil)
        #expect(MeText.grassSpanRange(open) == "13:40 ~ 지금")
        #expect(MeText.grassSpanSpoken(span) == "9:05부터 13:00까지" && MeText.grassSpanSpoken(open) == "13:40부터 지금까지")
    }

    @Test("까닭: 다섯 낱말 · 모르는 낱말 '저절로 끝남' · 손으로 끝냄(nil · 빈칸)은 없음 · 대소문자 · 공백")
    func reasons() {
        #expect(MeText.grassSpanReason("sleep") == "잠자기로 자동 종료")
        #expect(MeText.grassSpanReason("away") == "자리 비움으로 자동 종료")
        #expect(MeText.grassSpanReason("long_session") == "장시간 미확인으로 자동 종료")
        #expect(MeText.grassSpanReason("abandoned") == "연결이 끊겨 자동 종료")
        #expect(MeText.grassSpanReason("phone_no_reply") == "확인 알림에 답이 없어 자동 종료")
        #expect(MeText.grassSpanReason(" AWAY ") == "자리 비움으로 자동 종료")
        #expect(MeText.grassSpanReason("server_sweep") == "저절로 끝남")
        #expect(MeText.grassSpanReason(nil) == nil && MeText.grassSpanReason("  ") == nil)
    }

    @Test("날마다 구간: 시작 순 · 끝나지 않은 행 · 길이 0 은 버림 · 자정을 넘긴 구간은 걸친 두 날 모두(실제 시각 그대로) · 진행 중은 '지금'")
    func byDay() throws {
        let now = Self.kst("2026-12-17T14:05:00+09:00")
        let rows = [
            Self.row("2026-12-16T14:00:00+09:00", "2026-12-16T18:00:00+09:00", reason: "away"),
            Self.row("2026-12-16T10:00:00+09:00", "2026-12-16T13:00:00+09:00"),
            Self.row("2026-12-16T23:00:00+09:00", "2026-12-17T01:30:00+09:00", reason: "sleep"),
            Self.row("2026-12-15T09:00:00+09:00", nil),
            Self.row("2026-12-15T09:00:00+09:00", "2026-12-15T09:00:00+09:00"),
            Self.row("2026-12-15T20:00:00+09:00", "2026-12-16T00:00:00+09:00", reason: ""),
        ]
        let map = MeWorkSpans.byDay(rows: rows, ongoingStart: Self.kst("2026-12-17T13:40:00+09:00"), now: now)
        let d15 = TeamWeeklyGoal.koreanDayStart(for: Self.kst("2026-12-15T12:00:00+09:00"))
        let d16 = TeamWeeklyGoal.koreanDayStart(for: Self.kst("2026-12-16T12:00:00+09:00"))
        let d17 = TeamWeeklyGoal.koreanDayStart(for: now)
        let day16 = try #require(map[d16])
        #expect(day16.map(MeText.grassSpanRange) == ["10:00 ~ 13:00", "14:00 ~ 18:00", "23:00 ~ 1:30"])
        #expect(day16.map { MeText.grassSpanReason($0.autoClosedReason) } == [nil, "자리 비움으로 자동 종료", "잠자기로 자동 종료"])
        let day17 = try #require(map[d17])
        #expect(day17.map(MeText.grassSpanRange) == ["23:00 ~ 1:30", "13:40 ~ 지금"])
        // 자정에 딱 끝난 구간은 다음 날에 넣지 않는다 · 빈 까닭은 손으로 끝낸 것.
        let day15 = try #require(map[d15])
        #expect(day15.count == 1 && day15[0].autoClosedReason == nil && MeText.grassSpanRange(day15[0]) == "20:00 ~ 0:00")
        #expect(map.keys.count == 3)
        // 진행 중 시작이 미래(시계 차)면 넣지 않는다.
        #expect(MeWorkSpans.byDay(rows: [], ongoingStart: now.addingTimeInterval(60), now: now).isEmpty)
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

    @Test("옛 서버: 응답에 auto_closed_reason 칸이 없으면 nil(디코드 안 깨짐) · 있으면 읽음 · 칸 없는 거절(42703)만 다시 묻기")
    func decodingOldServer() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let old = try decoder.decode([WorkSessionRow].self, from: Data(#"[{"id":"s1","user_id":"u1","started_at":"2026-12-16T01:00:00+00:00","ended_at":"2026-12-16T04:00:00+00:00","duration_seconds":10800}]"#.utf8))
        #expect(old.first?.autoClosedReason == nil)
        let new = try decoder.decode([WorkSessionRow].self, from: Data(#"[{"id":"s1","user_id":"u1","started_at":"2026-12-16T01:00:00+00:00","ended_at":"2026-12-16T04:00:00+00:00","duration_seconds":10800,"auto_closed_reason":"long_session"},{"id":"s2","user_id":"u1","started_at":"2026-12-16T05:00:00+00:00","ended_at":null,"duration_seconds":null,"auto_closed_reason":null}]"#.utf8))
        #expect(new.map(\.autoClosedReason) == ["long_session", nil])
        #expect(MeStore.isMissingAutoClosedReasonColumn(SupabaseWorkServiceError.authMessage("column work_sessions.auto_closed_reason does not exist")))
        #expect(!MeStore.isMissingAutoClosedReasonColumn(URLError(.notConnectedToInternet)))
        #expect(!MeStore.isMissingAutoClosedReasonColumn(SupabaseWorkServiceError.sessionExpired))
    }

    @Test("연결: 폰만 까닭 칸을 묻는다(맥 select 그대로) · 기록 결과에 구간 · 들어올 때 접힘 · 칸 누르면 tap · ‹ › 는 펼침을 안 건드림")
    func wiring() throws {
        let service = try IntegrationContractTests.code("Sources/CheckCore/SupabaseWorkService.swift").filter { !$0.isWhitespace }
        #expect(service.contains("includeAutoClosedReason:Bool=false"))
        #expect(service.contains("\"id,user_id,started_at,ended_at,duration_seconds,auto_closed_reason\":\"id,user_id,started_at,ended_at,duration_seconds\""))
        let records = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreRecords.swift").filter { !$0.isWhitespace }
        #expect(records.contains("includeAutoClosedReason:true"))
        #expect(records.contains("catchwhereSelf.isMissingAutoClosedReasonColumn(error)"))
        #expect(records.contains("spansByDay=MeWorkSpans.byDay(rows:input.rows,ongoingStart:input.ongoingStart,now:input.now)"))
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeGrassDetailView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("@StateprivatevarspansExpanded=false"))
        #expect(view.contains("selection=MeGrassSelection.latest(weeks:store.dailyGrid.weeks,dayCount:store.dailyGrid.days)spansExpanded=false"))
        #expect(view.contains("tap(ContributionCell(week:week,weekday:weekday))"))
        #expect(view.contains("Button{tap(cell)}"))
        #expect(view.contains("ifspansExpanded,letday=store.dailyGrid.date(week:cell.week,weekday:cell.weekday){spanList(store.workSpansByDay[day]??[])}"))
        #expect(view.contains("Button{ifletnext{selection=next}}"), "‹ › 가 펼침을 바꿨다")
        #expect(!view.lowercased().contains("device"), "기기 이름 · 종류를 보였다")
    }
}
