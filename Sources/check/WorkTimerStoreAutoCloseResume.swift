import CheckCore
import Foundation

// MARK: - 저절로 끝난 근무를 [근무 시작]으로 30분 안에 이어 간다 (0.4.9)
//
// 대표 답(12-18, #d_cBpTuX3urbmI "지금 하기"): 맥에서 인터넷이 잠깐 끊기거나 뚜껑을 닫아 근무가 저절로 끝나도, 30분 안에 돌아와
// [근무 시작]을 누르면 새 근무를 열지 않고 끊기기 전 근무를 잇는다. 서버 그대로. 자동 종료를 끄는 스위치는 만들지 않는다
// (auto-end-not-user-toggle — 마감 조건은 하나도 바꾸지 않는다. 바뀌는 것은 마감 **뒤** [근무 시작]의 뜻뿐이다).
//
// 지금까지: 30분 자동 재개(resumeRecentlyClosedSession)를 부르는 곳은 넛지 자동 시작 하나였다 — '자동 근무 시작'을 끈 맥은
// 되살리기가 아예 없었고, 켠 맥도 돌아와 5분을 더 써야 했다. 그 전에 [근무 시작](팝오버 알약 · 단축키 — 둘 다 toggle → start)을
// 누르면 start() 가 재개 대상을 지우고 새 세션을 열어 끊긴 구간이 기록에서 빠졌다(운영 14일: 잠자기 16번 · 무신호 11번, 가운데값 14분).
//
// 이제: start() 가 5분 이어 가기(직접 끈 근무) 다음, 새 세션을 만들기 **전**에 아래 판정자를 본다. 되면 5분 이어 가기와 **같은 길**
// (`resumeQuickly` — 로컬은 누른 순간 이어 간 상태, 서버는 직렬 큐의 `.reopen`)로 그 세션을 다시 연다. 그 길을 쓰는 까닭:
//  · 순서: 잠자기 마감의 `.stop` 이 아직 큐에 있어도(깨어난 직후 와이파이가 안 붙었다) `.reopen` 이 그 **뒤에** 선다. 넛지의 큐 밖
//    왕복(resumeRecentlyClosedSession)을 [근무 시작]에 쓰면 되연 세션을 뒤이어 도착한 종료가 도로 닫는다.
//  · 사이 세션 검사: `.reopen` 은 그 마감(ended_at) 뒤의 내 다른 세션을 먼저 본다 — 기존 30분 재개와 **같은 조회**
//    (fetchMyOverlappingSessions since ended_at). 닫힌 것이 있으면(폰에서 켰다 끔) 누른 시각으로 새 근무, 열린 것이 있으면
//    (지금 폰 · 다른 맥이 근무 중) 로컬만 내리고 흡수가 그 근무를 받아 온다.
//  · 되열지 못해도 [근무 시작]은 먹는다: 0행(그새 사라짐 · 서버 되열기 문 work__reopen_guard 가 막음)이면 누른 시각으로 새 근무를 연다.
//  · 서버로 나가는 것은 `reopenSession`(ended_at · duration · 자동 마감 꼬리표를 null 로) 하나다 — 새 서버 계약 없음. 닫힌 ended_at 을
//    **늦추는** PATCH 는 없다(Codex S03 초안 20261218100200 이 클라 역할의 늦추기를 막아도 이 길은 그대로 된다 — 그 초안이 null 은 허용).
//  · 끊긴 시간은 근무에 들어간다(서버가 started_at 을 옛 값으로 둔다 — 5분 이어 가기 #d_OQQIDcSTtqLp · 기존 30분 재개와 같다).
//
// 이어 가는 조건(전부):
//  (1) 기존 30분 판정자(canResumeRecentlyClosedSession)가 된다 — 대상 있음 · 비근무 · 사유 앎 · long_session 아님 · ended_at 이
//      지금으로부터 0~30분(앵커는 마감이 발화한 시각이 아니라 그 세션의 ended_at — 되살아나는 양의 상한이 구조적으로 30분이다).
//  (2) 사유가 잠자기(뚜껑) 또는 무신호(abandoned — 인터넷 끊김: 서버 10분 마감 · 같은 계정 다른 맥의 10분 정리 · 이 맥의 7분 정리)다.
//      · 자리 비움(away — 키 · 클릭 없이 2시간 30분)은 뺀다: ended_at 이 마지막 입력이고 마감이 그로부터 임계만큼 뒤라 산술로도 창
//        밖이지만, 서버가 정하는 임계에 기대지 않고 사유로 못 박는다(그 사람은 그동안 맥 앞에 없었다 — 대표 문장에도 없다).
//      · long_session(12시간 확인 30분 무응답)은 12시간 상한을 무력화하므로 뺀다(기존 판정자와 같다).
//  (3) 이 맥이 그 세션을 열었다(강한 소유) — 흡수 · 추측 소유(폰 세션 · 다른 맥 세션을 주워 닫은 것)는 이 맥이 되살릴 세션이 아니다
//      (5분 이어 가기와 같다 — 되살리면 강한 소유자가 둘이 된다).
//  (4) 같은 계정 · (legacy 모드면) 같은 팀 — 마감 때 적어 둔 값(`stampAutoCloseResumeScope`)과 지금이 같다. 그룹 모드는 근무가
//      사람 것이라 팀을 보지 않는다(5분 이어 가기와 같다).
//  (5) 같은 한국 날짜 — 연속 근무 일수는 '그날 시작한 세션'으로 센다. 자정을 넘겨 이으면 새 날이 빠진다(5분 · 업데이트 이어 가기와 같다).
//
// 직접 끈 근무는 여기 오지 않는다: stop() 이 재개 대상을 지우고 5분 이어 가기 대상만 남긴다(그쪽 5분 규칙 그대로 · 우선).
// 넛지 자동 시작의 30분 재개(자동 시작 스위치 뒤)는 그대로다 — 이 길은 사람이 누른 시작(start)만 탄다.

