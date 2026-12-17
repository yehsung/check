import CheckCore
import Foundation

// MARK: - 종료 5분 안 다시 시작하면 그 근무를 이어 간다 (0.3.89)
//
// 대표 원문(11-25, 총괄 전달 · 서버 확인): "그리고 근무 종료하고 5분 이내에 근무 다시 시작하면 해당 근무 이어지게끔 해줘."
//
// 어떻게: 사용자가 누른 [근무 종료](앱 종료 시퀀스의 종료 포함) 뒤 5분 안에 [근무 시작]이 오면 **새 세션을 만들지 않고**
// 방금 닫은 그 세션을 다시 연다. 서버로 나가는 것은 기존 자동 재개(30분 창, docs/away-close.md 6-1)와 같은
// `reopenSession` PATCH(ended_at · duration · 자동 마감 꼬리표를 null 로) 하나다 — **새 서버 계약 없음**.
//
// 왜 큐인가: 종료(`.stop`)는 직렬 큐로 서버에 간다. 다시 열기를 큐 밖에서 바로 쏘면 아직 안 나간(오프라인 ·
// 왕복 중) 종료보다 먼저 도착해, 뒤이어 도착한 종료가 방금 되살린 세션을 도로 닫는다. 그래서 `.reopen` 을 같은
// 큐에 **종료 뒤에** 세운다 — 오프라인이어도 순서가 지켜지고, 큐가 비기 전에는 서버 스냅샷 흡수가 멈춰
// (applyRemoteOwnStatus 의 pendingItems 가드) 이어 간 로컬 근무를 낡은 '종료' 스냅샷이 되돌리지 못한다.
//
// 상한이 이 기능의 안전선이다(자동 재개와 같은 원리): 되살아나는 시간은 정확히 `다시 시작 − ended_at` 이고 그 값을
// 5분으로 묶는다. 앵커는 언제나 그 세션의 ended_at(종료를 누른 시각)이다.
//
// 대상을 좁힌 이유(서버 조사 11-25):
//  · **자동 마감은 대상이 아니다.** 자동 마감의 ended_at 은 언제나 5분보다 앞이다 — 잠자기는 5분 유예 뒤에만 닫고
//    ended_at 을 잠든 시각으로, 자리 비움은 마지막 입력(2시간 30분 전)으로, 방치는 마지막 신호(10분 전)로 찍는다.
//    그쪽은 기존 자동 재개(30분 창)가 맡는다. `long_session` 은 12시간 상한이라 어느 쪽도 되살리지 않는다.
//  · **이 맥이 연 세션만**(강한 소유) — 폰이 연 세션은 폰 출처 표식을 들고 있고, 흡수 세션을 이 맥이 되살리면
//    강한 소유자가 둘이 된다.
//  · **같은 한국 날짜만** — 연속 근무 일수는 '그날 시작한 세션'으로 센다(20261101110000). 자정을 넘겨 이어 가면
//    새 날에 시작한 세션이 없어 그날이 빠진다.
//  · 서버는 되연 세션의 started_at 을 언제나 원래 값으로 되돌린다(guard_work_session_update) — 그래서 끊긴 시간은
//    이어 간 세션 안에 들어간다(최대 5분).

/// 방금 닫은 내 세션 — 5분 안에 다시 시작하면 이어 갈 대상. defaults 에 영속한다: 앱을 껐다 켠 뒤(업데이트 재실행 ·
/// ⌘Q)에도 5분 안이면 이어 간다(종료 시퀀스의 stop() 도 이 앵커를 남긴다). **영속하는** 대상을 만들 수 있는 곳은 stop() 하나다.
/// 저절로 끝난 근무의 30분 이어 가기(0.4.9 — WorkTimerStoreAutoCloseResume)는 같은 모양의 값을 메모리의 재개 대상에서 그때그때
/// 만들어 `resumeQuickly` 에 넘길 뿐 영속하지 않는다(그 대상은 원래 메모리에만 산다 — 앱을 다시 켜면 없다).
struct QuickResumeAnchor: Codable, Equatable {
    /// 그 세션의 id(정규화 — 소문자).
    let sessionID: String
    /// 그 세션의 시작 시각. 이어 가면 타이머가 이 시각부터 다시 흐른다.
    let sessionStartedAt: Date
    /// 그 세션의 ended_at(서버에 보낸 그 값). **5분 창의 유일한 앵커.**
    let endedAt: Date
    /// 닫으면서 accumulatedSeconds 에 더한 '오늘 몫'(초). 이어 가면 도로 뺀다(진행 세션으로 다시 세므로 이중 계상 금지).
    let closedTodaySeconds: Int
    /// 위 몫이 귀속한 KST 하루의 시작(= accumulatedDayStart). 날이 바뀌었으면 빼지 않는다.
    let closedDayStart: Date
    /// 그 세션의 주인 계정. 다른 계정으로 로그인하면 이어 가지 않는다.
    let ownerUserID: String
    /// 그 세션의 팀. 팀이 바뀌었으면 이어 가지 않는다 — **legacy 모드에서만**(그룹 모드에선 근무가 사람 것이라 보지 않는다).
    let teamID: String?
    /// 이 종료가 이 앱의 [업데이트] 단추가 띄운 업데이트의 종료였는가(0.4.7 — WorkTimerStoreUpdateResume).
    /// **nil = 이 칸을 모르는 판(0.4.6 이하)이 남긴 대상**이다. 그때만 업데이트 로그로 가른다. 새 판은 언제나 true/false 를 적는다.
    var endedForUpdate: Bool? = nil
    /// 그 종료 때 돌던 앱의 build. 새 판의 build 가 이보다 커야 '업데이트가 실제로 됐다'로 본다. 모르면 nil.
    var fromBuild: Int? = nil
}

