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
//  · **서버 행이 그 자동 마감 그대로인지 본다**(리뷰 12-18 지적 1): 이 맥은 '저절로 끝났다'고 믿지만, 뚜껑을 닫은 · 인터넷이 끊긴
//    사이 사람이 폰에서 [근무 종료]를 눌렀을 수 있다(서버 work_phone_stop 은 사유 없이 ended_at = 그때). 깨어난 맥의 잠자기 종료는
//    이미 닫힌 행을 못 건드리고(ended_at is null 필터 · 사유 정정은 abandoned 만) 그 행을 그대로 되열면 사람이 끝낸 뒤의 시간이
//    근무가 된다. 그래서 이 길의 `.reopen` 은 사유를 싣고(`PendingWorkItem.autoCloseReason`), 되열기 전에 그 행 하나를 id 로 읽어
//    (`fetchMySessionCloseFacts`) `autoClosedRowAllowsResume` 가 보게 한다 — 사유가 sleep · abandoned 이고 끝 시각이 이 맥이 아는
//    마감 시각보다 늦지 않아야(60초 여유) 되연다. 아니면 누른 시각으로 새 근무(그 행은 사람이 끝낸 그대로 남는다).
//    5분 이어 가기의 요청 바이트는 그대로다(사유 없는 `.reopen` 은 이 조회를 하지 않는다).
//    넛지 30분 재개(자동 시작 스위치 뒤)도 **같은 읽기 · 같은 판정자**를 되열기 전에 본다(`autoClosedRowStillAllowsResume` — 리뷰 12-18
//    남은 틈): 막히면 재개 대상이 없을 때와 같은 넛지의 새 근무(`start`)로 떨어진다. 그 길에 더한 것은 이 GET 하나다(사이 세션 GET ·
//    되열기 PATCH 그대로).
//  · 되열지 못해도 [근무 시작]은 먹는다: 0행(그새 사라짐 · 서버 되열기 문 work__reopen_guard 가 막음)이면 누른 시각으로 새 근무를 연다.
//  · 서버로 나가는 것은 `reopenSession`(ended_at · duration · 자동 마감 꼬리표를 null 로) 하나다 — 새 서버 계약 없음. 닫힌 ended_at 을
//    **늦추는** PATCH 는 없다(Codex S03 초안 20261218100200 이 클라 역할의 늦추기를 막아도 이 길은 그대로 된다 — 그 초안이 null 은 허용).
//  · 끊긴 시간은 근무에 들어간다(서버가 started_at 을 옛 값으로 둔다 — 5분 이어 가기 #d_OQQIDcSTtqLp · 기존 30분 재개와 같다).
//
// 이어 가는 조건(전부):
//  (1) 기존 30분 판정자(canResumeRecentlyClosedSession)가 된다 — 대상 있음 · 비근무 · 사유 앎 · long_session 아님 · ended_at 이
//      지금으로부터 0~30분(앵커는 마감이 발화한 시각이 아니라 그 세션의 ended_at — 되살아나는 양의 상한이 구조적으로 30분이다).
//  (2) 사유가 잠자기(뚜껑) 또는 무신호(abandoned — 인터넷 끊김: 서버 10분 마감을 이 맥이 다시 붙어 알아챈 것)다.
//      · 이 맥의 7분 정리(autoCloseAbandonedOwnSessionIfNeeded)는 대상을 세우되 계정을 적지 않아(아래 (4)) [근무 시작]이 잇지 않는다:
//        그 길은 로컬이 비근무(startedAt == nil)일 때만 돌아, 이 맥이 강하게 소유한 열린 세션을 쥐는 것은 **재실행 뒤**뿐이다 —
//        충돌 · 강제 종료 · 전원 꺼짐이지 인터넷 끊김 · 뚜껑이 아니다(리뷰 12-18 지적 3). 그 정리(stopWork)는 서버 스캐빈저가 몇 분 뒤
//        쓸 것과 같은 사유(abandoned)를 서버 행에 남긴다(리뷰 12-18 셋째) — 그래서 넛지 재개는 서버 행 검사를 지나 0.4.8 처럼 되연다.
//      · 같은 계정 **다른 맥**의 7분 정리도 abandoned 를 남긴다. 뚜껑 닫힌 · 인터넷 끊긴 맥 A 의 근무를 맥 B 가 먼저 정리해도, A 가 깨어나
//        보내는 잠자기 종료의 사유 정정(correctAutoClose — abandoned 행만)이 그 행을 sleep 으로 고치고, A 의 [근무 시작] · 넛지가 그대로
//        잇는다(사유 없이 닫던 시절엔 정정이 그 행을 못 건드려 A 의 공백이 통째로 빠졌다). 예전 판(≤ 0.4.8) 맥이 정리한 행은 사유가 없다 —
//        사람이 끝낸 행과 못 가르므로 잇지 않는다(누른 시각 새 근무 — 안전한 쪽).
//        이 정리가 사람이 끝낸 행에 사유를 덧씌울 길은 없다: 닫기 PATCH 는 `ended_at=is.null`(열린 행만)이고, 0행이면 정정 PATCH 를 안 낸다.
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
// 넛지 자동 시작의 30분 재개(자동 시작 스위치 뒤 · 큐 밖 왕복)는 위 (2)~(5)를 보지 않는다 — 이 판정자는 사람이 누른 시작(start)만 탄다.
// 둘이 함께 보는 것은 기존 30분 판정자(1)와 되열기 직전의 서버 행 검사다(`autoClosedRowStillAllowsResume`).

