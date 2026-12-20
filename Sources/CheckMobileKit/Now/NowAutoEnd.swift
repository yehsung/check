import CheckCore
import Foundation

// 〔1.0.27 · 기능 조사 12-18 13번 · 대표 #d_MUNlmJyt8KUW '지금 하기'〕 근무가 저절로 끝났으면 지금 탭 근무 단추 아래 한 줄로 언제 · 왜.
//
// 서버 계약(정본): `.claude/server-13-autoend-1218/CONTRACT-last-auto-end.md` — `my_work_state()` 최상위 `last_auto_end`
//   = {"ended_at": timestamptz(+00:00), "reason": 낱말} 또는 null(근무 중 · 손으로 끝냄 · 되살림 · 12시간 넘음) · 옛 서버는 칸 없음.
// 글은 맥 0.4.8 `WorkEndNote` 와 같은 꼴 · 시각은 KST 24시간 'H:mm'(앞 0 없음 — '9:05에', 앱의 다른 시각 줄 `NowFormat.clockTime` 과 같게 ·
// 안드로이드 판 16 13c999ad9 와 같은 규칙 — 인계 HANDOFF-android-13-16-17).
//
// 자리 · 규칙(안드로이드와 같다)
// - 근무 단추 아래 안내 한 줄 자리(`NowWorkLines.notice`) · **근무 안 함일 때만** · 누를 것 없음.
// - 사라짐: 근무를 다시 시작하거나(근무 중이면 안 그림) 서버가 null 을 주면.
// - 폰이 짐작해 세우던 자리비움 마감 안내(`work_phone_touch` 의 last.reason = idle → `NowText.idleClosed`)와 같은 일을 두 번 말하지 않는다 —
//   서버 한 줄이 있으면 그 안내는 접고 서버 한 줄만 보인다(`NowStore.visibleWorkNotice`). 서버가 칸을 안 주는 동안(옛 서버)은 지금 그대로다.
// - 읽는 곳: 그룹이 없는 개인은 지금도 새로고침마다 `my_work_state` 를 읽는다(그 값의 칸). 그룹원은 지금 탭이 그룹 현황으로 근무를 알아
//   `my_work_state` 를 안 불렀다 — **근무 안 함일 때만** 한 번 읽는다(앞으로 올 때 · 근무가 끝난 것을 본 때 · 근무 확인 알림이 온 때).
//   60초 틱마다 읽지 않는다.
package enum NowAutoEndText {
    /// 서버 값 → 한 줄. 칸이 없거나 시각을 못 읽으면 nil(안 그림). 모르는 낱말 · 빈 낱말은 'H:mm에 근무가 저절로 끝났어요'.
    package static func line(_ end: MyLastAutoEnd?) -> String? {
        guard let end, let date = end.endedAt?.date else { return nil }
        let time = NowFormat.clockTime(date)
        switch end.reason?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "sleep": return "잠자기로 \(time)에 자동 종료됐어요"
        case "away": return "자리 비움으로 \(time)에 자동 종료됐어요"
        case "long_session": return "장시간 미확인으로 \(time)에 자동 종료됐어요"
        case "abandoned": return "연결이 끊겨 \(time)에 자동 종료됐어요"
        case "phone_no_reply": return "확인 알림에 답이 없어 \(time)에 자동 종료됐어요"
        default: return "\(time)에 근무가 저절로 끝났어요"
        }
    }
}

extension NowStore {
    /// 근무 단추 아래 자동 종료 한 줄(근무 중이면 nil — 방금 누른 시작 포함).
    package var autoEndLine: String? {
        guard !isMyWorkOpen else { return nil }
        return NowAutoEndText.line(lastAutoEnd)
    }

    /// group 모드 그룹원: 근무 안 함이고 아직 이번에 안 읽었으면 `my_work_state` 를 한 번 읽어 `last_auto_end` 만 받는다.
    /// 실패 · 함수 없음은 조용히(안내 한 줄에 넣지 않는다 — 받아 둔 값은 그대로). 개인은 새로고침 본 갈래가 이미 읽었다.
    func refreshAutoEndForGroupMember(stillCurrent: () -> Bool) async {
        if isMyWorkOpen {
            // 근무 중 — 지난 자동 종료는 끝난 이야기다. 다음에 근무가 끝나면 다시 읽는다.
            if lastAutoEnd != nil { lastAutoEnd = nil }
            autoEndNeedsFetch = true
            return
        }
        guard autoEndNeedsFetch else { return }
        let service = context.service
        do {
            let state = try await context.withMobileSessionRetry { session in
                try await service.fetchMyWorkState(accessToken: session.accessToken)
            }
            guard stillCurrent() else { return }
            autoEndNeedsFetch = false
            if lastAutoEnd != state?.lastAutoEnd { lastAutoEnd = state?.lastAutoEnd }
        } catch {
            guard stillCurrent() else { return }
            // 함수가 없는 서버(404)는 다시 묻지 않는다 — 이 세대 동안 이 줄은 없다.
            if MobileDeviceRPC.isMissingFunction(error) { autoEndNeedsFetch = false }
        }
    }
}