extension WorkTimerStore {
    /// 이어 가기 창(초). **늘리지 마라** — 되살아나는 근무 시간의 상한이 정확히 이 값이다.
    static let quickResumeWindowSeconds: TimeInterval = 5 * 60
    static let quickResumeAnchorKey = "check.work.quickResume"
    /// 이어 간 순간 한 줄(팝오버 상태 줄).
    static let quickResumeNotice = "방금 끝낸 근무에 이어서 기록해요"
    /// 서버가 그 세션을 다시 열지 못했을 때(그새 지워졌거나 다른 기기가 근무를 열었다).
    static let quickResumeFailedNotice = "근무를 이어 가지 못했어요 — 다시 시작해 주세요"

    func quickResumeAnchor() -> QuickResumeAnchor? {
        guard let data = defaults.data(forKey: Self.quickResumeAnchorKey) else { return nil }
        return try? JSONDecoder().decode(QuickResumeAnchor.self, from: data)
    }

    func clearQuickResumeAnchor() {
        if defaults.object(forKey: Self.quickResumeAnchorKey) != nil {
            defaults.removeObject(forKey: Self.quickResumeAnchorKey)
        }
    }

    /// 방금 닫은 세션을 이어 가기 대상으로 남긴다. stop() 이 **종료 항목을 큐에 실은 뒤** 부른다.
    /// 이 맥이 강하게 소유한 세션이 아니거나(흡수 · 추측 소유) 로그인 · 세션 id 가 없으면 남기지 않는다
    /// (그 종료는 서버에 갈 수 없거나, 어느 행인지 모르거나, 이 맥이 되살릴 세션이 아니다).
    func rememberQuickResume(
        sessionID: String?,
        sessionStartedAt: Date,
        endedAt: Date,
        closedTodaySeconds: Int,
        ownedStrongly: Bool
    ) {
        guard ownedStrongly,
              let sessionID = Self.canonicalSessionID(sessionID),
              let ownerUserID = session?.userID
        else {
            clearQuickResumeAnchor()
            return
        }
        let anchor = QuickResumeAnchor(
            sessionID: sessionID,
            sessionStartedAt: sessionStartedAt,
            endedAt: endedAt,
            closedTodaySeconds: max(0, closedTodaySeconds),
            closedDayStart: TeamWeeklyGoal.koreanDayStart(for: endedAt),
            ownerUserID: ownerUserID,
            teamID: currentTeamID,
            // 종료 시퀀스의 종료이면서 업데이트가 끈 것일 때만 true — 사용자가 누른 [근무 종료]는 언제나 false 다.
            endedForUpdate: isTerminating && terminatingForUpdate,
            fromBuild: appBuildProvider()
        )
        guard let data = try? JSONEncoder().encode(anchor) else { return }
        defaults.set(data, forKey: Self.quickResumeAnchorKey)
    }

