import CheckCore
import Foundation

// 〔1.0.27 · B47 · 대표 #d_Iw2EJUy9QWzH〕 잔디 자세히 — 날짜 칸을 누르면 값 막대가 한 단계 펼쳐져 그날 근무 구간이 선다.
//
// 구간·글은 **맥과 같은 코어**를 쓴다(12-18 세 기기 맞춤 · 인계 .claude/b47-1218/HANDOFF-B47-phones.md):
// - 구간 = `WorkDailyGrid.segments(week:weekday:)` — 기록 계산(WorkInsightsComputation)이 잔디 칸과 함께 만든다.
//   자정을 넘긴 근무는 두 날 모두에 원래 시각으로, 진행 중은 끝이 nil.
// - 글 = `WorkDaySegmentText` — '09:12 – 12:40' · '22:10 – 다음 날 01:20' / '전날 22:10 – 01:20' · '09:05 – 지금' ·
//   까닭 네 가지(모르는 낱말·손으로 끝냄은 까닭 없음) · 여섯 넘으면 다섯 줄 + '외 N개'. 새 글을 만들지 않는다.
// 어느 기기였는지는 보이지 않는다(대표 답). 서버 그대로 — `work_sessions.auto_closed_reason` 을 내 근무 조회에서 함께 읽는다.

/// 펼친 칸의 한 줄: 보이는 글(시각) · 흐린 까닭 · 화면 읽기 글.
package struct MeGrassSpanLine: Equatable, Sendable {
    package let text: String
    package let note: String?
    package let spoken: String
}

extension MeText {
    /// 그날 구간 → 줄. 맥 `CheckMenuView.workDayDetailLines` 와 같은 규칙(넘치면 마지막 줄을 '외 N개'로 접는다).
    package static func grassSpanLines(_ segments: [WorkDaySegment], dayStart: Date) -> [MeGrassSpanLine] {
        guard !segments.isEmpty else { return [] }
        let limit = WorkDaySegmentText.maxLines
        let shown = segments.count > limit ? Array(segments.prefix(limit - 1)) : segments
        var lines = shown.map { segment -> MeGrassSpanLine in
            let range = WorkDaySegmentText.range(segment, dayStart: dayStart)
            return MeGrassSpanLine(text: range, note: segment.reason.map(WorkDaySegmentText.reason), spoken: grassSpanSpoken(range))
        }
        if segments.count > limit {
            let more = WorkDaySegmentText.overflow(segments.count - shown.count)
            lines.append(MeGrassSpanLine(text: more, note: nil, spoken: more))
        }
        return lines
    }

    /// 화면 읽기: '09:12 – 12:40' → '09:12부터 12:40까지'(줄표를 읽지 않게). 보이는 글은 그대로다.
    package static func grassSpanSpoken(_ range: String) -> String {
        guard let dash = range.range(of: " – ") else { return range }
        return "\(range[..<dash.lowerBound])부터 \(range[dash.upperBound...])까지"
    }
}

/// 〔1.0.27 · B47〕 날짜 칸 누름 → 펼침. 다른 칸(또는 처음)이면 펼치고, 이미 고른 칸을 다시 누르면 뒤집는다(접기 · 다시 펼치기).
/// ‹ › 와 들어올 때의 자동 선택은 이 규칙을 지나지 않는다(앞은 펼침 그대로, 뒤는 접힘).
package enum MeGrassSpanToggle {
    package static func expanded(afterTapping cell: ContributionCell, selection: ContributionCell?, expanded: Bool) -> Bool {
        cell == selection ? !expanded : true
    }
}
