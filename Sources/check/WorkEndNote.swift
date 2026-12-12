import CheckCore
import Foundation

// 맥 셋째 판(인계 §4-3-1 2 · §9) — 근무가 저절로 끝난 까닭을 다음 근무 시작까지 붙잡아 두는 값.
// 그리는 자리는 팝오버 큰 시간의 말풍선(`CheckMenuView` `TodayTimerText`). 채우는 곳: `WorkTimerStore.autoStop`(잠자기 · 자리 비움 ·
// 장시간 미확인 · 서버 정정) · `WorkTimerStoreSync`(연결 끊김 · 다른 기기에서 끝남). 지우는 곳: `start` · `stop`.

// MARK: - 근무가 왜 끝났나(시간 말풍선)

/// 근무가 저절로 끝난 까닭 한 줄(인계 §4-3-1 2 · §9). 늘 보이는 글이 아니라 **큰 시간에 마우스를 올리면** 뜨고,
/// 다음 근무 시작까지 남는다. 예전엔 아래 줄 `syncMessage` 에 30초 떴다 사라졌다.
///
/// 5분 이어 가기 판정(`lastAutoClosed*` · `clearRecentAutoCloseResume`)과 **다른 값**이다 — 그쪽은 이어 가기 창이 지나면
/// 지워지지만 이 글은 다음 근무 시작까지 남아야 해서 따로 붙잡아 둔다(자동 종료 · 5분 이어 가기 동작은 그대로).
struct WorkEndNote: Equatable {
    enum Cause: Equatable {
        case sleep, away, longSession, abandoned, elsewhere
    }

    let cause: Cause
    /// 근무가 끝난 시각(말풍선의 '14:02').
    let endedAt: Date

    init(cause: Cause, endedAt: Date) {
        self.cause = cause
        self.endedAt = endedAt
    }

    init(reason: AutoCloseReason, endedAt: Date) {
        switch reason {
        case .sleep: self.init(cause: .sleep, endedAt: endedAt)
        case .away: self.init(cause: .away, endedAt: endedAt)
        case .longSession: self.init(cause: .longSession, endedAt: endedAt)
        case .abandoned: self.init(cause: .abandoned, endedAt: endedAt)
        }
    }

    /// 큰 시간 말풍선(근무 중이거나 까닭이 없으면 빈 글 — `checkTooltip` 은 빈 글에 말풍선을 안 붙인다).
    @MainActor
    static func timerTooltip(_ store: WorkTimerStore, timeZone: TimeZone = .current) -> String {
        guard !store.snapshot.isWorking, let note = store.lastWorkEndNote else { return "" }
        return note.text(timeZone: timeZone)
    }

    /// 말풍선 글. 시안: '잠자기로 14:02에 자동 종료됐어요'.
    func text(timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: endedAt)
        switch cause {
        case .sleep: return "잠자기로 \(time)에 자동 종료됐어요"
        case .away: return "자리 비움으로 \(time)에 자동 종료됐어요"
        case .longSession: return "장시간 미확인으로 \(time)에 자동 종료됐어요"
        case .abandoned: return "연결이 끊겨 \(time)에 자동 종료됐어요"
        case .elsewhere: return "다른 기기에서 \(time)에 근무를 끝냈어요"
        }
    }
}