    /// 지금 [근무 시작]이 이어 가기가 되는가 — 되면 그 대상을 돌려준다. **유일한 판정자다.**
    ///  (1) 대상이 있다(= 이 맥이 연 세션을 사용자가 끝냈다) · 같은 계정 · 같은 팀(켜는 날 전 legacy 에서만 — 그룹 모드는 팀을 보지 않는다),
    ///  (2) 지금 − ended_at 이 0 이상 5분 이하다(음수 = 시계 어긋남 → 모른다 → 이어 가지 않는다),
    ///  (3) **같은 한국 날짜다** — 자정을 넘긴 다시 시작은 새 근무로 연다. 날마다 '그날 근무를 시작했는가'로 세는
    ///      것들(연속 근무 일수 · 첫 출근)이 이어 간 세션을 어제 시작한 것으로 읽어 새 날을 놓치지 않게.
    ///  `requireSameDay` false 는 업데이트 뒤 판정(WorkTimerStoreUpdateResume)만 쓴다 — 자정을 넘겼으면 그쪽이 이어 가지 않고 새 근무를 연다.
    func quickResumeCandidate(now: Date, requireSameDay: Bool = true) -> QuickResumeAnchor? {
        guard let anchor = quickResumeAnchor() else { return nil }
        guard let session, session.userID == anchor.ownerUserID else { return nil }
        // 팀 비교는 켜는 날 전(legacy)에만 — 그룹 모드의 세션은 사람 것이라 고른 그룹이 바뀌어도 그 세션이다(계약 §8 1번).
        // 되열기 PATCH 도 팀 필터 없이 id + user_id 로 나간다(SupabaseWorkServiceMacOnly.reopenSession).
        if !groupGates.isGroupMode, let teamID = anchor.teamID, let current = currentTeamID, teamID != current { return nil }
        let gap = now.timeIntervalSince(anchor.endedAt)
        guard gap >= 0, gap <= Self.quickResumeWindowSeconds else { return nil }
        guard !requireSameDay || TeamWeeklyGoal.koreanDayStart(for: now) == TeamWeeklyGoal.koreanDayStart(for: anchor.endedAt) else {
            return nil
        }
        return anchor
    }

    /// 이어 가기. start() 의 맨 앞(가드 통과 직후)에서만 부른다 — 새 세션을 만들기 **전**이어야 한다(순서가 뒤바뀌면
    /// 세션이 둘이 된다 — 자동 재개와 같은 계약). 로컬은 지금 바로 이어 간 상태로 세우고, 서버는 큐의 `.reopen` 이 맞춘다.
    /// 저절로 끝난 근무의 30분 이어 가기(0.4.9)도 이 길을 그대로 쓴다 — `notice` 와 `autoCloseReason` 만 다르다. 사유를 주면 큐의
    /// `.reopen` 에 실려, 되열기 전에 서버의 그 행이 정말 저절로 닫힌 그대로인지 본다(WorkTimerStoreAutoCloseResume). 5분 이어 가기는
    /// nil(예전 바이트 그대로).
    func resumeQuickly(
        _ anchor: QuickResumeAnchor,
        now: Date,
        notice: String = WorkTimerStore.quickResumeNotice,
        autoCloseReason: AutoCloseReason? = nil
    ) {
        // start() 와 같은 머리: 억제 해제 · 내 write 세대 · 앞선 재개 대상 정리(이 앵커도 함께 지워진다).
        clearAutoStartSuppression()
        workStateWriteGeneration &+= 1
        clearRecentAutoCloseResume()
        stampDisplayClocks(now)
        // 닫을 때 누적에 더한 그 세션 몫을 도로 뺀다 — 이제 다시 진행 세션이라 startedAt 기준으로 라이브 계산된다.
        // 날이 바뀌었으면(판정자가 막지만 한 겹 더) 남은 누적은 그날 몫이 아니므로 건드리지 않는다.
        // 뺀 만큼을 적어 둔다 — 서버가 되열지 못해 로컬이 그 세션을 내려놓으면(abandonFailedQuickResume) 다시 더한다.
        quickResumeWithdrawnShare = nil
        if accumulatedDayStart == anchor.closedDayStart {
            let before = accumulatedSeconds
            accumulatedSeconds = max(0, accumulatedSeconds - anchor.closedTodaySeconds)
            quickResumeWithdrawnShare = (sessionID: anchor.sessionID, seconds: before - accumulatedSeconds, dayStart: anchor.closedDayStart)
        }
        startedAt = anchor.sessionStartedAt
        currentSessionID = anchor.sessionID
        // 이 맥이 연 세션만 대상이므로(rememberQuickResume 의 강한 소유 가드 · autoCloseResumeCandidate 의 강한 소유 조건) 되찾는 소유도 강하다.
        claimSessionOwnership(anchor.sessionID, strength: .strong)
        // 12시간 확인은 원래 시작부터 센다(자동 재개와 같다 — 이어 가기가 12시간 상한을 새로 시작하게 두지 않는다).
        longSessionAnchor = anchor.sessionStartedAt
        clearLongSessionPrompt()
        sleepBeganAt = nil
        clearPendingSleepClose()
        lastMeaningfulInputAt = now
        snapshot = WorkStatusSnapshot(
            status: .working,
            elapsedSeconds: max(0, Int(now.timeIntervalSince(anchor.sessionStartedAt)))
        )
        startTimer()
        // 서버: 같은 직렬 큐에서 종료 **뒤에** 다시 연다.
        // `endedAt` 은 **되돌릴 그 종료 시각**이다 — 서버에서 그 뒤에 시작한 내 다른 세션이 있는지 볼 기준(아래 performer).
        pendingItems.append(PendingWorkItem(
            id: UUID(),
            operation: .reopen,
            sessionID: anchor.sessionID,
            sessionStartedAt: anchor.sessionStartedAt,
            endedAt: anchor.endedAt,
            ownerUserID: session?.userID,
            autoCloseReason: autoCloseReason,
            resumeRequestedAt: now
        ))
        refreshMenuBarTitle()
        enqueueSync()
        // start() 꼬리와 같은 근무 시작 부수 효과(찔림 회수 · 링 · 오목 받은 신청).
        requestDrain()
        realtime.catchUpDeferred = false
        startRealtimeIfPossible()
        gomoku.workDidStart()
        syncMessage = notice
    }

