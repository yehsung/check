import CheckCore
import Foundation

// 〔1.0.27 · B47 · 대표 #d_Iw2EJUy9QWzH〕 잔디 자세히 — 날짜 칸을 누르면 값 막대가 한 단계 펼쳐져 그날 근무 구간이 선다.
//
// 한 줄 = `10:00 ~ 13:00`(KST 24시간 · 앞 0 없음 — 13번 자동 종료 한 줄과 같은 시각 꼴) · 지금 근무 중이면 `13:40 ~ 지금`.
// 저절로 끝난 구간만 같은 줄 뒤에 까닭(13번 한 줄에서 시각만 뺀 말 — 끝 시각은 구간에 이미 있다). 손으로 끝낸 구간은 까닭 없음.
// 어느 기기였는지는 보이지 않는다(대표 답). 서버 그대로 — `work_sessions.auto_closed_reason` 을 같은 GET 에서 더 읽을 뿐이고,
// 칸이 없는 응답(옛 서버)은 까닭 없이 시각만 선다.
// 자정을 넘긴 구간은 걸친 날마다 실제 시작 ~ 끝 시각 그대로 한 줄씩 선다(자정에서 자르지 않는다 — '23:00 ~ 0:00' 은 없는 시각이다).

package struct MeWorkSpan: Equatable, Hashable, Sendable {
    package let start: Date
    /// nil = 지금 근무 중(진행 중 세션).
    package let end: Date?
    /// 서버 낱말 그대로(손으로 끝냈으면 nil).
    package let autoClosedReason: String?

    package init(start: Date, end: Date?, autoClosedReason: String?) {
        self.start = start
        self.end = end
        self.autoClosedReason = autoClosedReason
    }
}

package enum MeWorkSpans {
    /// 세션 행 + 진행 중 세션 시작 → KST 날(그날 0시)마다 구간(시작 순). 끝나지 않은 행 · 읽지 못한 행 · 길이 0 이하는 버린다
    /// (잔디 합계와 같은 행만 — `WorkInsightsDate.parseSessions` 와 같은 거름).
    package static func byDay(rows: [WorkSessionRow], ongoingStart: Date?, now: Date) -> [Date: [MeWorkSpan]] {
        var spans: [MeWorkSpan] = []
        spans.reserveCapacity(rows.count + 1)
        for row in rows {
            guard let endedText = row.endedAt,
                  let start = WorkInsightsDate.parse(row.startedAt),
                  let end = WorkInsightsDate.parse(endedText),
                  end > start else { continue }
            let reason = row.autoClosedReason?.trimmingCharacters(in: .whitespacesAndNewlines)
            spans.append(MeWorkSpan(start: start, end: end, autoClosedReason: (reason?.isEmpty ?? true) ? nil : reason))
        }
        if let ongoingStart, ongoingStart < now {
            spans.append(MeWorkSpan(start: ongoingStart, end: nil, autoClosedReason: nil))
        }
        let calendar = TeamWeeklyGoal.kstCalendar
        var result: [Date: [MeWorkSpan]] = [:]
        for span in spans {
            let last = span.end ?? now
            var day = TeamWeeklyGoal.koreanDayStart(for: span.start)
            // 걸친 날마다(끝이 정확히 자정이면 다음 날에는 넣지 않는다). 이상한 행이 끝없이 돌지 않게 400일에서 멈춘다.
            var guardDays = 0
            while day < last, guardDays < 400 {
                result[day, default: []].append(span)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day), next > day else { break }
                day = next
                guardDays += 1
            }
        }
        for key in result.keys {
            result[key]?.sort { $0.start == $1.start ? ($0.end ?? .distantFuture) < ($1.end ?? .distantFuture) : $0.start < $1.start }
        }
        return result
    }
}

extension MeText {
    /// 구간 한 줄 '10:00 ~ 13:00' · 진행 중 '13:40 ~ 지금'.
    package static func grassSpanRange(_ span: MeWorkSpan) -> String {
        "\(NowFormat.clockTime(span.start)) ~ \(span.end.map(NowFormat.clockTime) ?? grassSpanNow)"
    }

    package static let grassSpanNow = "지금"

    /// 화면 읽기 '10:00부터 13:00까지' · '13:40부터 지금까지'(물결표를 읽지 않게).
    package static func grassSpanSpoken(_ span: MeWorkSpan) -> String {
        "\(NowFormat.clockTime(span.start))부터 \(span.end.map(NowFormat.clockTime) ?? grassSpanNow)까지"
    }

    /// 저절로 끝난 까닭(13번 자동 종료 한 줄에서 시각만 뺀 말). 손으로 끝냈으면(nil · 빈 낱말) nil — 아무것도 안 붙인다.
    package static func grassSpanReason(_ raw: String?) -> String? {
        guard let word = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !word.isEmpty else { return nil }
        switch word {
        case "sleep": return "잠자기로 자동 종료"
        case "away": return "자리 비움으로 자동 종료"
        case "long_session": return "장시간 미확인으로 자동 종료"
        case "abandoned": return "연결이 끊겨 자동 종료"
        case "phone_no_reply": return "확인 알림에 답이 없어 자동 종료"
        default: return "저절로 끝남"
        }
    }
}

/// 〔1.0.27 · B47〕 날짜 칸 누름 → 펼침. 다른 칸(또는 처음)이면 펼치고, 이미 고른 칸을 다시 누르면 뒤집는다(접기 · 다시 펼치기).
/// ‹ › 와 들어올 때의 자동 선택은 이 규칙을 지나지 않는다(앞은 펼침 그대로, 뒤는 접힘).
package enum MeGrassSpanToggle {
    package static func expanded(afterTapping cell: ContributionCell, selection: ContributionCell?, expanded: Bool) -> Bool {
        cell == selection ? !expanded : true
    }
}