extension WorkTimerStore {
    /// [근무 시작]이 이어 가는 자동 마감 사유 — 뚜껑(잠자기)과 인터넷 끊김(무신호)만(위 머리말 (2)).
    static let autoCloseResumeReasons: Set<AutoCloseReason> = [.sleep, .abandoned]
    /// 이어 간 순간 한 줄 — 넛지 30분 재개와 같은 글(아래 줄에 쓰지 않는 조용한 글 — `FooterStatusRule.quietMessages`).
    /// 화면에 새 글을 더하지 않는다(시간 말풍선의 '저절로 끝난 까닭'은 start() 머리가 지운다).
    static let autoCloseResumeNotice = "근무 재개됨"
    /// 서버 행의 끝 시각이 이 맥이 아는 마감 시각보다 늦어도 되는 여유(초). 정상 경로는 늦을 일이 없다 — 잠자기 종료는 그 시각을 그대로
    /// 쓰거나 스캐빈저 값을 **당기기만** 하고(correctAutoClose 의 gt 필터), 무신호 마감은 서버가 마지막 신호(= 이 맥이 읽은 그 값)로
    /// 닫는다. 여유는 초 단위 직렬화(ISO8601 · 소수 없음)와 읽기 정밀도만 덮는다. 그보다 늦으면 그 뒤 다른 기기가 그 행을 들고 있었다.
    static let autoCloseResumeEndedAtSlackSeconds: TimeInterval = 60

    /// 큐 `.reopen`(이 길 — 사유를 실은 항목)이 되열기 **전에** 서버의 그 행을 보고 되열어도 되는가. **유일한 판정자다.**
    ///  · 행이 없다 → 안 된다(그새 사라졌다 — 되열기도 0행이다).
    ///  · 열려 있다 → 된다(되열기 PATCH 는 같은 행을 돌려준다 — 이 검사 전과 같다).
    ///  · 사유가 sleep · abandoned 가 아니다 → 안 된다. **사유 없이 닫힌 행 = 사람이 끝냈다**(폰 · 다른 맥의 [근무 종료]).
    ///    away · long_session 은 애초에 이 길의 대상이 아니다.
    ///  · 끝 시각이 이 맥이 아는 마감 시각 + 여유보다 늦다 → 안 된다. 이르면 된다(스캐빈저가 잠들기 전 마지막 하트비트로 먼저 닫은
    ///    흔한 경우 — 그때 그 행은 `since` 조회에 안 잡혀 id 로 읽는다).
    ///  · 모르면(끝 시각을 못 읽음 · 마감 시각 없음) 안 된다 — 모를 때는 사용자의 시간을 늘리는 쪽으로 움직이지 않는다.
    static func autoClosedRowAllowsResume(_ row: WorkSessionRow?, rowEndedAt: Date?, expectedEndedAt: Date?) -> Bool {
        guard let row else { return false }
        guard row.endedAt != nil else { return true }
        guard let raw = row.autoClosedReason,
              let reason = AutoCloseReason(rawValue: raw),
              autoCloseResumeReasons.contains(reason)
        else { return false }
        guard let rowEndedAt, let expectedEndedAt else { return false }
        return rowEndedAt <= expectedEndedAt.addingTimeInterval(autoCloseResumeEndedAtSlackSeconds)
    }

    /// 되열기 **직전**의 서버 행 검사 — 내 세션 한 행을 id + 나로 읽어(`fetchMySessionCloseFacts`, 쓰기 없음) 위 판정자에 넘긴다.
    /// 부르는 곳은 둘이다: [근무 시작]의 큐 `.reopen`(사유를 실은 항목) · 넛지 30분 재개(`performResumeRecentlyClosedSession`).
    /// 두 길이 **같은 읽기 · 같은 판정자**를 쓰게 한 곳에 둔다(읽기를 부르는 곳도 이 한 곳 — 개인정보 계약 시험이 센다).
    /// `expectedEndedAt` 은 이 맥이 아는 마감 시각(재개 대상의 ended_at)이다. 네트워크 오류는 던진다 — 부르는 쪽이 '모르는 채 되열지 않는다'.
    func autoClosedRowStillAllowsResume(sessionID: String, expectedEndedAt: Date?) async throws -> Bool {
        let row = try await withSessionRetry { activeSession in
            try await service.fetchMySessionCloseFacts(
                accessToken: activeSession.accessToken,
                userID: activeSession.userID,
                sessionID: sessionID
            )
        }
        let rowEndedAt: Date? = if let raw = row?.endedAt { await service.parseDate(raw) } else { nil }
        return Self.autoClosedRowAllowsResume(row, rowEndedAt: rowEndedAt, expectedEndedAt: expectedEndedAt)
    }

    /// 재개 대상을 세우는 순간의 계정 · 팀을 함께 적는다(위 (4)). 대상을 세우는 두 곳(autoStop · 서버 마감 수용)이 사유 · 강도를
    /// 적은 바로 뒤에 부른다. 셋째 곳(이 맥의 7분 방치 정리)은 부르지 않고 두 칸을 비운다 — 재실행 뒤에만 닿는 길이라 [근무 시작]이
    /// 잇지 않는다(위 (2) — 넛지 재개는 이 두 칸을 안 봐 그대로 된다). 지우는 곳은 `clearRecentAutoCloseResume` 와 그 7분 정리다.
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