    /// 큐의 `.reopen` 이 서버에서 그 세션을 다시 열지 못했다(0행 · 다른 열린 세션). 서버의 그 세션은 처음 종료 시각으로
    /// 닫힌 채라 이어 간 구간은 기록되지 않았다 — 로컬도 비근무로 내린다. 로컬이 아직 **그 세션을** 이어 가는 중일 때만이다
    /// (그사이 사용자가 다시 끝냈거나 다른 근무로 넘어갔으면 아무것도 하지 않는다). 다른 기기가 근무를 열었다면(23505)
    /// 드레인 끝의 팀 상태 흡수가 그 근무를 그대로 받아 오므로 안내를 띄우지 않는다(`notify` false).
    func abandonFailedQuickResume(sessionID: String, notify: Bool) {
        guard startedAt != nil,
              let local = Self.canonicalSessionID(currentSessionID),
              local == Self.canonicalSessionID(sessionID)
        else { return }
        workStateWriteGeneration &+= 1
        // 이어 가며 누적에서 뺀 그 세션의 오늘 몫을 도로 더한다 — 서버의 그 세션은 처음 종료 시각으로 닫힌 채라 그 몫은 오늘에 그대로
        // 있다(안 더하면 다음 폴링 전까지 '오늘'이 그만큼 모자라다 · 리뷰 12-18 지적 5). 날이 바뀌었으면 더하지 않는다.
        if let share = quickResumeWithdrawnShare,
           share.sessionID == Self.canonicalSessionID(sessionID),
           accumulatedDayStart == share.dayStart {
            accumulatedSeconds += share.seconds
        }
        quickResumeWithdrawnShare = nil
        startedAt = nil
        currentSessionID = nil
        releaseSessionOwnership()
        longSessionAnchor = nil
        clearLongSessionPrompt()
        snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: accumulatedSeconds)
        stopTimerIfIdle()
        refreshMenuBarTitle()
        if notify {
            syncMessage = Self.quickResumeFailedNotice
        }
    }

    /// 서버가 그 세션을 다시 열 수 없었다 — 그새 지워졌거나(0행) 그 종료 뒤에 내 다른 세션(폰 등)이 있었다. 사용자는 근무를
    /// 시작하려던 것이므로 **누른 그 시각으로 새 근무를 연다**(지금까지의 [근무 시작]과 같은 결과). 로컬이 아직 그 세션을
    /// 이어 가는 중일 때만이다.
    ///
    /// 사이에 다른 세션이 있었는데 그대로 되열면, 되연 세션이 그 세션 시간을 덮는다 — 서버 순위는 겹침을 합쳐 괜찮지만
    /// 폰 · 안드로이드의 오늘 · 이번 주 합계는 행마다 더해 그 분이 두 번 잡힌다(폰 조사 11-25).
    func restartFreshAfterFailedQuickResume(_ item: PendingWorkItem) {
        guard startedAt != nil,
              let local = Self.canonicalSessionID(currentSessionID),
              local == Self.canonicalSessionID(item.sessionID)
        else { return }
        abandonFailedQuickResume(sessionID: item.sessionID, notify: false)
        // 대상은 이미 지워졌다(resumeQuickly) — 이 start() 는 이어 가기를 다시 고르지 않고 새 세션을 연다.
        start(now: item.resumeRequestedAt ?? clock())
    }
}