extension WorkTimerStore {
    /// [근무 시작]이 이어 가는 자동 마감 사유 — 뚜껑(잠자기)과 인터넷 끊김(무신호)만(위 머리말 (2)).
    static let autoCloseResumeReasons: Set<AutoCloseReason> = [.sleep, .abandoned]
    /// 이어 간 순간 한 줄 — 넛지 30분 재개와 같은 글(아래 줄에 쓰지 않는 조용한 글 — `FooterStatusRule.quietMessages`).
    /// 화면에 새 글을 더하지 않는다(시간 말풍선의 '저절로 끝난 까닭'은 start() 머리가 지운다).
    static let autoCloseResumeNotice = "근무 재개됨"

    /// 재개 대상을 세우는 순간의 계정 · 팀을 함께 적는다(위 (4)). 대상을 세우는 세 곳(autoStop · 서버 마감 수용 · 방치 세션 정리)이
    /// 사유 · 강도를 적은 바로 뒤에 부른다. 지우는 곳은 `clearRecentAutoCloseResume` 하나다.
    func stampAutoCloseResumeScope() {
        lastAutoClosedOwnerUserID = session?.userID
        lastAutoClosedTeamID = currentTeamID
    }

    /// 지금 [근무 시작]이 저절로 끝난 그 세션을 이어 가는가 — 되면 5분 이어 가기와 같은 모양의 대상을 돌려준다. **유일한 판정자다.**
    /// 조건 전문은 이 파일 머리말. 돌려준 값은 `resumeQuickly` 로만 쓴다(영속하지 않는다).
    func autoCloseResumeCandidate(now: Date) -> QuickResumeAnchor? {
        // (1) 30분 창 · 비근무 · 사유 앎 · long_session 아님 — 기존 판정자 그대로(상한을 두 곳에 따로 적지 않는다).
        guard canResumeRecentlyClosedSession(now: now) else { return nil }
        // (2) 뚜껑 · 인터넷 끊김만.
        guard let reason = lastAutoClosedReason, Self.autoCloseResumeReasons.contains(reason) else { return nil }
        // (3) 이 맥이 연 세션만.
        guard lastAutoClosedClaimStrength == .strong else { return nil }
        guard let sessionID = Self.canonicalSessionID(lastAutoClosedSessionID),
              let sessionStartedAt = lastAutoClosedStartedAt,
              let endedAt = lastAutoClosedEndedAt
        else { return nil }
        // (4) 같은 계정(모르면 잇지 않는다) · legacy 면 같은 팀.
        guard let owner = lastAutoClosedOwnerUserID, let session, session.userID == owner else { return nil }
        if !groupGates.isGroupMode, let teamID = lastAutoClosedTeamID, let current = currentTeamID, teamID != current { return nil }
        // (5) 같은 한국 날짜.
        let endedDay = TeamWeeklyGoal.koreanDayStart(for: endedAt)
        guard TeamWeeklyGoal.koreanDayStart(for: now) == endedDay else { return nil }
        return QuickResumeAnchor(
            sessionID: sessionID,
            sessionStartedAt: sessionStartedAt,
            endedAt: endedAt,
            // 마감이 누적에 더한 그 세션의 '오늘 몫' — 이어 가면 도로 뺀다(진행 세션으로 다시 세므로 이중 계상 금지).
            closedTodaySeconds: max(0, lastAutoClosedSeconds),
            closedDayStart: endedDay,
            ownerUserID: owner,
            teamID: lastAutoClosedTeamID
        )
    }
}
