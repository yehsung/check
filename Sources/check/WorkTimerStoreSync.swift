import Foundation
import CheckCore

@MainActor
extension WorkTimerStore {
    func refreshTeamStatus() async {
        // 이 읽기가 고른 그룹 보드를 못 받고 끝나면 '받기 끊김'을 적는다(홈 줄 '연결 끊김' 판정 — 12-06 검토 H-1).
        let boardAttempt = beginGroupBoardAttempt()
        defer { endGroupBoardAttempt(boardAttempt) }
        guard session != nil else {
            return
        }
        // 그룹 개편: 막 group 으로 바뀌었으면(부트가 새로 옴) 목록부터 읽어 고른 그룹을 정한다(v2 의 board 도 고른 그룹으로 읽는다).
        if groupGates.isGroupMode, groupState.list == nil {
            await confirmGroupMembership()
            guard session != nil else { return }
        }
        // 그룹 개편 — 30초 틱이 v2 길이면(사람 키 문 · 그룹 모드나 개인) 현황 읽기도 v2(p_heartbeat=false) 한 건이다. 틱과 **같은 모양**의
        // 내 줄(열린 행 · 기기 주장 · 마지막 신호)을 쓰고 흡수도 같은 길로 돈다 — 여기만 다른 모양(개인은 [] · 팀은 GET 넷)을 쓰면
        // 대기열을 비운 끝 · 이름 바꾼 뒤마다 내 줄이 틱과 번갈아 바뀌어 '이번 주' 가 튀고 흡수가 찢어진 읽기처럼 돈다.
        // group 모드의 board(근무 비공개 · 연결 끊김 · 역할 · 목표)는 같은 응답에서 `adoptGroupBoardSnapshot` 으로 받는다.
        let route = workTickRoute
        if Self.workTickEnabled, route.isV2 {
            if await readTeamStatusViaWorkTick(route: route, skipAfterTransientFailure: true) != .notRead {
                if groupGates.isGroupMode { await refreshGroupChatUnreadIfDue() }
                return
            }
            // 이번엔 v2 로 못 읽었다(정지 중 · 방금 일시 실패). 팀이 있으면 아래 길로 펼친다(group 모드는 team_status_board,
            // legacy 는 옛 폴백 그대로). 개인은 펼칠 길이 없다 — 마지막 내 줄 · 문구를 그대로 둔다(비우면 다음 틱과 [내 줄] ↔ [] 로
            // 번갈아 흡수가 끊긴다).
            guard currentTeamID != nil else {
                // group 모드 개인: 헤더 '이번 주' 는 my_work_state 로 계속 돈다(5분 하한 · 팝오버가 열려 있으면 매번).
                if groupGates.isGroupMode { await refreshMyWorkStateIfDue() }
                return
            }
        }
        // 그룹 개편: group 모드(v2 가 아닌 길)는 고른 그룹 현황(team_status_board) · 개인은 내 근무(WorkTimerStoreGroups).
        if groupGates.isGroupMode {
            await refreshGroupStatus()
            return
        }
        // group → legacy 로 되돌아갔다(되돌리기) — 그룹 목록을 접고 지금 길(첫 팀 하나)로 다시 확정한다.
        if groupState.list != nil {
            dropGroupListForLegacy()
            await confirmMembership()
            guard session != nil else { return }
        }
        guard let teamID = currentTeamID else {
            // 무소속: 팀 데이터를 비우고 팀 코드 참여 안내 문구만 남긴다. 내용이 같으면 재대입하지 않아
            // 30초 폴링이 숨은 트리를 헛무효화하지 않게 한다.
            if !teamMembers.isEmpty { teamMembers = [] }
            // 멤버십이 한 번도 확정된 적 없으면 '무소속'이라 단정하지 않는다. D1(실행 킥) 이후 이 분기는 팝오버를
            // 한 번도 열지 않아도 매 주기 돌기 때문에, 오프라인 부팅으로 킥이 실패해 currentTeamID 가 nil 로 남은
            // 사용자에게 "소속 팀이 없어요"가 화면 한 번 안 거치고 그대로 뜬다 — 멀쩡히 팀에 속한 사람이 팀 코드를
            // 다시 입력하러 가는 오안내다. 확정 전에는 문구를 건드리지 않고 refresh 루프의 재확정을 기다린다.
            guard membershipConfirmed else { return }
            let teamlessMessage = Self.teamlessSyncMessage
            if syncMessage != teamlessMessage { syncMessage = teamlessMessage }
            return
        }
        let generation = sessionGeneration
        // 근무 상태 write 세대를 fetch 발사 전에 캡처한다. 응답이 도착했을 때 값이 달라졌다면 그 사이 사용자가
        // 시작/종료를 눌렀다는 뜻이므로, 낡은 스냅샷으로 내 상태를 되돌리지 않는다(팀원 목록 반영은 그대로 한다).
        let writeGeneration = workStateWriteGeneration

        do {
            let members = try await withSessionRetry { activeSession in
                try await service.fetchTeamStatuses(accessToken: activeSession.accessToken, teamID: teamID)
            }
            await applyFetchedTeamStatuses(members, generation: generation, writeGeneration: writeGeneration)
        } catch {
            // 취소(.task 취소/팝오버 빨리 닫기)는 실패 문구를 남기지 않고 조용히 빠져나간다(사용자 헛경보 금지).
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            syncMessage = authMessage(for: error, fallback: "동기화 실패")
        }
    }

    /// 팀 상태 **수신 성공 → 반영**(refreshTeamStatus 의 후반을 그대로 떼어 낸 것 — v0.2.38 S3).
    /// 기존 4 GET 경로와 work_tick 경로가 이 한 함수를 부른다: 세대 가드 → 신선도 스탬프 → 팀 목록 → 전이 감지 →
    /// 방치 세션 자동 마감 → applyRemoteOwnStatus(잠자기 마커 소비 포함) → 스캐빈저 → 문구 정규화의 **순서가 계약**이다.
    /// generation/writeGeneration 은 호출자가 **발사 전에** 캡처한 값이어야 한다(응답 반영 시점이 아니라).
    func applyFetchedTeamStatuses(_ members: [TeamMemberStatus], generation: Int, writeGeneration: Int) async {
        guard generation == sessionGeneration else { return }
        // 성공 수신 시각(팝오버 재오픈 15초 스로틀의 근거 — Q10). 실패/취소는 찍지 않아 다음 오픈이 다시 받는다.
        lastTeamStatusAt = clock()
        // 등호 가드로 무효화를 줄이되, 전이 감지는 가드 밖에서 매 refresh 호출한다(대입이 스킵돼도 old==new 라 동작 동일).
        if teamMembers != members { teamMembers = members }
        detectTeamReactions()
        // 앱 시작 복구/폴링에서 서버상 내 세션은 열려 있으나 로컬은 비근무이고 마지막 신호 공백이 크면
        // 그 세션을 마지막 신호 시각으로 자동 마감한다. 자동 마감이 일어나면 나머지 반영은 건너뛴다.
        if writeGeneration == workStateWriteGeneration, await autoCloseAbandonedOwnSessionIfNeeded() {
            guard generation == sessionGeneration else { return }
            stopTimerIfIdle()
            return
        }
        guard generation == sessionGeneration else { return }
        // applyRemoteOwnStatus 의 강하 통보/잠자기 정정(v0.2.36 W3)이 방금 세운 문구를 같은 패스의
        // "동기화됨" 정규화가 즉시 덮으면 통보는 존재한 적이 없는 것과 같다(침묵 그대로 재현).
        // 이번 호출이 문구를 바꿨을 때만 이 주기의 정규화를 건너뛰고, 다음 정상 폴링이 평소처럼
        // 정규화한다 — autoCloseAbandonedOwnSessionIfNeeded 의 조기 반환이 만드는 것과 같은
        // 한 주기 노출이다(그쪽 문구도 다음 폴링에 "동기화됨"으로 덮인다).
        let messageBeforeApply = syncMessage
        applyRemoteOwnStatus(writeGeneration: writeGeneration)
        stopTimerIfIdle()
        scavengeAbandonedTeamSessionsIfNeeded()
        let steady = steadySyncMessage
        if syncMessage == messageBeforeApply, syncMessage != steady { syncMessage = steady }
    }

    /// 무소속 문구(지금 판 그대로 — 켜는 날 전 팀 없는 사람이 보는 글자).
    static let teamlessSyncMessage = "소속 팀이 없어요 — 팀 코드로 참여해 주세요"

    /// 현황을 잘 받았을 때 세우는 문구. 지금은 늘 '동기화됨' 이었다 — 팀 없는 사람은 이 함수까지 오지 않았다. 사람 키 문이 열리면
    /// 개인도 v2 로 여기를 지나는데, 켜는 날 전(legacy) 무소속은 **지금 문구**를 지킨다: '동기화됨' 으로 덮으면 refreshTeamStatus 의
    /// 무소속 갈래가 되돌려 30초마다 번갈아 바뀐다. 그룹 모드의 개인은 정상 상태라 '동기화됨'(그룹 화면 갈래와 같다).
    var steadySyncMessage: String {
        if currentTeamID == nil, membershipConfirmed, !groupGates.isGroupMode { return Self.teamlessSyncMessage }
        return "동기화됨"
    }

    // MARK: - 근무 쓰기 키 (그룹 개편 — 계약 판 1 §1-7 · §13-2 ◇41)

    /// 지금 근무 쓰기를 어느 키로 내는가. 서버 문 `features.person_work` 가 열렸으면 사람 키(팀이 없어도 쓴다),
    /// 아니면 지금처럼 팀 키(팀이 없으면 nil — '소속 팀이 없어요'). 오프라인 대기열 항목은 키를 들고 있지 않고 **실행 시점의**
    /// 이 값을 쓴다(지금 `currentTeamID` 를 실행 시점에 읽던 것과 같은 규약).
    var workWriteKeying: WorkWriteKeying? {
        WorkWriteKeying.resolve(gates: groupGates, currentTeamID: currentTeamID)
    }

    // MARK: - 근무 틱 통합 RPC work_tick (v0.2.38 S3 / docs/work-tick.md)

    /// 컴파일 타임 킬스위치. false 면 아래 전부 죽고 v0.2.37 의 다중 호출 경로 그대로다(서버측 킬스위치는
    /// `revoke execute … from authenticated` 한 줄 — 클라는 403 을 보고 이 실행 동안 폴백한다).
    static let workTickEnabled = true

    /// 폴링 본문의 `workTickIfPossible()` 이 되맞춤(reconcileRealtimeWithWorkState) 뒤에 마저 할 일을 넘기는 손잡이.
    /// 기존 순서 `하트비트 → 팀 상태 → 되맞춤 → away` 에서 되맞춤이 팀 상태와 away 사이에 있으므로, 한 응답으로
    /// 받은 away 조각의 **반영 시점**을 그 자리에 맞추려면 틱을 둘로 나눠야 한다(의미 불변).
    enum WorkTickAwayHandoff: Equatable {
        /// RPC 성공 — away 조각을 들고 있다. `finishWorkTick` 이 기존 refreshAwayStateIfNeeded 와 같은 가드로 반영한다.
        case fromTick(away: AwaySyncResponse?, ownerUserID: String, generation: Int)
        /// 폴백 — `finishWorkTick` 이 기존 `refreshAwayStateIfNeeded()` 를 그대로 부른다(요청도 그쪽이 낸다).
        case fallback
        /// 과부하·도달 불가(게이트 (b) — 실패 직후 또는 백오프 중). away 요청을 내지 않고, `.fromTick` 과 **같은 가드**
        /// (세션 없음 → 비움 / 비근무 120초 스로틀 / 스탬프 → 세대·계정)를 지난 뒤 "조각이 비어 왔다" 와 같은 "모른다" 로 접는다.
        /// 정책이 비면 자동 마감이 멈춘다 — 옛 경로에서 away_sync 가 네트워크 실패했을 때와 같은 뜻이다.
        case overloaded(ownerUserID: String, generation: Int)
        /// 취소·세대 변화 — 아무것도 더 하지 않는다(기존 경로도 이 경우 조용히 빠져나갔다).
        case skipped
    }

    /// 30초 폴링 본문의 `sendHeartbeatIfWorking → refreshTeamStatus` 자리(+ away 조각 수령). 가용하면 work_tick 1건,
    /// 아니면 **그 두 함수를 같은 순서로** 부른다. 계약·일시 실패((a)·(c))한 틱은 반드시 폴백으로 즉시 재수행한다
    /// (하트비트 유실 창 금지 — 서버는 하트비트 실패 시 전체를 실패시키므로 실패 응답 = 쓰기 0건이 보장되어 재수행이 안전하다).
    ///
    /// **과부하·도달 불가((b) — 2026-10-30 안정화)는 펼치지 않는다.** 2026-10-29 장애에서 504 를 받은 틱마다 하트비트 2 +
    /// 팀 GET 4 + away 1 로 재수행해 과부하인 서버에 사용자당 요청을 늘렸다. (b) 틱과 백오프 중 틱은 팀 조회·away 요청을
    /// 내지 않고(`holdTickDuringOverload`), 근무 중이며 마지막 성공 하트비트가 120초보다 오래됐을 때만 레거시 하트비트
    /// 한 번으로 세션 생존만 지킨다(서버 스캐빈저는 10분 공백에 마감한다). 백오프가 끝난 첫 틱의 work_tick 1건이 회복 확인이다.
    ///
    /// 무소속(`currentTeamID == nil`)은 사람 키 문이 닫혀 있으면 통합 대상이 아니다: 기존 경로가 팀 GET 을 내지 않아 합칠 것이 없고
    /// (away_sync 만 120초 스로틀로), work_tick 으로 바꾸면 그 사용자에게 요청이 오히려 늘어난다. 기존 함수로 보낸다.
    /// 문이 열렸으면(그룹 개편 — 개인 근무) work_tick_v2 가 하트비트 · 내 근무 · away 를 한 건으로 낸다(`workTickRoute`).
    func workTickIfPossible() async -> WorkTickAwayHandoff {
        // 30초 박자 — 실패 · 과부하 쉬기 · 백오프로 고른 그룹 보드를 못 받고 끝나면 '받기 끊김'을 적는다(12-06 검토 H-1).
        let boardAttempt = beginGroupBoardAttempt()
        defer { endGroupBoardAttempt(boardAttempt) }
        let route = workTickRoute
        guard Self.workTickEnabled, let session, route != .none else {
            await sendHeartbeatIfWorking()
            await refreshTeamStatus()
            return .fallback
        }
        let gate = workTickGate(for: route)
        switch gate.availability(now: clock()) {
        case .available:
            break
        case .disabled, .suspended:
            // 이 실행 동안 꺼졌거나(404/403/계약) 15분 정지 중 — 기존 경로 그대로(진단 카운터만 올린다).
            gate.recordFallback()
            await sendHeartbeatIfWorking()
            await refreshTeamStatus()
            return .fallback
        case .backingOff:
            // 과부하 백오프 중 — work_tick 도 기존 경로도 내지 않는다. 입력 관측은 매 틱 그대로 전진시킨다
            // (work_tick 경로가 틱 첫머리에서 하던 일 — 요청이 아니라 로컬 값이다).
            advanceMeaningfulInput(now: clock())
            return await holdTickDuringOverload(ownerUserID: session.userID, generation: sessionGeneration)
        }

        let now = clock()
        // [sendHeartbeatIfWorking 의 앞부분 그대로] 입력 관측은 소유 여부보다 앞이다 — 어느 맥이 세션을 열었든
        // "이 맥에서 사람이 타이핑하고 있다" 는 사실은 같은 무게를 갖는다(주석은 그 함수에 있다).
        let observedInput = advanceMeaningfulInput(now: now)
        // 상태별 인자(docs/work-tick.md 4.4 표). 값의 출처는 기존 요청과 같다:
        //  · 소유 맥: p_session_id = currentSessionID, opened = ownsCurrentSessionStrongly, 입력 관측 → ①+②
        //  · 흡수 맥: p_session_id 없음 + 입력 관측 → ②′(관측 없음이면 서버가 skipped = 쓰기 0, 기존과 같다)
        //  · 세션 ID 없는 소유 맥(강제 로그아웃 후 재로그인 복구 전): 기존 sendHeartbeatIfWorking 이 조용히 반환하던
        //    상태라 p_heartbeat=false(조회만) — 세션 ID 는 applyRemoteOwnStatus 의 default 가지가 되살린다.
        var heartbeat = startedAt != nil
        var sessionID: String?
        var deviceIDToSend: String?
        var openedSession = false
        var lastInputAt: Date?
        if heartbeat {
            if adoptedRemoteSession {
                deviceIDToSend = hasDeviceIdentity ? deviceID : nil
                lastInputAt = observedInput
            } else if let current = confirmedSessionID {
                // ★ 위 레거시 하트비트와 **같은 게이트**다(`confirmedSessionID` 주석 참조). 한쪽만 걸면
                //   work_tick 서버가 있는 맥에서만, 또는 없는 맥에서만 유령이 새어 나간다.
                sessionID = current
                // 신원 없는 실행은 기기 주장을 **싣지 않는다**(nil). 서버 RPC 는 p_device_id 가 null 이면
                // 기기 행을 건드리지 않으므로(20260831120000_work_tick_rpc.sql:131·155) 하트비트 ① 은 그대로
                // 나가고 기기 행 ② 만 빠진다 = 상대 맥이 나를 '판정 불가'로 보고 7분 백스톱으로 되돌아가는,
                // 이 표가 없던 v0.2.14 와 같은 수준이다. 유령 ID 를 싣는 쪽은 그보다 나쁘다 — 실행마다 다른
                // 기기가 같은 세션을 주장해, 진짜 소유 맥이 자기 세션을 남의 것으로 보고 물러난다.
                deviceIDToSend = hasDeviceIdentity ? deviceID : nil
                openedSession = ownsCurrentSessionStrongly
                lastInputAt = observedInput
            } else if currentSessionID != nil {
                // 세션은 있다고 믿지만 **아직 확인되지 않았다**(= 큐에 갇힌 start, 또는 서버가 다른 행을 들고 있다).
                // RPC 의 ②′ **입력만 가지**(20260831120000:155)로 보낸다 — 새 경로를 만들지 않고, 흡수 맥과
                // 같은 모양이다. 세션 주장(sessionID·openedSession)은 싣지 않으므로 유령이 못 나간다.
                deviceIDToSend = hasDeviceIdentity ? deviceID : nil
                lastInputAt = observedInput
            } else {
                // 세션 자체가 없다(강제 로그아웃 복구 전) — 기존 계약 그대로 조회만 한다.
                heartbeat = false
            }
        }
        // 팀 메타는 팝오버가 열려 있고 60초 스로틀을 지났을 때만 싣는다. 스탬프는 setMenuPresented 의
        // refreshTeamMetaIfStale 과 **같은 값**을 보므로 이중 발사가 없다. 실패하면 스탬프를 되돌려 다음 기회가 산다.
        // v2 는 메타(`teams = team_mine()`)를 싣지 않는다 — 그룹 목록 반영은 그룹 화면 갈래 몫이고, 팀 메타는 지금처럼
        // refreshTeamMetaIfStale(팝오버 열 때 60초 스로틀)이 따로 맡는다(스탬프를 여기서 먹지 않으므로 그쪽이 그대로 돈다).
        let includeMeta = route.isV2 == false
            && isMenuPresented
            && now.timeIntervalSince(lastTeamMetaRefreshAt) >= Self.teamMetaRefreshThrottleSeconds
        let metaStampBefore = lastTeamMetaRefreshAt
        if includeMeta { lastTeamMetaRefreshAt = now }

        // 기존 refreshTeamStatus 와 같은 세대 캡처(발사 전). 하트비트 결과는 세대와 무관하게 서버에 이미 반영된 것이라
        // 되돌리지 않는다(기존 하트비트도 ack 로 아무것도 안 했다).
        let generation = sessionGeneration
        let writeGeneration = workStateWriteGeneration
        let goalWriteGeneration = teamGoalWriteGeneration
        let ownerUserID = session.userID
        let outcome = await performWorkTick(
            route: route,
            heartbeat: heartbeat,
            sessionID: sessionID,
            deviceID: deviceIDToSend,
            openedSession: openedSession,
            lastInputAt: lastInputAt,
            includeMeta: includeMeta
        )
        switch outcome {
        case .cancelled:
            return .skipped
        case .updateRequired:
            // 426 — 서버가 이 판의 모든 요청을 거절 중이다(걸쇠는 서비스가 세웠다 → 막기 화면). 옛 길로 펼치면 같은 426 을
            // 일곱 번 더 맞을 뿐이라 아무것도 더 내지 않는다. 메타 스탬프만 되돌린다.
            if includeMeta, lastTeamMetaRefreshAt == now { lastTeamMetaRefreshAt = metaStampBefore }
            return .skipped
        case .failed:
            // 이 틱을 기존 경로로 즉시 재수행한다. 메타 스탬프는 되돌린다(이번 틱엔 메타를 못 받았다).
            if includeMeta, lastTeamMetaRefreshAt == now { lastTeamMetaRefreshAt = metaStampBefore }
            gate.recordFallback()
            await sendHeartbeatIfWorking()
            await refreshTeamStatus()
            return .fallback
        case .overloaded:
            // 과부하·도달 불가 — 기존 경로로 펼치지 않는다(위 doc). 메타 스탬프는 같은 이유로 되돌린다.
            if includeMeta, lastTeamMetaRefreshAt == now { lastTeamMetaRefreshAt = metaStampBefore }
            return await holdTickDuringOverload(ownerUserID: ownerUserID, generation: generation)
        case .success(let payload):
            await applyFetchedTeamStatuses(payload.members, generation: generation, writeGeneration: writeGeneration)
            guard generation == sessionGeneration else { return .skipped }
            if let meta = payload.meta {
                applyTeamMeta(meta, goalWriteGeneration: goalWriteGeneration)
            }
            // group 모드 v2: 고른 그룹 보드 원본 · 이름 · 목표 · 역할(명단은 위에서 me 로 내 줄까지 지었다 — 보드로 다시 짓지 않는다).
            if let board = payload.board {
                adoptGroupBoardSnapshot(board, goalWriteGeneration: goalWriteGeneration)
                await refreshGroupChatUnreadIfDue()
            }
            // away 조각이 아예 안 온 v2 응답(서버가 칸을 안 실음)은 '모른다'로 접지 않고 지금처럼 away_sync 를 따로 부른다 —
            // 접으면 정책이 비어 자리 비움 마감이 조용히 멈춘다.
            guard payload.awayIncluded else { return .fallback }
            return .fromTick(away: payload.away, ownerUserID: ownerUserID, generation: generation)
        }
    }

    /// 과부하 중 하트비트 간격 상한(초). 근무 중 (b) 틱에서 마지막 성공 하트비트 **와 마지막 시도**가 둘 다 이보다 오래됐을 때만
    /// 레거시 하트비트를 한 번 보낸다. 서버 스캐빈저(`close_abandoned_work_sessions`)의 10분 공백 마감보다 한참 안쪽이라,
    /// 서버가 일부 요청만 받아 주는 동안에도 살아 있는 근무가 방치로 닫히지 않는다. 틱이 30초라 실제 간격은 120~150초다.
    static let overloadHeartbeatMaxGapSeconds: TimeInterval = 120

    /// (b) 과부하·도달 불가 틱(실패 직후 또는 백오프 중)의 전부: 팀 조회(refreshTeamStatus)·away 요청을 **내지 않는다**.
    /// 근무 중(`startedAt != nil`)이고 마지막 성공 하트비트·마지막 하트비트 시도가 둘 다 120초보다 오래됐을 때만
    /// `sendHeartbeatIfWorking()` 한 번 — 세션 소유·흡수 맥·`confirmedSessionID` 게이트는 그 함수 안의 것을 그대로 탄다
    /// (유령 하트비트 방지 그대로). 시도로도 묶는 이유: 성공만 보면 장애가 이어지는 동안 120초 뒤부터 **매 틱**(30초)
    /// 상태 + 기기 주장 2건이 나가, 평시 work_tick(30초에 1건)보다 요청이 늘어난다(실패한 시도도 시도로 센다).
    /// away 는 `.overloaded` 로 넘겨 `finishWorkTick` 이 같은 가드로 "모른다" 접기를 한다.
    private func holdTickDuringOverload(ownerUserID: String, generation: Int) async -> WorkTickAwayHandoff {
        let now = clock()
        if startedAt != nil,
           now.timeIntervalSince(lastHeartbeatSucceededAt) > Self.overloadHeartbeatMaxGapSeconds,
           now.timeIntervalSince(lastHeartbeatAttemptAt) > Self.overloadHeartbeatMaxGapSeconds {
            await sendHeartbeatIfWorking()
        }
        guard generation == sessionGeneration else { return .skipped }
        return .overloaded(ownerUserID: ownerUserID, generation: generation)
    }

    /// 폴링 본문에서 되맞춤 뒤에 부른다: RPC 로 받은 away 조각을 **기존 refreshAwayStateIfNeeded 와 같은 가드**로
    /// 반영하거나(세션 없음 → 비움 / 비근무 120초 스로틀 안 → 무시 / 스탬프 → 세대·계정 확인 → applyAwaySync),
    /// 폴백이면 그 함수를 그대로 부른다. 스로틀 판정의 `startedAt` 은 이 시점(팀 상태 반영 **뒤**) 값이다 — 기존과 같다.
    /// 비근무 스로틀을 유지하는 이유: work_tick 은 조각을 매 틱 실어 오지만, "비근무에선 2분에 한 번만 판정 재료를
    /// 갱신한다" 는 클라의 반영 의미까지 바꾸지 않기 위해서다(요청 수와 무관한 의미 축).
    func finishWorkTick(_ handoff: WorkTickAwayHandoff) async {
        let away: AwaySyncResponse?
        let ownerUserID: String
        let generation: Int
        switch handoff {
        case .skipped:
            return
        case .fallback:
            await refreshAwayStateIfNeeded()
            return
        case .fromTick(let piece, let owner, let captured):
            away = piece
            ownerUserID = owner
            generation = captured
        case .overloaded(let owner, let captured):
            // 과부하 — 조각이 없는 것과 같다(아래 else 갈래). 가드는 `.fromTick` 과 한 벌이다.
            away = nil
            ownerUserID = owner
            generation = captured
        }
        let now = clock()
        guard let session else {
            clearAwayState()
            return
        }
        if startedAt == nil, now.timeIntervalSince(lastAwaySyncAt) < Self.awaySyncIdleThrottleSeconds {
            return
        }
        lastAwaySyncAt = now
        guard generation == sessionGeneration, session.userID == ownerUserID else { return }
        if let away {
            applyAwaySync(await service.awaySync(from: away))
        } else {
            // 조각이 비어 왔다(또는 과부하로 못 받았다) — 기존 네트워크 실패와 같은 "모른다" 로 접는다(정책을 비워 마감을 멈춘다).
            awayPolicy = nil
            awayOpenSession = nil
        }
    }

    /// 팝오버 즉시 새로고침(activateStoredSession fast path, 15초 신선도 스로틀 뒤)의 팀 상태 1회.
    /// 가용하면 `p_heartbeat=false` 의 work_tick 1건(쓰기 0 — 지금도 refreshTeamStatus 는 하트비트를 안 보낸다),
    /// 아니면 기존 `refreshTeamStatus()`. away/meta 조각은 **반영하지 않는다** — 기존 fast path 도 팀 상태만 받았다.
    /// 과부하 게이트도 폴링과 한 벌이다: 백오프 중이면 네트워크를 내지 않고, (b) 실패면 `refreshTeamStatus()` 로 펼치지 않는다
    /// (팝오버를 여닫는 손이 과부하인 서버에 팀 GET 4건씩을 얹지 않게). 화면은 마지막으로 받은 팀 상태 그대로다.
    func refreshTeamStatusOnDemand() async {
        // 팝업 즉시 새로고침 · 카드를 열 때 새로 받기 — 쉬었거나(held) 못 읽고 끝나면 '받기 끊김'을 적는다(12-06 검토 H-1).
        let boardAttempt = beginGroupBoardAttempt()
        defer { endGroupBoardAttempt(boardAttempt) }
        let route = workTickRoute
        guard Self.workTickEnabled, session != nil, route != .none else {
            await refreshTeamStatus()
            return
        }
        if await readTeamStatusViaWorkTick(route: route, skipAfterTransientFailure: false) == .notRead {
            workTickGate(for: route).recordFallback()
            await refreshTeamStatus()
        }
    }

    /// `p_heartbeat=false` 틱 한 건으로 현황을 읽어 반영한다(쓰기 0) — 팝오버 즉시 새로고침과 refreshTeamStatus 의 v2 갈래가 같이 쓴다.
    /// 게이트 판정 · 실패 분류는 30초 틱과 한 벌이다. 폴백 카운터는 부르는 쪽이 올린다(안쪽 읽기가 두 번 세지 않게).
    enum TickStatusRead: Equatable {
        /// 받아서 반영했다.
        case applied
        /// 일부러 쉬었다 — 과부하 백오프 · (b) 실패 · 426 · 취소. 지금 길로 펼치지 않는다(과부하인 서버에 GET 넷을 얹지 않게).
        case held
        /// 이번엔 틱으로 못 읽었다 — 꺼짐 · 15분 정지 · 일시 실패. 부르는 쪽이 지금 길로 펼칠지 정한다.
        case notRead
    }

    /// `skipAfterTransientFailure`: 방금 일시 실패한 틱을 곧바로 다시 두드리지 않는다(refreshTeamStatus 의 v2 갈래 — 30초 틱이 실패해
    /// 지금 길로 펼친 자리에서 같은 틱에 v2 가 두 번 나가지 않게. 다음 틱이 성공하면 실패 수가 0 으로 돌아온다). 팝오버 즉시
    /// 새로고침은 false — 지금 바이트 그대로.
    private func readTeamStatusViaWorkTick(route: WorkTickRoute, skipAfterTransientFailure: Bool) async -> TickStatusRead {
        let gate = workTickGate(for: route)
        switch gate.availability(now: clock()) {
        case .available:
            break
        case .disabled, .suspended:
            return .notRead
        case .backingOff:
            return .held
        }
        if skipAfterTransientFailure, gate.snapshot.consecutiveTransientFailures > 0 { return .notRead }
        let generation = sessionGeneration
        let writeGeneration = workStateWriteGeneration
        let goalWriteGeneration = teamGoalWriteGeneration
        let outcome = await performWorkTick(
            route: route, heartbeat: false, sessionID: nil, deviceID: nil,
            openedSession: false, lastInputAt: nil, includeMeta: false
        )
        switch outcome {
        case .cancelled, .overloaded, .updateRequired:
            return .held
        case .failed:
            return .notRead
        case .success(let payload):
            await applyFetchedTeamStatuses(payload.members, generation: generation, writeGeneration: writeGeneration)
            if let board = payload.board, generation == sessionGeneration {
                adoptGroupBoardSnapshot(board, goalWriteGeneration: goalWriteGeneration)
            }
            return .applied
        }
    }

    // MARK: - 30초 통합의 길 고르기 (그룹 개편 — work_tick_v2, 계약 판 1 §3-3 · §13-6 A)

    /// 30초 통합을 어느 함수로 내는가.
    enum WorkTickRoute: Equatable {
        /// work_tick_v2 — 하트비트에 팀이 없다(사람 키). `viewTeamID` = 현황을 볼 그룹(없으면 board 없음).
        case v2(viewTeamID: String?)
        /// 옛 work_tick(p_team_id) — 지금 길.
        case v1(teamID: String)
        /// 통합 대상 아님(무소속 · 사람 키 문 닫힘) — 기존 함수들로.
        case none

        var isV2: Bool {
            if case .v2 = self { return true }
            return false
        }
    }

    /// 길 고르기 — **v2 는 사람 키 문(`features.person_work`)이 열렸을 때만**, 그리고
    ///  · 그룹 모드(켜는 날 뒤 · 숨김 계정은 Phase B) — 옛 work_tick 은 켜는 날 실행권을 잃는다(계약 §0-5 2번), 또는
    ///  · 팀이 없는 사람 — 옛 work_tick 은 하트비트에 팀이 필요하다.
    /// 켜는 날 전(legacy)의 팀 있는 사람은 문이 열려 있어도 **지금 work_tick** 그대로다: legacy 에서 v2 의 board 는
    /// `not_enabled`(§13-6 A)라 팀 현황을 받으려면 GET 넷을 더 내야 한다(30초에 1건 → 5건, 10-29 과부하 사고의 그 모양).
    /// 옛 work_tick 의 팀 키 하트비트는 G02 가 남기는 옛 키 유일 색인 · 팀 맞춤 트리거로 사람 키 줄과 같은 줄에 닿는다(§13-1 #16).
    /// v2 가 이 실행 동안 꺼졌으면(함수 없음 · 403 · 계약 불일치) 옛 길 · 기존 함수로 내려간다.
    var workTickRoute: WorkTickRoute {
        let gates = groupGates
        if gates.personWorkKeys,
           gates.isGroupMode || currentTeamID == nil,
           workTickV2Gate.snapshot.disabledReason == nil {
            return .v2(viewTeamID: currentTeamID)
        }
        if let teamID = legacyWorkTickTeamID { return .v1(teamID: teamID) }
        return .none
    }

    /// 그 길의 가용성 게이트(v2 는 스토어가 따로 든다 — `workTickV2Gate` 주석).
    func workTickGate(for route: WorkTickRoute) -> WorkTickGate {
        route.isV2 ? workTickV2Gate : service.workTickGate
    }

    /// `my_work_state` 를 다시 읽는 간격(초). 닫힌 몫은 세션이 닫힐 때만 바뀌고 그 순간은 `me` 의 열린 세션이 바뀌는 것으로 따로 잡으므로,
    /// 이 간격은 **이 맥이 못 본 근무**(맥이 꺼진 동안 폰에서 켰다 끈 근무)를 잡는 몫이다.
    static let personalWorkStateRefreshSeconds: TimeInterval = 300

    /// 개인의 v2 내 줄이 쓴 마지막 `my_work_state` 닫힌 몫. 계정 · 받은 날 · 그때 `me` 의 열린 세션과 함께 든다.
    struct PersonalWorkStateCache: Equatable {
        let userID: String
        let attemptedAt: Date
        let dayStart: Date
        /// 읽던 때 `me.open_session.id`(소문자). 지금 `me` 와 다르면 그사이 세션이 열렸거나 닫혔다 — 닫힌 몫이 바뀌었으니 다시 읽는다.
        let meOpenSessionID: String?
        let today: Int?
        let week: Int?
    }

    /// 개인(board 에 내 줄 없음)의 오늘 · 이번 주 닫힌 몫. `my_work_state` 는 **필요할 때만** 다시 읽는다 — 처음 · 한국 날짜가 바뀜 ·
    /// 5분 지남 · `me` 의 열린 세션이 읽던 때와 달라짐(폰 · 다른 맥이 근무를 열었거나 끝냈거나 서버가 닫았다 — 흡수가
    /// `accumulatedSeconds = 오늘` 로 그 근무 몫을 받아야 오늘에서 사라지지 않는다). 개인 한 사람의 요청은 30초에 v2 한 건 그대로이고
    /// 5분에 한 번 · 근무가 바뀔 때 한 번이 더해진다.
    /// 실패(네트워크 · 함수 없음 · 426 · 응답 모양)는 v2 틱의 실패로 세지 않는다: 같은 날 · 같은 열린 세션이면 직전 값을, 아니면 nil
    /// (호출부가 이 맥이 아는 오늘로). 던지지 않는다 — v2 틱의 do 블록 안에서 부른다.
    func personalOwnTotals(me: WorkTickV2Response.Me, userID: String, generation: Int) async -> (today: Int, week: Int)? {
        let now = clock()
        let dayStart = TeamWeeklyGoal.koreanDayStart(for: now)
        let meOpen = me.openSession?.id.lowercased()
        let previous = personalWorkStateCache
        let reusable = previous.map { $0.userID == userID && $0.dayStart == dayStart && $0.meOpenSessionID == meOpen } ?? false
        func known(_ cache: PersonalWorkStateCache?) -> (today: Int, week: Int)? {
            guard let cache, let today = cache.today, let week = cache.week else { return nil }
            return (today, week)
        }
        if reusable, let previous, now.timeIntervalSince(previous.attemptedAt) < Self.personalWorkStateRefreshSeconds {
            return known(previous)
        }
        var fetched: (today: Int, week: Int)?
        do {
            let state = try await withSessionRetry { activeSession in
                try await service.fetchMyWorkState(accessToken: activeSession.accessToken)
            }
            fetched = state.flatMap { WorkTickV2Assembler.closedTotals(of: $0, now: clock()) }
            // 그룹 화면(개인 헤더 '이번 주' — WorkTimerStoreGroups.refreshMyWorkStateIfDue)과 같은 칸에 둔다 — 개인의 my_work_state 를
            // 두 곳이 따로 읽지 않게(그쪽은 이 시각으로 5분 하한을 센다).
            if generation == sessionGeneration, session?.userID == userID {
                groupState.myWorkStateFetchedAt = clock()
                if groupState.myWorkState != state { groupState.myWorkState = state }
            }
        } catch {
            if case .cancelled = classifyAuthError(error) { return reusable ? known(previous) : nil }
        }
        guard generation == sessionGeneration, session?.userID == userID else { return nil }
        let totals = fetched ?? (reusable ? known(previous) : nil)
        personalWorkStateCache = PersonalWorkStateCache(
            userID: userID, attemptedAt: now, dayStart: dayStart, meOpenSessionID: meOpen,
            today: totals?.today, week: totals?.week
        )
        return totals
    }

    /// 틱 답에서 만든 `my_work_state`(§13-7 G02b)를 따로 읽은 것과 **같은 칸**(`groupState.myWorkState` · `myWorkStateFetchedAt`)에 넣는다 —
    /// 개인 헤더 '이번 주'(`personalLiveWeeklySeconds`) · 5분 하한(`refreshMyWorkStateIfDue`)이 그대로 읽는다. 늦게 온 옛 계정의 답은 버린다.
    /// 따로 읽던 캐시(`personalWorkStateCache`)는 비운다 — 틱이 칸을 다시 안 주는 날(되돌림) 낡은 닫힌 몫을 5분 동안 다시 쓰지 않게.
    func adoptTickWorkState(_ state: MyWorkState, userID: String, generation: Int) {
        guard generation == sessionGeneration, session?.userID == userID else { return }
        groupState.myWorkStateFetchedAt = clock()
        if groupState.myWorkState != state { groupState.myWorkState = state }
        personalWorkStateCache = nil
    }

    /// board 에 내 줄이 없을 때 내 줄의 이름 — 내 프로필 별명(별명 바꾸기가 고치는 값), 모르면 직전 내 줄 이름, 그것도 없으면 대결
    /// 얼굴(`mine?.name ?? "나"`)과 같은 "나". 빈 글자를 박으면 그 대체가 꺼진다.
    func ownRowFallbackName(userID: String) -> String {
        let nickname = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nickname.isEmpty { return nickname }
        if let previous = teamMembers.first(where: { $0.id == userID })?.name, !previous.isEmpty { return previous }
        return "나"
    }

    /// 옛 work_tick(p_team_id)으로 30초 통합을 낼 팀. **group 모드면 nil** — `workTickRoute` 가 v1 을 고르지 않아 박자 · 팝오버 즉시
    /// 새로고침이 v2(사람 키 문이 열렸으면) 또는 `refreshTeamStatus` → 고른 그룹 현황(`team_status_board` → `groupState.board`)으로 간다.
    ///
    /// 옛 틱의 팀 조각은 옛 표(work_statuses · 세션 GET)로 짓는 명단이라 보드가 없다. 그 길로 가면 보드는 로그인 · 그룹 고르기 ·
    /// 쓰기 직후에만 읽혀 그 값에 굳고, 보드에 기대는 것(근무 비공개 · '연결 끊김' · 역할 · 대화방 안 읽은 수 메우기)이 다 낡는다
    /// (Phase B 숨김 계정 — 켜는 날 전이라 옛 work_tick 이 산다). 켜는 날 뒤엔 옛 work_tick 의 실행권이 거둬져(계약 §0-5 2번)
    /// 어차피 403 → 이 실행 동안 기존 경로다 — 이 문은 그 전 창을 같은 길로 맞춘다.
    var legacyWorkTickTeamID: String? {
        groupGates.isGroupMode ? nil : currentTeamID
    }

    /// work_tick 한 번의 결과. 성공이면 팀 조각을 `assembleTeamStatuses` 로 조립해 함께 돌려준다(4 GET 경로와 같은 함수).
    /// 성공한 틱 하나가 스토어에 넘기는 것(두 길 같은 모양).
    struct WorkTickPayload {
        let members: [TeamMemberStatus]
        let away: AwaySyncResponse?
        /// 응답에 away 조각 자리가 있었는가. 옛 work_tick 은 늘 참(조각이 비면 '모른다'로 접는 지금 규약), v2 는 칸이 왔을 때만.
        let awayIncluded: Bool
        let meta: WorkTickResponse.Meta?
        /// v2 의 고른 그룹 현황 원본(group 모드 · ok 일 때만). 옛 work_tick 은 nil — `adoptGroupBoardSnapshot` 이 받는다.
        var board: GroupBoard? = nil
    }

    enum WorkTickCallOutcome {
        case success(WorkTickPayload)
        /// 426(`AING_UPDATE_REQUIRED`) — 걸쇠만 섰다. 게이트 실패로 세지 않고, 옛 길로 펼치지도 않는다.
        case updateRequired
        /// 계약 실패(a)·그 밖의 일시 실패(c) — 호출부가 기존 경로로 즉시 재수행한다.
        case failed
        /// 과부하·도달 불가(b) — 게이트가 백오프를 세웠다. 호출부는 기존 경로로 펼치지 않는다.
        case overloaded
        case cancelled
    }

    /// 요청 조립·발사·실패 분류(게이트 갱신)까지. 상태 반영은 호출자가 한다(성공 하트비트 시각 기록만 여기서 한다).
    /// `p_seen_at`/`p_since`/조립 `now` 는 **벽시계**(기존 upsertStatus 의 `Date()`·fetchTeamStatuses 의 `now: Date()`
    /// 그대로)이고, 게이트의 시각만 주입 시계(clock)다 — 15분 정지·백오프의 만료를 테스트가 시계 전진으로 재현한다.
    private func performWorkTick(
        route: WorkTickRoute,
        heartbeat: Bool,
        sessionID: String?,
        deviceID: String?,
        openedSession: Bool,
        lastInputAt: Date?,
        includeMeta: Bool
    ) async -> WorkTickCallOutcome {
        let wall = Date()
        let gate = workTickGate(for: route)
        let generation = sessionGeneration
        // 내 줄이 board 에 없을 때(그룹 없음) `my_work_state` 도 못 받으면 v2 조립이 쓰는 오늘 닫힌 몫 — 지금 로컬이 아는 값 그대로
        // (흡수가 0 으로 밀지 않게).
        let ownTodayFallback = accumulatedDayStart == TeamWeeklyGoal.koreanDayStart(for: clock()) ? accumulatedSeconds : 0
        let ownerUserID = session?.userID
        do {
            let payload: WorkTickPayload
            switch route {
            case .v1(let teamID):
                let request = await service.makeWorkTickRequest(
                    teamID: teamID,
                    heartbeat: heartbeat,
                    sessionID: sessionID,
                    deviceID: deviceID,
                    openedSession: openedSession,
                    lastInputAt: lastInputAt,
                    includeMeta: includeMeta,
                    now: wall
                )
                let response = try await withSessionRetry { activeSession in
                    try await service.workTick(accessToken: activeSession.accessToken, request: request)
                }
                var serverNow: Date?
                if let raw = response.serverNow { serverNow = await service.parseDate(raw) }
                gate.recordSuccess(serverNow: serverNow, localNow: Date())
                // 하트비트를 실은 틱의 성공 = 서버가 그 하트비트를 썼다(하트비트가 실패하면 RPC 전체가 실패한다 — 위 doc).
                // 세대가 바뀌었으면(로그아웃·재로그인 중 늦게 온 응답) 옛 계정의 성공을 새 계정의 시각에 찍지 않는다.
                if heartbeat, generation == sessionGeneration { lastHeartbeatSucceededAt = clock() }
                let members = await service.assembleTeamStatuses(
                    rows: response.statuses ?? [],
                    active: response.sessionsActive ?? [],
                    weekly: response.sessionsWeekly ?? [],
                    devices: response.devices ?? [],
                    now: wall
                )
                payload = WorkTickPayload(members: members, away: response.away, awayIncluded: true, meta: response.meta)
            case .v2(let viewTeamID):
                let request = await service.makeWorkTickV2Request(
                    heartbeat: heartbeat,
                    sessionID: sessionID,
                    deviceID: deviceID,
                    openedSession: openedSession,
                    lastInputAt: lastInputAt,
                    viewTeamID: viewTeamID,
                    includeMeta: false,
                    now: wall
                )
                let response = try await withSessionRetry { activeSession in
                    try await service.workTickV2(accessToken: activeSession.accessToken, request: request)
                }
                gate.recordSuccess(serverNow: response.now?.date, localNow: Date())
                if heartbeat, generation == sessionGeneration { lastHeartbeatSucceededAt = clock() }
                var members: [TeamMemberStatus] = []
                if let ownerUserID {
                    // 틱 답의 me 에 오늘 · 이번 주가 실려 왔으면(§13-7 G02b) 그 값이 곧 my_work_state 다 — 같은 한 칸에 넣고
                    // 이 박자의 my_work_state 따로 묻기(5분마다 · 근무가 바뀔 때)를 건너뛴다. 칸이 없으면(옛 서버) 아래 지금 길 그대로.
                    let tickWorkState = WorkTickV2Assembler.myWorkState(from: response)
                    if let tickWorkState { adoptTickWorkState(tickWorkState, userID: ownerUserID, generation: generation) }
                    // board 에 내 줄이 없으면(개인) 내 줄의 화면 값을 스토어가 아는 것으로 채운다 — 이름 = 내 별명, 오늘 · 이번 주 =
                    // my_work_state 닫힌 몫(필요할 때만 읽는다), 못 받았으면 로컬 오늘(이번 주도 그 하한). 0 · 빈 이름을 박지 않는다.
                    var totals: (today: Int, week: Int)?
                    if let me = response.me, !WorkTickV2Assembler.boardHasRow(for: ownerUserID, in: response) {
                        if let tickWorkState {
                            totals = WorkTickV2Assembler.closedTotals(of: tickWorkState, now: wall)
                        } else {
                            totals = await personalOwnTotals(me: me, userID: ownerUserID, generation: generation)
                        }
                    }
                    let fallback = WorkTickV2Assembler.OwnRowFallback(
                        name: ownRowFallbackName(userID: ownerUserID),
                        avatarURL: teamMembers.first { $0.id == ownerUserID }?.avatarURL,
                        todaySeconds: totals?.today ?? ownTodayFallback,
                        weekSeconds: totals?.week ?? ownTodayFallback
                    )
                    members = WorkTickV2Assembler.teamMembers(response, userID: ownerUserID, ownFallback: fallback, now: wall,
                                                              memberFallbackName: rosterFallbackName)
                }
                payload = WorkTickPayload(
                    members: members, away: response.away, awayIncluded: response.away != nil, meta: nil,
                    board: response.board.flatMap { $0.status == nil || $0.status == .ok ? $0 : nil }
                )
            case .none:
                // 부르는 쪽이 이미 걸렀다(통합 대상 아님) — 기존 경로로.
                return .failed
            }
            return .success(payload)
        } catch SupabaseWorkServiceError.updateRequired {
            // 426 — 걸쇠는 서비스가 세웠다(막기 화면이 읽는다). 게이트 실패로 세지 않는다: 세면 연속 3회에 15분 정지 · 폴백으로
            // 펼친 요청들이 같은 426 을 또 맞는다(설계 §4-6 · 막기 판정은 걸쇠 한 곳).
            return .updateRequired
        } catch let failure as WorkTickFailure {
            let now = clock()
            switch failure {
            case .functionMissing(let code):
                gate.disable(reason: "404 함수 없음\(code.map { " \($0)" } ?? "")", at: now)
            case .forbidden(let code):
                gate.disable(reason: "403 실행권 없음\(code.map { " \($0)" } ?? "")", at: now)
            case .contractMismatch(let version):
                gate.disable(reason: "계약 v=\(version.map { String($0) } ?? "없음")", at: now)
            case .undecodable:
                gate.disable(reason: "응답 해석 실패", at: now)
            case .serverError(let status, let code):
                let reason = "HTTP \(status)\(code.map { " \($0)" } ?? "")"
                // 502·503·504·520~524 와 500 + 과부하 코드는 (b) — 백오프만 세우고 펼치지 않는다. 그 밖의 500 은 (c).
                if WorkTickGate.isOverload(failure) {
                    gate.recordOverloadFailure(reason: reason, at: now)
                    return .overloaded
                }
                gate.recordTransientFailure(reason: reason, at: now)
            case .rejected(let status, let code):
                let reason = "HTTP \(status)\(code.map { " \($0)" } ?? "")"
                // 408·429 는 "지금 더 보내지 마라" — (b) 로 백오프한다(WorkTickGate.isOverload). 그 밖의 거절은 (c).
                if WorkTickGate.isOverload(failure) {
                    gate.recordOverloadFailure(reason: reason, at: now)
                    return .overloaded
                }
                gate.recordTransientFailure(reason: reason, at: now)
            }
            return .failed
        } catch {
            // 취소는 실패로 세지 않는다(팝오버 빨리 닫기·루프 취소). 서버에 닿지 못한 URLError(시간 초과·연결 실패·오프라인 등)는
            // (b) 과부하·도달 불가 — 펼쳐도 같은 벽에 7번 부딪힐 뿐이다. 그 밖(그 밖의 URLError·토큰 갱신 실패)은 (c) 일시 실패다 —
            // 폴백 경로가 같은 오류를 만나 기존 문구 규약대로 알린다.
            if case .cancelled = classifyAuthError(error) { return .cancelled }
            if let urlError = error as? URLError, WorkTickGate.isOverload(urlError) {
                gate.recordOverloadFailure(reason: "URLError \(urlError.code.rawValue)", at: clock())
                return .overloaded
            }
            gate.recordTransientFailure(reason: (error as? URLError).map { "URLError \($0.code.rawValue)" } ?? "\(type(of: error))", at: clock())
            return .failed
        }
    }

    /// work_tick 의 `meta` 조각 반영 — refreshTeamMeta(WorkTimerStoreAuth)와 같은 규약: != 가드, 목표는
    /// 발사 전 세대와 같을 때만(스냅백 방지), 정상 0행(무소속)은 여기서 처리하지 않는다. 참여코드는 `invite_code`
    /// 조각이 있을 때만 반영한다(0행 = nil 확정, 조각 자체가 없으면 기존 값 유지 — loadMyInviteCode 와 같다).
    func applyTeamMeta(_ meta: WorkTickResponse.Meta, goalWriteGeneration: Int) {
        // group 모드의 팀 칸은 '고른 그룹'의 거울이다 — 옛 틱의 첫 멤버십 줄로 덮으면 고른 그룹이 첫 그룹으로 튄다.
        guard !groupGates.isGroupMode else { return }
        guard let row = meta.memberships?.first else { return }
        let membership = service.membership(from: row)
        if currentTeamID != membership.teamID { currentTeamID = membership.teamID }
        if teamName != membership.teamName { teamName = membership.teamName }
        if teamGoalWriteGeneration == goalWriteGeneration {
            let newGoal = membership.goalHours * 3600
            if teamGoalSeconds != newGoal { teamGoalSeconds = newGoal }
            reconcileInsightsGoal()
        }
        if teamRole != membership.role { teamRole = membership.role }
        if let codes = meta.inviteCode {
            let code = codes.first?.inviteCode
            if myTeamInviteCode != code { myTeamInviteCode = code }
        }
    }

    /// 설정 창 · 제보 첨부 한 줄(진단 전용 — syncMessage 에 폴백 사유를 싣지 않는다).
    /// **지금 쓰는 길의 게이트**를 읽는다(0.4.9 S02): 그룹 모드 · 개인은 work_tick_v2 로 보내고 성공도 `workTickV2Gate` 에만 센다
    /// (workTickGate(for:)) — 옛 게이트(`service.workTickGate`)를 읽던 때는 그룹 모드에서 늘 '성공 0회 · 폴백 0회'였다(12-07 · 12-16 ·
    /// 12-17 제보 첨부). v2 길이면 앞에 `v2 · ` 를 붙여 어느 게이트인지 가른다. 이 실행 동안 v2 가 꺼져 옛 길로 내려갔으면 옛 게이트 줄
    /// 끝에 그 까닭을 붙인다(꺼진 까닭이 진단의 요점이다 — 옛 길 줄만 보이면 v2 가 왜 안 쓰였는지 모른다).
    var workTickDiagnosticsLine: String {
        let now = clock()
        let route = workTickRoute
        if route.isV2 {
            return "v2 · " + workTickGate(for: route).diagnosticsLine(now: now)
        }
        let line = workTickGate(for: route).diagnosticsLine(now: now)
        if let reason = workTickV2Gate.snapshot.disabledReason {
            return line + " · v2 꺼짐(\(reason))"
        }
        return line
    }

    /// 팀의 이번 주 1인당 평균 근무 초(총합 ÷ 인원). 리그 표시(TeamLeaderboardEntry.averageSeconds)와 같은 규약이라
    /// 화면에 보이는 진행률과 축하 발화 기준이 어긋나지 않는다. 인원 0(로드 전)이면 0.
    func teamWeeklyAverageSeconds(now: Date = Date()) -> Int {
        // 팀이 없으면 팀 평균도 없다 — 개인의 v2 내 줄(흡수용) 하나가 '팀 목표 달성' 축하를 내지 않게(지금 무소속은 명단이 비어 0).
        guard currentTeamID != nil, !teamMembers.isEmpty else { return 0 }
        let total = teamMembers.reduce(0) { $0 + $1.liveWeeklyDurationSeconds(now: now) }
        return total / teamMembers.count
    }

    /// 팀 목록 반영 직후 호출. 팀원 출근 인사(offWork→working 전이)와 팀 주간 목표 100% 돌파를 감지해
    /// 리액션을 트리거한다. 첫 로드는 전이로 치지 않는다(seed 만 하고 인사/축하 없음).
    func detectTeamReactions() {
        let now = Date()
        let names = greetingDetector.detect(members: teamMembers, selfID: session?.userID, now: now)
        // 그룹마다 알림 끄기(NT-01) — 감지(시드)는 그대로 돌리고 말풍선만 건너뛴다. legacy 는 늘 띄운다.
        if selectedGroupAllowsGreetings {
            for name in names {
                onReactionTrigger?(.greeting(name: name))
            }
        }

        // 주간 목표는 팀 총합이 아니라 "각자 이번 주 이만큼"인 1인당 약속이다. 그래서 달성 판정도 리그와 같은
        // 1인당 평균(총합 ÷ 인원) 기준으로 본다 — 총합을 1인당 목표와 견주면 인원이 많을수록 일찍 터져서,
        // 5명 팀에 60시간 목표면 각자 12시간만 해도 축하가 나가던 오발화가 있었다.
        let complete = TeamWeeklyGoal(
            workedSeconds: teamWeeklyAverageSeconds(now: now),
            goalSeconds: teamGoalSeconds
        ).isComplete
        defer { teamGoalComplete = complete }
        // 첫 관측(nil)은 전이로 치지 않는다. 미완료→완료 로 바뀌는 순간에만, 1일 1회 축하한다.
        // 그룹마다 축하 끄기(NT-01)는 하루치 장부를 쓰기 **전에** 거른다(끈 날 소비해 버리면 켠 뒤에도 그날은 안 뜬다).
        if teamGoalComplete == false, complete, selectedGroupAllowsCelebration,
           milestoneTracker.fireIfNeeded(MilestoneTracker.teamGoalKey, now: now) {
            // ★ `.milestone` 이 아니라 `.goalAchieved` 다. 실사용 신고("주간 목표 달성이 1시간 근무와
            //   똑같아 보인다")의 원인이 정확히 이 한 줄이었다 — 같은 폴짝, 같은 색종이, 말풍선 없음.
            //   **onRewardTrigger 가 아니라 기존 채널을 그대로 탄다**: 이 감지는 근무 여부와 무관한
            //   폴링에서 도는데, 비근무·숨김 사용자가 팀원의 달성 때문에 8초 팝업을 맞으면 안 된다.
            //   보상 채널(shouldBeVisible 우회)은 **내 재화가 실제로 늘었을 때**만 쓴다.
            onReactionTrigger?(.goalAchieved)
        }
    }

    /// 10분 넘게 하트비트가 끊긴(방치) 팀원이 있으면 서버 스캐빈저 RPC(close_abandoned_work_sessions)를
    /// 발사해 그 세션들을 마지막 신호 시각으로 마감하게 한다. 서버 cron 이 주 경로이고, 이건 "누군가
    /// 팝오버를 보고 있는 동안 더 빨리" 정리해 주는 보정이다. 5분 스로틀로 폴링마다 난사하지 않는다.
    /// stale 판정은 자기/타인을 가리지 않고 동일 규칙(신호 공백 > 10분)으로 본다 — 살아 있는 내 앱은
    /// 하트비트가 가므로 정상적으론 대상이 되지 않는다. 성공하면 정리 결과를 반영하려 팀을 한 번 더 새로고침한다.
    func scavengeAbandonedTeamSessionsIfNeeded(now: Date = Date()) {
        let hasAbandoned = teamMembers.contains { member in
            guard case .staleWorking = member.presence(now: now),
                  let seen = member.lastSeenAt ?? member.updatedAt
            else {
                return false
            }
            return now.timeIntervalSince(seen) > Self.abandonedSessionThresholdSeconds
        }
        guard hasAbandoned, now.timeIntervalSince(lastScavengeAt) >= Self.scavengeThrottleSeconds else {
            return
        }
        lastScavengeAt = now
        let generation = sessionGeneration
        Task { @MainActor in
            do {
                _ = try await withSessionRetry { activeSession in
                    try await service.closeAbandonedSessions(accessToken: activeSession.accessToken)
                }
                guard generation == sessionGeneration else { return }
                await refreshTeamStatus()
            } catch {
                // 실패는 조용히 무시한다(서버 cron 이 주 경로 — 다음 주기에 자연히 재시도).
            }
        }
    }

    /// 팀 리그 순위를 로드한다(Task 발사). 페이지를 여는 순간과 재조회 버튼에서 호출한다.
    func loadLeaderboard() {
        Task { @MainActor in await performLoadLeaderboard() }
    }

    /// **팝오버가 열려 있고** 리그 페이지가 노출 중일 때만 순위를 갱신한다(30초 refresh 루프에서 호출).
    /// isLeaderboardVisible 은 팝오버를 닫아도 내려가지 않는다('마지막으로 본 패널' 복원용). 이 플래그만 보면
    /// 닫힌 팝오버가 리그 RPC 를 30초마다 두드린다(v0.2.38 Q7 계측). 다시 열리는 순간의 1회 갱신은
    /// setMenuPresented(true) 의 loadLeaderboard() 가 맡는다. 목표 변경(updateTeamGoal)의 호출은 열린 팝오버 안이다.
    func refreshLeaderboardIfVisible() async {
        guard isMenuPresented, isLeaderboardVisible else { return }
        // ① 주 롤오버 되돌림 — 팝오버를 **연 채** 월요일 0시를 넘기는 경로는 여기뿐이다(토글도 재오픈도 안 지난다).
        //    되돌리지 않으면 아래 가드가 곧바로 막아 갱신이 영영 멈추고, 그 순간의 표(이번 주 숫자)가 과거 주 문구를
        //    달고 굳는다 — "굳은 화면이 이번 주 숫자를 '그 주'라고 적는다"가 정확히 이 자리다.
        revertLeagueWeekIfRolledOver()
        // ② 과거 주는 **종료된 세션만** 세므로(서버 계약) 30초마다 다시 물어도 같은 표가 온다 —
        //    주기 갱신은 이번 주에만 돈다. 과거 주 표는 ◂ ▸ 를 누른 그 순간 한 번 받아 캐시로 산다.
        guard TeamLeagueWeekNavigator.isCurrentWeek(leagueWeekKey, now: clock()) else { return }
        await performLoadLeaderboard()
    }

    /// team_weekly_leaderboard RPC 로 순위를 받아 1인당 평균 근무시간 내림차순(동률 시 이름)으로
    /// 정렬해 반영한다. 목표가 1인당이라 정렬 기준도 총합이 아니라 평균이다. 서버 정렬은 신뢰하지 않고
    /// 클라에서 다시 정렬한다. 실패 시 안내만 남긴다.
    func performLoadLeaderboard() async {
        guard session != nil else { return }
        let generation = sessionGeneration
        // 보고 있는 주(◂ ▸ 로 이동, 기본은 이번 주)를 조회한다 — 이번 주로 하드코딩하면 지난 주 보기가 무력화된다.
        // 주 키 → 서버 오프셋 환산은 여기 한 번뿐이다(접힘을 한 자리에서만 다룬다).
        let weekKey = leagueWeekKey
        let weekOffset = TeamLeagueWeekNavigator.offset(forKey: weekKey, now: clock())   // 스토어 시계(syncLeagueWeekToCurrent 참고)
        // 진행중 표시는 **보여 줄 표가 없을 때만** 세운다. 이 값은 화면이 실제로 읽는 관찰 대상이라, 이미 그려진
        // 표를 새로 고치는 30초 주기 갱신에서 올렸다 내리면 **한 주기마다 뷰가 두 번 공짜로 무효화된다**
        // (화면 글자는 한 자도 안 바뀐다 — "불러오는 중…"은 빈 목록 자리에만 쓰이므로). 주를 옮기는 쪽은
        // `stepLeagueWeek` 가 목록을 비우고 이 값을 먼저 세우므로 여기선 이미 비어 있다.
        let showsLoading = leaderboard.isEmpty
        if showsLoading, !leagueLoading { leagueLoading = true }
        if leagueFailed { leagueFailed = false }
        // 조회가 끝나면(성공·실패·취소 무관) 진행중 표시를 내린다. 그 사이 주가 바뀌었으면 새 조회가 이미 켜 둔
        // 표시라 건드리지 않는다 — 연달아 ◂ 를 눌러도 "불러오는 중…"이 끊기지 않는다(토큰 순위판과 같은 규약).
        defer { if showsLoading, weekKey == leagueWeekKey, leagueLoading { leagueLoading = false } }
        do {
            // legacy = 지금 team_weekly_leaderboard 그대로, group = team_league(WorkTimerStoreGroups — 같은 모양으로 접음).
            let page = try await withSessionRetry { activeSession in
                try await fetchLeaguePageForCurrentMode(accessToken: activeSession.accessToken, weekOffset: weekOffset)
            }
            guard generation == sessionGeneration else { return }
            let sorted = page.entries.sortedByAverageDescending()

            // ── 옛 서버(p_week_offset 을 모름) ── 돌아온 행은 **이번 주**다. 보던 주를 되돌리고 화살표를 접는다.
            // 이 갈래가 없으면 화면에 "9월 15일 주"라고 적힌 이번 주 표가 뜬다(가장 나쁜 실패 모양).
            guard page.supportsWeekOffset else {
                if leagueWeekOffsetSupported { leagueWeekOffsetSupported = false }
                let current = TeamLeagueWeekNavigator.currentKey(clock())
                if leagueWeekAnchor != current { leagueWeekAnchor = current }
                if leagueWeekKey != current {
                    leagueWeekKey = current
                    leagueWeekCache.removeAll()
                }
                leagueWeekCache[current] = sorted
                if leaderboard != sorted { leaderboard = sorted }
                // 주 키를 바꾼 뒤라 위 defer 의 가드가 안 맞을 수 있다 — 진행중 표시를 여기서 직접 내린다.
                if leagueLoading { leagueLoading = false }
                return
            }
            if !leagueWeekOffsetSupported { leagueWeekOffsetSupported = true }

            // 서버가 답한 주를 우선한다. 우리가 물은 주와 다를 수 있는 경우는 하나 — 조회 중에 월요일 0시를 넘겨
            // 서버가 센 '이번 주'가 우리가 계산한 주와 어긋난 때다. 그땐 제목이 거짓말을 하지 않게 서버를 따른다.
            let answered = page.serverWeekStart ?? weekKey
            leagueWeekCache[answered] = sorted
            // 응답이 오는 사이 ◂ ▸ 로 주를 옮겼으면 이 응답은 낡은 주의 것이라 화면에는 반영하지 않는다
            // (위에서 캐시에는 이미 넣었다 — 그 주로 돌아오면 곧바로 보인다). 주 이동 스냅백 방지.
            guard weekKey == leagueWeekKey else { return }
            if answered != leagueWeekKey {
                leagueWeekKey = answered
                // ★ 주 키를 바꾼 뒤라 위 defer 의 가드(weekKey == leagueWeekKey)가 **더는 맞지 않는다** —
                //   여기서 직접 내리지 않으면 "불러오는 중…"이 영원히 남는다. 옛 서버 갈래(아래)는 이미 그렇게
                //   고쳐져 있었는데 이 쌍둥이 갈래만 빠져 있었다(주 경계를 넘기며 조회하면 실제로 밟는다).
                //   기준선도 함께 옮긴다: 서버가 답한 주가 곧 서버의 '이번 주'라, 그대로 두면 다음 틱이 한 번 더 버린다.
                if answered == TeamLeagueWeekNavigator.currentKey(clock()) { leagueWeekAnchor = answered }
                if leagueLoading { leagueLoading = false }
            }
            if leaderboard != sorted { leaderboard = sorted }
        } catch {
            // 취소는 실패 문구를 남기지 않고 조용히 빠져나간다 — **보여 줄 표가 있을 때만** 그렇다.
            // 빈 채로 취소되면 화면에는 빈 표만 남는데, 과거 주에서 그건 "그 주엔 근무한 팀이 없었어요"라는
            // **사실 주장**으로 읽힌다(이번 주 빈 표는 동기화 문구라 덜하지만 마찬가지다). 취소도 사용자에겐
            // 못 받은 것이므로, 그 자리는 '못 받았다' + [다시 시도] 로 말한다.
            if case .cancelled = classifyAuthError(error) {
                guard generation == sessionGeneration, weekKey == leagueWeekKey, leaderboard.isEmpty else { return }
                if !leagueFailed { leagueFailed = true }
                return
            }
            guard generation == sessionGeneration else { return }
            // 기다리는 사이 주를 옮겼으면 이 실패는 낡은 주의 것이다(새 조회가 스스로 표시를 세운다).
            guard weekKey == leagueWeekKey else { return }
            if !leagueFailed { leagueFailed = true }
            if syncMessage != "리그 불러오기 실패" { syncMessage = "리그 불러오기 실패" }
        }
    }

    // MARK: - 팀원 이번 달 AI 토큰 보드

    /// 토큰 보드를 로드한다(Task 발사). 페이지를 여는 순간과 팝오버 재오픈에서 호출한다.
    func loadTokenBoard() {
        Task { @MainActor in await performLoadTokenBoard() }
    }

    /// **팝오버가 열려 있고** 토큰 보드 페이지가 노출 중일 때만 보드를 갱신한다(30초 refresh 루프에서 호출).
    /// 가드의 근거는 refreshLeaderboardIfVisible 과 같다(Q7). 재오픈 1회 갱신은 setMenuPresented 의 loadTokenBoard().
    func refreshTokenBoardIfVisible() async {
        guard isMenuPresented, isTokenBoardVisible else { return }
        await performLoadTokenBoard()
    }

    /// 이번 달 토큰 순위를 조회해(앱 사용자 전체 공개 RPC) 정렬(total 내림차순, 동률 이름)해 반영한다.
    /// 행이 자체 완결(이름/아바타 포함)이라 팀원 목록 결합이 없다 — 업로드한 사용자만 뜬다(월초엔 각자 앱이 열리며 자연 등장).
    /// 서버 정렬은 신뢰하지 않고 클라에서 다시 정렬한다. 성공하면 tokenBoardLoaded 를 세워 빈 목록의 '아직 없음' 문구를
    /// 로드 전/실패와 구분한다. 실패는 조용히 — 다음 주기/재오픈에서 다시 시도한다.
    func performLoadTokenBoard() async {
        guard session != nil else { return }
        // 보고 있는 달(‹ › 로 이동 가능, 기본은 이번 달)을 조회한다 — 이번 달로 하드코딩하면 과거 달 보기가 무력화된다.
        let month = tokenBoardMonth
        let generation = sessionGeneration
        // 진행중 표시(‹ › 월 이동 직후 빈 목록 자리에 동기화 문구 대신 "불러오는 중…"을 띄우기 위함).
        if !tokenBoardLoading { tokenBoardLoading = true }
        // 재시도가 시작되면 직전 실패 표시를 내린다 — 다시 "불러오는 중…"으로 돌아가야 [다시 시도] 가 먹힌 것이 보인다.
        if tokenBoardFailed { tokenBoardFailed = false }
        // 이 조회가 끝나면(성공·실패·취소 무관) 진행중 표시를 내린다. 단, 그 사이 달이 바뀌었으면 새 조회가
        // 이미 켜 둔 표시라 건드리지 않는다 — 연달아 ‹ 를 눌러도 "불러오는 중…"이 끊기지 않는다.
        defer { if month == tokenBoardMonth, tokenBoardLoading { tokenBoardLoading = false } }
        // 그룹 개편(RK-01): group 모드는 [그룹 | 전체] 범위를 싣는다(legacy = nil — 지금 바이트). 개인의 [그룹] 판은 요청 없이 빈 판이다
        // ('그룹에 들면 보여요' — WorkTimerStoreGroupRank). 내 '전체 순위 공개' 값은 판을 그리기 전에 한 번 묻는다(60초 하한 · legacy 0건).
        if showsRankScopePicker {
            await loadRankVisibilityIfNeeded()
            guard month == tokenBoardMonth else { return }
        }
        let rankArgs = rankArguments
        let rankKey = rankArgumentsKey
        if rankScopeNeedsGroup {
            if !tokenBoard.isEmpty { tokenBoard = [] }
            if !tokenBoardLoaded { tokenBoardLoaded = true }
            return
        }
        do {
            let rows = try await fetchTokenBoardCoalesced(month: month, scope: rankArgs.scope, teamID: rankArgs.teamID)
            guard generation == sessionGeneration else { return }
            // 응답이 오는 사이 ‹ › 로 달을 옮겼으면 이 응답은 낡은 달의 것이라 버린다(월 이동 스냅백 방지).
            guard month == tokenBoardMonth else { return }
            // 응답이 오는 사이 범위 · 고른 그룹을 바꿨으면 버린다(앞 범위의 줄이 새 범위 밑에 서지 않게).
            guard rankKey == rankArgumentsKey else { return }
            let entries = rows.toTokenBoardEntries().sortedByTotalDescending()
            if tokenBoard != entries { tokenBoard = entries }
            // 성공 로드 완료 표시(빈 목록이어도 '아직 아무도 안 올림'과 로드 전/실패를 구분하기 위함).
            if !tokenBoardLoaded { tokenBoardLoaded = true }
            if tokenBoardFailed { tokenBoardFailed = false }
            // 덤: 순위판을 연 사람은 왕복 한 번 없이 팝오버 행까지 최신화된다(같은 응답에 내 행이 들어 있다).
            // **이번 달을 보고 있을 때만** — ‹ 로 지난 달을 보는 중이면 그 행은 팝오버가 쓸 값이 아니다.
            // 범위가 붙은 판(group 모드)은 내 행이 빠질 수 있다(전체 판 · 스위치 끔) — 덤으로 쓰지 않는다(빈 값으로 밀지 않게).
            if month == TokenUsageMonthKey.current(), rankArgs.scope == nil, let myID = session?.userID {
                // 스탬프는 내 행을 못 찾았어도 찍는다 — 방금 이번 달 보드를 받아 왔다는 사실은 같고,
                // 그래야 팝오버 경로가 같은 RPC 를 한 번 더 쏘지 않는다.
                lastMyTokenRowFetchAt = Date()
                applyMyTokenRowOutcome(TokenRowDisplayRule.outcomeForMyRow(
                    entries: entries, userID: myID, month: month, fetchedAt: lastMyTokenRowFetchAt
                ))
            }
        } catch {
            // 취소(팝오버 빨리 닫기 등)는 실패가 아니다 — 표시를 흔들지 않고 조용히 빠져나간다.
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            // 응답을 기다리는 사이 달을 옮겼으면 이 실패는 낡은 달의 것이다(새 조회가 스스로 표시를 세운다).
            guard month == tokenBoardMonth else { return }
            // 그 외 실패는 반드시 표시로 남긴다. 예전엔 아무 상태도 세우지 않아 (로드 전 + 진행중 아님 + 빈 목록)
            // 조합이 남았고, 그러면 본문 자리에 syncMessage("동기화됨" 등 무관한 문구)가 그대로 떴다(회귀 지점).
            if !tokenBoardFailed { tokenBoardFailed = true }
        }
    }

    /// `token_usage_board` 의 **유일한 발사 지점**(stab-l6, 2026-10-30). 같은 달·같은 세션 세대의 조회가 이미 떠 있으면
    /// 새로 쏘지 않고 그 응답(또는 그 실패)을 함께 받는다.
    ///
    /// 왜: 이 RPC 는 무겁고(운영 평균 200ms · 최대 5.8s, 2026-10-29 장애의 첫 SQL 시간 초과 자리) 느린 동안 PostgREST 연결 하나를
    /// 쥔다. 그런데 순위판 30초 루프(`refreshTokenBoardIfVisible`) · 팝오버 재오픈 킥(`setMenuPresented` → `loadTokenBoard`) ·
    /// 열기 토글 · [다시 시도] · 팝오버 내 행(`loadMyTokenRowIfDue`)이 서로를 모른 채 같은 달을 쏴서, 서버가 느려질수록
    /// 겹친 요청이 쌓였다(응답 8초 동안 재오픈 세 번 = 같은 질의 네 벌). 합쳐도 각 호출자의 사후 처리(달·세대 가드, 내 행 채집)는
    /// 저마다 그대로 돈다 — 합치는 것은 **네트워크 왕복만**이다.
    ///
    /// - 열쇠는 (달, `sessionGeneration`). 계정이 바뀌면 옛 세션의 응답에 붙지 않는다.
    /// - 자리는 조회 Task 가 끝나는 그 순간 스스로 비운다 — 끝난 응답을 다음 주기가 재사용하지 않는다(캐시가 아니다).
    /// - 기다리던 쪽이 취소됐으면 응답이 와도 `CancellationError` 로 빠진다(원래의 '취소 → 조용히' 갈래 그대로).
    ///   공유 조회 자체는 끊지 않는다 — 같이 기다리는 다른 호출자의 응답까지 날리지 않으려는 것이다.
    /// - `joinInFlight == false` 는 붙지 않고 새로 쏜 뒤 자리를 넘겨받는다(업로드 직후 force — 떠 있던 조회엔 방금 값이 없다).
    func fetchTokenBoardCoalesced(month: String, joinInFlight: Bool = true, scope: RankScope? = nil,
                                  teamID: String? = nil) async throws -> [TokenBoardRow] {
        let generation = sessionGeneration
        // 범위(그룹 개편)도 열쇠다 — 그룹 판 조회에 전체 판 호출자가 붙지 않게. legacy 는 빈 열쇠(지금과 같다).
        let scopeKey = scope.map { "\($0.rawValue)|\(teamID ?? "")" } ?? ""
        if joinInFlight, let inFlight = tokenBoardFetchInFlight, inFlight.month == month, inFlight.generation == generation,
           inFlight.scopeKey == scopeKey {
            let rows = try await inFlight.task.value
            try Task.checkCancellation()
            return rows
        }
        let id = UUID()
        let task = Task { @MainActor [weak self] () throws -> [TokenBoardRow] in
            guard let self else { throw CancellationError() }
            defer { if self.tokenBoardFetchInFlight?.id == id { self.tokenBoardFetchInFlight = nil } }
            return try await self.withSessionRetry { activeSession in
                if let scope {
                    return try await self.service.fetchTokenBoard(accessToken: activeSession.accessToken, month: month,
                                                                  scope: scope, teamID: teamID)
                }
                return try await self.service.fetchTokenBoard(accessToken: activeSession.accessToken, month: month)
            }
        }
        // 메인 액터 위라 위 Task 본문은 아래 await 전에는 시작하지 않는다 — 자리를 먼저 세워도 경합이 없다.
        tokenBoardFetchInFlight = TokenBoardFetchInFlight(month: month, generation: generation, id: id, task: task,
                                                          scopeKey: scopeKey)
        let rows = try await task.value
        try Task.checkCancellation()
        return rows
    }

    /// 팝오버 토큰 행이 쓸 **내 행 하나**를 받는다(v0.3.36).
    ///
    /// 같은 `token_usage_board` RPC 를 **언제나 현재 달로** 부르고 내 행만 남긴 뒤 나머지는 버린다.
    /// 새 RPC 를 만들지 않는 이유: 그러면 반올림 나머지 흡수 규칙(20260917160000:663-679 의 `row_number() … = 1` 분기)이
    /// 서버에 **두 벌**이 되고, 이 저장소가 20260911230000 에서 보드/health 두 벌을 한 곳으로 합친 그 함정으로 되돌아간다.
    /// 필요한 값은 이미 이 RPC 출력 16칸 안에 전부 있다(`total` · `codex_effective` · `codex_account_month`=내 몫).
    ///
    /// 이 RPC 는 무겁다(`codex_account_group` 을 전원에 대해 돈다) — 그래서 300초 스로틀 + 업로드 성공 직후 force 다.
    ///
    /// 수집 거부자(`tokenUsageCollect == false`)에게도 이 조회는 **막지 않는다**: 그 사람이 [AI 토큰 순위]를 열면
    /// 어차피 그대로 나가는 읽기이고, 이 맥에서 나가는 새 정보가 한 톨도 없다(프로브·업로드와는 성질이 다르다).
    /// 2026-09-22 실측으로 수집 끔 사용자는 1명이고 그 사람은 2026-09 기기 행도 보드 행도 없다 — 특례를 만들 대상이 없다.
    func loadMyTokenRowIfDue(force: Bool = false, now: Date = Date()) async {
        guard let userID = session?.userID else { return }
        // ★ 순위판이 이번 달을 열어 두고 있으면 **한 번도 쏘지 않는다**. 그쪽이 같은 RPC 를 열림 1회 + 30초 루프로
        //   돌리고 있고, 그 응답에서 내 행을 덤으로 집어 온다(performLoadTokenBoard 끝). 이 가드가 없으면
        //   팝오버를 여는 순간 같은 무거운 RPC 가 **두 번** 나간다(V0238 의 '재오픈 1회 킥' 계약이 그 중복을 잡는다).
        guard !(isTokenBoardVisible && tokenBoardMonth == TokenUsageMonthKey.current()) else { return }
        guard force || now.timeIntervalSince(lastMyTokenRowFetchAt) >= 300 else { return }
        // ★ tokenBoardMonth 를 쓰지 마라 — 그쪽은 ‹ › 로 움직인다. 팝오버 행은 언제나 이번 달이다.
        // 월은 이 호출의 시계(`now`)로 뽑는다 — 스탬프도 값의 fetchedAt 도 같은 순간을 쓴다.
        // 그래야 '언제의 달로 나갔는가' 와 '도착 시점의 이번 달' 이 어긋난 모양을 테스트가 만들 수 있다(아래 재확인이 그걸 버린다).
        let month = TokenUsageMonthKey.current(now)
        let generation = sessionGeneration
        // 먼저 찍어 재진입·난사를 막는다(업로드 스탬프와 같은 관용구).
        lastMyTokenRowFetchAt = now
        do {
            // force(업로드가 방금 닿음)는 떠 있는 조회에 붙지 않는다 — 그 조회는 업로드 **전에** 나간 것이라 방금 올린 값이 없다.
            // 대신 새 조회가 자리를 넘겨받아, 뒤에 오는 순위판 루프·재오픈이 그 최신 응답에 붙는다.
            let rows = try await fetchTokenBoardCoalesced(month: month, joinInFlight: !force)
            guard generation == sessionGeneration, month == TokenUsageMonthKey.current() else { return }
            applyMyTokenRowOutcome(TokenRowDisplayRule.outcomeForMyRow(
                entries: rows.toTokenBoardEntries(), userID: userID, month: month, fetchedAt: now
            ))
        } catch {
            // 실패는 조용히. **myTokenRow 를 비우지 않는다** — 빈 값으로 밀면 공유 Codex 계정 사용자의 팝오버가
            // 부푼 로컬값으로 되돌아간다(순위판이 실패를 다루는 규약과 같다). 사용자에게 실패 문구는 띄우지 않는다.
        }
    }

    /// 규칙이 내린 판정을 상태·디스크에 집행한다. **무엇을 할지는 여기서 정하지 않는다**(TokenRowDisplayRule.outcomeForMyRow) —
    /// '행 없음 vs 조회 실패'가 스토어의 do/catch 사이에 흩어져 있으면 네트워크를 세우지 않고는 한 글자도 확인할 수 없다.
    /// `catch` 는 이 함수를 **부르지 않는다**: 그게 곧 "실패는 들고 있던 값을 지킨다"는 계약이다.
    func applyMyTokenRowOutcome(_ outcome: MyTokenRowOutcome) {
        switch outcome {
        case .adopt(let value):
            guard myTokenRow != value else { return }
            myTokenRow = value
            persistMyTokenRow(value)
        case .clear:
            // 서버가 응답했는데 내 행이 없다 = 그 숫자는 서버에 더 이상 없다(수집 끔 → purge).
            // 안 비우면 팝오버가 서버에 없는 숫자를 그리고, 같은 화면의 잔디는 비어 있어 한 화면이 두 사실을 말한다.
            if myTokenRow != nil { myTokenRow = nil }
            defaults.removeObject(forKey: WorkTimerStore.myTokenRowKey)
        case .keep:
            break
        }
    }

    /// 내 행을 디스크에 남긴다(재시작 첫 프레임의 깜빡임 방지 — WorkTimerStore.myTokenRowKey 주석).
    /// 인코딩이 실패해도 화면 값은 이미 들어가 있으므로 조용히 넘긴다.
    func persistMyTokenRow(_ value: TokenRowServerValue) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: WorkTimerStore.myTokenRowKey)
    }

    /// 팝오버 열림/refresh 루프에서 부르는 업로드 진입점. D1 의 로컬 월간 사용량을 읽어 게이트 판정 후 upsert 한다.
    /// (토큰 스토어 의존은 이 얇은 래퍼에만 둔다 — 주입된 tokenUsage 를 읽어, 결정 로직/테스트는 usage 주입 오버로드가 담당.)
    ///
    /// v0.2.41: 업로드 전에 Codex 계정 프로브를 간격(30분) 하에 돌린다. 게이트는 업로드와 같다(로그인 + 수집 허용) —
    /// 수집 거부자에게선 프로브(프로세스)도 돌지 않는다. 월 롤오버(들고 있는 값의 달 ≠ 이번 달, **nil 포함** — 달이 바뀌면
    /// TokenUsageStore 가 지난달 스냅샷을 복원하지 않아 nil 이 곧 롤오버의 실제 모양이다)면 force 로 당겨 돈다.
    /// 그 판정은 첫 스캔 전(앱 시작 직후·팝오버 첫 열림)에도 참이라 30초 틱마다 걸리는데, 스토어의 60초 하한
    /// (forcedRefreshFloor)이 프로세스 난사를 막는다 — 첫 스캔이 끝나면(수 초) usage 가 채워져 판정이 꺼진다.
    ///
    /// 프로브는 업로드보다 게이트가 하나 더 있다: **수집 설정이 서버에서 실제로 도착한 뒤**(tokenUsageCollectLoaded) 에만 돈다.
    /// 업로드는 설정 도착 전 기본값(수집)으로 한두 번 나가도 서버 트리거가 버리지만, 프로브는 이 맥에서 외부 프로세스
    /// (`codex app-server`)를 띄우는 일이라 서버가 막을 수 없다 — 거부자의 맥에서 로그인 직후 한 틱이라도 뜨면 프라이버시 규약
    /// 위반이다(리뷰 P2). 설정은 폴링 첫 유효 틱에서 오므로 프로브는 그만큼(수십 초) 늦을 뿐이다.
    /// tokenUsagePublicLoaded 가 아닌 이유(리뷰 2차 P2): 그것은 setTokenUsagePublic 이 GET **전에** 세우는 낙관 플래그라,
    /// 로그인 직후 공개 토글 한 번이 '설정 도착'으로 읽혀 거부자의 맥에서 프로세스가 떴다.
    func uploadTokenUsageIfNeeded(now: Date = Date()) async {
        let usage = tokenUsage.currentMonthUsage
        // 맥 앱스토어 판(v0.3.51)은 프로브가 **없다**(`MacEdition.probesCodexAccount` — 로그인 셸·`codex app-server` 를 띄울 수 없다).
        // 부르지 않으므로 계정 상태도 nil 로 남아 서버에는 '모름'으로 간다('미로그인'으로 오보하지 않는다).
        // 그룹 개편(AI-01): '모을까요'에 답하기 전(`tokenConsentPending`)에는 프로브도 업로드도 하지 않는다(legacy 는 늘 거짓).
        if session != nil, tokenUsageCollect, tokenUsageCollectLoaded, macEdition.probesCodexAccount, aiToolDataAllowed,
           !tokenConsentPending {
            let rolledOver = usage?.month != TokenUsageIncrementalScanner.kstMonthString(now)
            await codexAccount.refreshIfDue(now: now, force: rolledOver)
        }
        await uploadTokenUsageIfNeeded(usage: usage, account: codexAccount.snapshot, accountStatus: codexAccount.lastStatus, now: now)
        // 방금 올린 값이 서버에 닿았으면 **그 값이 반영된** 내 행을 바로 받는다(v0.3.36 — '연 순간 자가 치유').
        // 왕복을 결정 로직(위 주입 오버로드)이 아니라 이 래퍼에 두는 것이 요건이다: 그쪽을 직접 부르는 기존 테스트에
        // 새 네트워크 호출이 생기지 않는다.
        if didUploadTokenUsage {
            didUploadTokenUsage = false
            await loadMyTokenRowIfDue(force: true, now: now)
        }
    }

    /// 변경 게이트 + 60초 스로틀. 마지막 업로드 값과 다르고 60초 지났을 때만 upsert 한다.
    /// nil/총합 0 은 올리지 않는다(보드는 행 없는 팀원을 0 으로 채우므로 빈 행을 만들 필요가 없다) — 단 **계정 월합이 있으면**
    /// 로컬 0 이어도 올린다(`.zst` 만 남은 채 설치한 사람의 Codex 몫은 계정 집계만이 안다; 서버 보드가 greatest 로 쓴다).
    /// 새 기기별 표에 올리고, 옛 표에는 '그 행을 깎지 않을 때만' 같은 값을 올린다(이유는 아래 주석 참조).
    /// 실패는 조용히 — lastUploadedUsage 를 성공 시에만 갱신해 다음 주기에 재시도된다.
    /// 예외로 '스키마 부재'만은 문구로 드러낸다(마이그레이션 미적용을 운영자가 알 방법이 그것뿐이다).
    func uploadTokenUsageIfNeeded(
        usage: TokenUsageMonthly?, account: CodexAccountUsage? = nil, accountStatus: CodexAccountProbeStatus? = nil, now: Date
    ) async {
        guard session != nil else { return }
        // **기기 신원이 없으면 이번 실행은 통째로 거른다**(2026-09-22 사고). resolveDeviceID 가 저장을 확인하지
        // 못한 실행에서 그대로 올리면 실행마다 새 UUID 로 기기 행이 하나씩 생기고, token_usage_board 는
        // `group by d.user_id` 로 기기 행을 **합산**하므로(20260726010000_token_usage_device.sql:88-91)
        // 그 사람의 순위 숫자가 실제의 두 배가 된다(실측 128.9억 → 258억). 옛 표(token_usage_monthly)까지
        // 함께 거르는 이유: 그 표는 이 함수가 새 원장과 같은 결정으로 쓰고, 한 주기 건너뛰어도 다음 주기가
        // 같은 값을 그대로 올린다 — 유령 행을 만드는 것보다 한 번 늦는 쪽이 싸다.
        guard hasDeviceIdentity else { return }
        // 수집 끔이면 아예 보내지 않는다. 서버 트리거가 어차피 조용히 버리므로 결과는 같지만,
        // 그 사람 맥이 30초마다 헛왕복을 도는 것을 없앤다(설정이 서버에서 도착하기 전 기본값은 수집이라,
        // 로그인 직후 한두 번은 나갈 수 있다 — 그건 서버가 막는다).
        // 맥 앱스토어 판(v0.3.51)은 **AI 기록 읽기 동의**가 없으면 아무것도 올리지 않는다(`aiToolDataAllowed` — Developer ID 판은 늘 참).
        // 동의를 거둔 뒤에도 디스크에 남은 지난 스냅샷이 있을 수 있어, 스캔을 막는 것만으로는 부족하다 — 여기서도 막는다.
        guard tokenUsageCollect, aiToolDataAllowed else { return }
        // 그룹 개편(AI-01): 첫 실행 '토큰 숫자를 모을까요'에 답하기 전에는 올리지 않는다(group 모드는 서버도 버린다 — 계약 §1-8).
        guard !tokenConsentPending else { return }
        guard let usage else { return }
        let accountMonth = account?.monthTotal(usage.month) ?? 0
        // v0.3.12: 안티그래비티만 쓰는 사람도 올린다. `usage.total` 에는 안티그래비티가 들어가지 않으므로(업로드값의 뜻을
        // 지키려고 뺐다 — TokenUsageMonthly.total 주석) 이 가드를 그대로 두면 그 사람의 사용량이 **한 번도** 서버에 닿지
        // 않는다. 게이트는 짝으로 있어야 한다: 본문이 antigravity_* 를 실을 수 있게 됐으면 그 문이 여기서도 열려야 한다.
        guard usage.total > 0 || accountMonth > 0 || usage.antigravityTotal > 0 else { return }
        // 변경 게이트는 usage 와 계정 키 **둘 다** 본다 — usage 가 그대로여도 계정값(월합·누적·상태)이 바뀌면 올린다.
        // 거기에 일별 재시도 대기(tokenDailyRetryPending)와 하루 1회 재기준도 게이트를 연다(리뷰 P2): 일별 업로드는 이
        // 게이트 **안쪽**에서만 불리므로, 이 셋이 없으면 "일별만 실패 → 사용자가 AI 를 더 안 씀 → 재시도가 영영 안 옴"과
        // "서버가 purge 로 지운 날들이 장부에 막혀 복원 안 됨"이 그대로 남는다(uploadTokenUsageDailyIfNeeded 주석).
        let accountKey = Self.accountUploadKey(account: account, month: usage.month, status: accountStatus)
        let dailyDue = tokenDailyRetryPending || lastUploadedDailyBaselineDay != TokenDailyGrid.dayString(now)
        let changed = usage != lastUploadedUsage || accountKey != lastUploadedAccountKey || dailyDue
        guard changed, now.timeIntervalSince(lastTokenUploadAt) >= 60 else { return }
        // 시도 시각을 먼저 스탬프해, 실패하더라도 60초 안에는 재시도하지 않는다(난사 방지).
        // 이 한 줄이 아래 await 동안의 재진입도 함께 막는다 — 진단 계산을 기다리는 사이 다른 호출이 들어와도
        // 이 스탬프에 걸려 되돌아가므로 같은 주기가 두 번 올라가지 않는다.
        lastTokenUploadAt = now
        // Codex 집계 진단(빌드+KST 날짜당 1회 = 하루 1회). **이 줄이 수집 거부 가드 뒤에 있는 것이 요건이다** — 위
        // `guard tokenUsageCollect` 에서 이미 빠져나가므로 거부자에게선 계산도 업로드도 일어나지 않는다.
        // 오늘 이미 보고했으면 nil 을 돌려주며 스캔 자체를 건너뛴다(전량 순회라 비싸다).
        // now 를 넘기는 이유: 도장 산식이 KST 날짜를 쓰는데, 판정과 아래 찍기가 **같은 now** 를 봐야
        // 자정을 걸친 업로드에서 "판정은 어제·도장은 오늘"로 갈려 하루가 통째로 재보고되는 일이 없다.
        let diagnostics = await codexDiagnosticsIfUnreported(month: usage.month, now: now)
        // 세대는 이 await 뒤에 잡는다 — 스캔을 기다리는 사이 계정이 갈렸다면 아래 요청은 새 세션으로 나가므로,
        // 비교 대상도 그 시점의 세대여야 멀쩡한 업로드가 헛되이 버려지지 않는다.
        let generation = sessionGeneration
        do {
            try await withSessionRetry { activeSession in
                // 1) 옛 표(token_usage_monthly)를 먼저 갱신한다 — v0.2.10 과 같은 요청이다.
                //    먼저 보내는 이유: 새 표 마이그레이션이 아직 적용되지 않았더라도 이 갱신은 성공해
                //    그 사이 사용량이 통째로 멈추지 않는다.
                //    단, **그 행을 깎는 쓰기는 금지**한다. 이 표는 키가 (user_id, month) 라 맥 2대가 한 행을 공유하는데,
                //    아직 v0.2.10 인 주력 맥이 200M 을 올려 둔 행을 v0.2.11 인 보조 맥이 자기 2M 으로 덮으면
                //    보드의 '큰 쪽' 규칙이 비교할 옛 값 자체가 2M 이 되어(기기 합산과 동률) 주력 맥의 200M 이
                //    순위에서 사라진다 — 마지막으로 팝오버를 연 맥의 값으로 널뛰던 결함1 이 그대로 재현된다.
                //    그래서 현재 행을 먼저 읽어 내 값이 그보다 작지 않을 때만 덮어쓴다(행이 없으면 그냥 쓴다).
                //    (더 큰 값이 이 맥의 v0.2.9 이하 시절 과다계상 잔재인 경우의 정정은 서버 보드가 맡는다 —
                //     기기 행이 처음 생긴 뒤로 갱신이 끊긴 옛 행은 화석으로 보고 무시한다.)
                //    읽지 못하면(네트워크/권한) 덮어쓰지 않는다 — 모르면 파괴하지 않는 쪽이 안전하다.
                //    새 표 업로드는 아래에서 그대로 진행하고, 실패한 읽기는 다음 주기에 다시 시도된다.
                //    **그 읽기는 하루 1회다**(v0.2.38 M8). 이 GET 이 분당 1건씩 나가고 있었는데(계측), 지키려는 상대
                //    (아직 v0.2.10 인 다른 맥)는 브루 자동 갱신 뒤 사실상 없다. 오늘(KST) 이미 읽은 값이 장부에 있으면
                //    그 값과 비교하고, 옛 표에 실제로 쓴 뒤에는 장부를 내 값으로 올려 둔다(서버 행이 그 값이 됐으므로 —
                //    다음 비교가 "내 값이 줄었는데도 덮어쓰기"를 허용하지 않게).
                let mayWriteLegacy: Bool
                if let knownTotal = legacyTokenTotalKnownToday(userID: activeSession.userID, month: usage.month, now: now) {
                    mayWriteLegacy = knownTotal <= usage.total
                } else {
                    do {
                        let currentLegacyTotal = try await service.fetchLegacyTokenUsageTotal(
                            accessToken: activeSession.accessToken,
                            userID: activeSession.userID,
                            month: usage.month
                        )
                        recordLegacyTokenTotal(currentLegacyTotal ?? 0, userID: activeSession.userID, month: usage.month, now: now)
                        mayWriteLegacy = (currentLegacyTotal ?? 0) <= usage.total
                    } catch {
                        mayWriteLegacy = false
                    }
                }
                if mayWriteLegacy {
                    try await service.upsertLegacyTokenUsage(
                        accessToken: activeSession.accessToken,
                        userID: activeSession.userID,
                        usage: usage
                    )
                    recordLegacyTokenTotal(usage.total, userID: activeSession.userID, month: usage.month, now: now)
                }
                // 2) 새 원장은 (user_id, month, device_id) 라 기기 식별자를 함께 올린다 — 맥 2대가 서로를 덮어쓰지 않고
                //    서버 보드 RPC 가 user_id 로 묶어 합산한다(결함1).
                try await service.upsertTokenUsage(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID,
                    usage: usage,
                    deviceID: deviceID,
                    account: account,
                    accountStatus: accountStatus,
                    diagnostics: diagnostics
                )
            }
            // 진단 '보고 완료' 도장은 서버 쓰기가 실제로 성공했을 때만 찍는다 — 실패하면 값이 그대로라
            // 다음 기회에 다시 계산·전송된다. 세대 가드보다 **앞**인 이유: 도장의 근거는 "이 맥의 이 빌드가
            // 이 달치 진단을 서버에 남겼다"는 사실이고, 응답을 기다리는 사이 계정이 갈렸더라도 그 사실은 변하지 않는다.
            // (여기서 멈추면 다음 주기가 0.4초짜리 전량 스캔을 한 번 더 헛돌 뿐이라 손해도 크지 않지만,
            //  같은 값을 두 번 올리는 것보다 한 번 올린 것을 정확히 기록하는 편이 낫다.)
            // 한계 하나는 분명히 해 둔다: 이 도장이 증명하는 것은 **전송 성공**이지 **저장 확인**이 아니다.
            // 서버의 수집 거부 트리거는 행을 조용히 버리고도 204 를 돌려주므로(설정이 아직 안 내려온 창에서
            // 일어날 수 있다), 그 경우 이 달의 진단은 다시 시도되지 않는다 — 거부자에게는 그게 옳은 결과다.
            // 도장에 쓰는 build/now 는 방금 판정에 쓴 값 그 자체다(진단이 잰 빌드 + 위 게이트가 본 같은 now).
            if let diagnostics {
                defaults.set(
                    Self.codexDiagnosticsStamp(build: diagnostics.appBuild, now: now),
                    forKey: Self.codexDiagnosticsReportedStampKey
                )
            }
            guard generation == sessionGeneration else { return }
            // 성공 시에만 마지막 업로드 값을 갱신한다 — 실패면 값이 그대로라 다음 60초 후 변경 게이트가 다시 통과한다.
            lastUploadedUsage = usage
            lastUploadedAccountKey = accountKey
            // 래퍼가 이 표식을 보고 내 순위판 행을 다시 받는다(v0.3.36). 여기서 직접 조회하지 않는 이유는 래퍼 주석에.
            didUploadTokenUsage = true
            // 3) 일별 표(v0.2.41 토큰 잔디): 월간 upsert 가 **성공한 직후**, 같은 게이트(로그인·수집 허용·변경·60초) 아래에서
            //    바뀐 날만 올린다. 월간 성공 뒤에 두는 이유: 일별 표 마이그레이션이 아직 없는 서버(404)에서도 월간 업로드와
            //    그 변경 게이트(lastUploadedUsage)는 정상 완결되어 순위판 사용량이 멈추지 않는다 — 일별 실패는 독립이다.
            await uploadTokenUsageDailyIfNeeded(usage: usage, account: account, generation: generation, now: now)
        } catch {
            guard generation == sessionGeneration else { return }
            // 스키마 부재(= 새 표 마이그레이션 미적용)만은 조용히 넘기지 않는다. 예전엔 모든 실패를 삼켜,
            // 운영자가 docs/release.md 가 지시한 신호("DB 스키마 필요")를 영원히 못 받았다(순위 조회는 옛 RPC 라 멀쩡해
            // 실패를 시사하는 표시가 아무것도 없었다). 나머지 실패(네트워크 등)는 그대로 조용히 다음 주기 재시도.
            if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
                let message = authMessage(for: error, fallback: "동기화 실패")
                if syncMessage != message { syncMessage = message }
            }
        }
    }

    /// 일별 표 업로드(v0.2.41 토큰 잔디). **반드시 월간 upsert 가 성공한 직후에만** 부른다(uploadTokenUsageIfNeeded 의 3)) —
    /// 그래야 로그인·수집 허용·변경·60초 게이트를 그대로 물려받고, 요청 순서(월간 → 일별)가 서버 쪽 '월 표가 먼저 정확해진다'
    /// 규약과 일치한다. 수집 거부 가드는 여기서도 한 번 더 건다(게이트는 짝으로 있어야 한다 — 이 함수만 따로 불려도 새지 않게).
    ///
    /// 행 = 12주 잔디 창 안의 (claudeDaily ∪ codexDaily ∪ 계정 버킷) 날짜 중 **마지막 성공 업로드와 값이 다른 날만**(처음엔 전부; v0.2.43 부터 창).
    /// 실패는 조용히(장부를 갱신하지 않고 tokenDailyRetryPending 을 세워, 위 월간 변경 게이트가 usage 가 그대로여도 다음 주기를
    /// 열어 준다 — 그 플래그가 없던 동안 "일별만 실패 → 사용자가 AI 를 더 안 씀"이면 재시도가 영영 오지 않았다).
    /// 스키마 부재(마이그레이션 미적용)만은 월간 경로와 같은 문구로 드러내고, 그 경우엔 재시도 플래그를 세우지 않는다 —
    /// 배포로만 풀리는 항구적 실패라 60초마다 되짚어도 고쳐지지 않는다(신호는 이미 떴고, 배포 뒤 첫 사용량 변화가 전량을 올린다).
    ///
    /// 하루(KST)가 바뀌면 장부를 비워 **창치를 통째로 다시** 올린다(재기준). 장부는 "204 를 받았다"만 알 뿐 "저장됐다"는
    /// 모르기 때문이다 — 수집 거부 트리거는 행을 조용히 버리고도 204 를 준다. 운영자가 수집을 껐다(purge) 다시 켜도 앱은
    /// 세션 중에 설정을 다시 읽지 않으므로(loadTokenUsagePrivacyIfNeeded 는 세션당 1회) 장부가 복원을 막았다.
    func uploadTokenUsageDailyIfNeeded(
        usage: TokenUsageMonthly, account: CodexAccountUsage?, generation: Int, now: Date
    ) async {
        guard session != nil, tokenUsageCollect, aiToolDataAllowed, !tokenConsentPending else { return }
        // 재기준: 날짜가 바뀌었으면 장부를 비운다. 여기서(전송 전) 날짜를 찍어 두는 것이 요건이다 — 실패해도 날짜가 남아야
        // 위 게이트의 dailyDue 가 내려가고, 남은 재시도는 tokenDailyRetryPending 이 맡는다(둘 다 열려 있으면 무한히 열린다).
        let today = TokenDailyGrid.dayString(now)
        if lastUploadedDailyBaselineDay != today {
            lastUploadedDaily = [:]
            lastUploadedDailyBaselineDay = today
        }
        let current = TokenUsageDailyUpload.values(usage: usage, account: account)
        let changed = TokenUsageDailyUpload.changedDays(current: current, lastUploaded: lastUploadedDaily)
        guard !changed.isEmpty else {
            // 보낼 것이 없으면 재시도 대기도 의미가 없다(달이 바뀌어 값이 통째로 사라진 경우 등) — 게이트를 닫는다.
            tokenDailyRetryPending = false
            return
        }
        do {
            try await withSessionRetry { activeSession in
                try await service.upsertTokenUsageDaily(
                    accessToken: activeSession.accessToken,
                    rows: TokenUsageDailyUpload.rows(
                        userID: activeSession.userID, deviceID: deviceID, days: changed, values: current
                    )
                )
            }
            guard generation == sessionGeneration else { return }
            // 성공에만 장부를 통째로 갈아 끼운다 — 안 바뀐 날은 어차피 같은 값이고, 현재 범위에서 빠진 날(달이 바뀜)은 잊는다.
            lastUploadedDaily = current
            tokenDailyRetryPending = false
        } catch {
            guard generation == sessionGeneration else { return }
            if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
                let message = authMessage(for: error, fallback: "동기화 실패")
                if syncMessage != message { syncMessage = message }
            } else {
                tokenDailyRetryPending = true
            }
        }
    }

    /// 계정 집계의 변경 게이트 키 = 월합|누적|상태. 이 셋 중 하나라도 바뀌면 다른 키다. 스냅샷·상태가 둘 다 없으면 nil.
    /// 받은 시각(fetchedAt)은 **일부러 뺀다** — 넣으면 30분마다 프로브가 성공할 때마다 값이 그대로여도 업로드가 나간다
    /// (하루 48회 헛왕복). 서버의 codex_account_at 은 값이 바뀐 업로드의 시각으로 충분하고, 프로브 생존은 status 가 말한다.
    static func accountUploadKey(account: CodexAccountUsage?, month: String, status: CodexAccountProbeStatus?) -> String? {
        guard account != nil || status != nil else { return nil }
        let monthTotal = account.map { String($0.monthTotal(month)) } ?? "-"
        let lifetime = account?.lifetimeTokens.map(String.init) ?? "-"
        let statusRaw = status.map { String($0.rawValue) } ?? "-"
        return "\(monthTotal)|\(lifetime)|\(statusRaw)"
    }

    // MARK: - 팝오버 없이 도는 배경 스캔 (v0.2.39)

    /// 팝오버가 닫혀 있어도 **근무 중이면** 저빈도로 스캔 → 업로드 → 하트비트.
    ///
    /// 왜 필요한가: 토큰 사용량이 팝오버에 **이중으로** 묶여 있었다. 스캔은 CheckMenuView 의 `.task { runRefreshLoop() }`
    /// 에서만 킥되고(TokenUsageStore.init 은 스캔을 안 켠다), 업로드도 refresh 루프의 `isMenuPresented` 게이트 뒤였다.
    /// 그래서 메뉴바를 안 여는 사람은 Claude/Codex 를 아무리 써도 서버에 0 으로 남았다. 월이 바뀌면 더 나빴다 —
    /// 스냅샷 복원이 '복원값의 달 == 이번 달'에만 걸려 currentMonthUsage 가 nil 이 되고, 업로드의
    /// `guard let usage, usage.total > 0` 이 그 nil 을 걸러 **그 달 내내 한 건도** 안 올라갔다
    /// (실측: 활동 중인데 이번 달 행이 없는 사람 8명, 지난달 수십억 토큰을 쓴 헤비 유저 포함).
    ///
    /// 왜 '근무 중'인가: Claude/Codex 를 쓰는 시간대가 곧 근무 시간대이고, 쉬는 동안 1,600 파일 stat 순회를
    /// 돌리는 것은 v0.2.38 이 걷어낸 바로 그 비용이다. 팝오버가 닫힌 채 앱 시작부터 스캔이 도는 것을 막던
    /// 옛 `isMenuPresented` 게이트의 의도도 이 `startedAt != nil` 가드가 그대로 승계한다.
    func refreshTokenUsageInBackgroundIfDue(now: Date = Date()) async {
        guard session != nil else { return }
        // 수집 거부자에게선 스캔조차 돌리지 않는다 — 업로드가 서버에서 버려지는 것과 별개로,
        // 애초에 그 사람 맥에서 파일을 읽을 이유가 없다(uploadTokenUsageIfNeeded 와 같은 규약).
        // 앱스토어 판의 동의 거절자도 같다(v0.3.51 — 스캐너 입구도 같은 키를 따로 본다).
        guard tokenUsageCollect, aiToolDataAllowed else { return }
        guard startedAt != nil else { return }
        // 롤오버 판정: 지금 들고 있는 값이 이번 달 것이 아니면(달이 막 바뀌었거나 이번 실행에서 한 번도 안 스캔했다)
        // 서버에 이 달 행이 아예 없다는 뜻이다. 그 창을 10분씩 열어 둘 이유가 없어 주기를 1분으로 줄인다.
        let rolledOver = tokenUsage.currentMonthUsage?.month != TokenUsageIncrementalScanner.kstMonthString(now)
        // ★ 롤오버여도 **60초 하한은 반드시 둔다.** 스캔이 끝난 뒤에도 이 판정이 참으로 남는 경로가 둘 있다:
        //   ⓐ **KST 월 경계 창**: 스캔이 잡은 달과 이 함수가 보는 now 의 달이 갈리는 순간(자정 전후).
        //   ⓑ **총합 0 인 달의 다음 실행**: 그 달 스냅샷이 디스크에 안 남아(영속은 총합 0 을 거른다)
        //      재시작 직후 currentMonthUsage 가 nil 인 채로 시작한다. 첫 스캔 전까지 계속 참이다.
        //   하한이 없으면 그동안 **매 30초 틱마다 전량 순회**가 돈다(= 이 함수가 아끼려던 비용을 정반대로 쓴다).
        //   ⚠️ "총합 0 이면 currentMonthUsage 가 안 채워진다"는 **틀린 근거다** — TokenUsageStore.apply 는
        //      무조건 대입하고, 0 게이트가 걸린 것은 디스크 영속뿐이다. 그 근거로 읽고 하한을 걷어내지 마라.
        let interval: TimeInterval = rolledOver ? 60 : 600
        guard now.timeIntervalSince(lastBackgroundTokenScanAt) >= interval else { return }
        // 스탬프를 **먼저** 찍는다. 아래 await(전량 순회 + 서버 왕복)를 기다리는 사이 다음 틱이 들어와도 이 스탬프에
        // 걸려 되돌아가므로 순회가 겹치지 않는다(uploadTokenUsageIfNeeded 의 lastTokenUploadAt 과 같은 관용구).
        lastBackgroundTokenScanAt = now
        // 롤오버면 3초 스로틀을 무시하고 반드시 한 번 돈다 — '지금 값이 없다'는 것 자체가 스캔의 이유다.
        if rolledOver {
            await tokenUsage.refreshNow()
        } else {
            await tokenUsage.refreshIfStale()
        }
        await uploadTokenUsageIfNeeded(now: now)
        await sendTokenScanHeartbeatIfNeeded(now: now)
    }

    /// 스캔이 돌았다는 **사실 자체**를 서버에 남긴다. 위 업로드가 게이트에서 되돌아가도(총합 0이거나 값이 그대로여도)
    /// 보낸다 — 그게 이 경로의 존재 이유다. 업로드가 침묵하면 서버에서는 "안 쓴 사람"과 "스캐너가 죽은 사람"이
    /// 똑같이 '행 없음'으로 보이고, 그 둘을 가를 신호가 이것 하나뿐이다(files = 이번 스캔이 stat 한 파일 수,
    /// scannedAt = 그 스캔이 끝난 시각. files 0 은 "돌았는데 파일이 없었다", 하트비트 부재는 "안 돌았다").
    ///
    /// 업로드 게이트(총합 0·60초 스로틀·변경 게이트·옛 표 축소 금지)에는 손대지 않는다 — 이 하트비트는 그 옆에
    /// 따로 붙는 별개 경로다. 같은 스캔을 두 번 보고하지 않게 lastScanAt 변경 게이트를 두고, 도장은 **성공에만**
    /// 찍어 실패가 다음 주기에 그대로 재시도되게 한다. 실패는 조용히 삼킨다(진단 신호일 뿐 기능이 아니라,
    /// 문구를 세워 봐야 사용자가 할 수 있는 일이 없다).
    func sendTokenScanHeartbeatIfNeeded(now: Date = Date()) async {
        guard session != nil else { return }
        // 수집 거부자의 스캔 사실도 서버에 남기지 않는다(위 배경 스캔이 이미 막지만, 이 함수만 따로 불려도
        // 프라이버시 규약이 깨지지 않게 여기서도 건다 — 게이트는 짝으로 있어야 한다).
        guard tokenUsageCollect, aiToolDataAllowed else { return }
        // 기기 신원 없는 실행은 여기서도 침묵한다. 이 하트비트는 사용량 행과 **같은 기기 키**로 들어가므로
        // (아래 주석) 유령 ID 로 보내면 "스캔은 도는데 값이 없는 기기"가 그 사람 화면에 하나씩 쌓인다.
        guard hasDeviceIdentity else { return }
        // 이번 실행에서 스캔이 한 번도 안 끝났으면 보고할 사실이 없다(nil = 스캐너가 아직 안 돌았다).
        guard let scannedAt = tokenUsage.lastScanAt else { return }
        guard scannedAt != lastTokenScanHeartbeatAt else { return }
        let files = tokenUsage.lastScanFileCount
        let month = TokenUsageIncrementalScanner.kstMonthString(now)
        let generation = sessionGeneration
        do {
            try await withSessionRetry { activeSession in
                try await service.sendTokenScanHeartbeat(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID,
                    month: month,
                    // 새 원장(user_id, month, device_id)이 쓰는 **그 기기 식별자 그대로**다. 여기서 따로 만들면
                    // 하트비트가 가리키는 기기와 사용량 행의 기기가 어긋나, 맥 2대인 사람에게서 "스캔은 도는데
                    // 값이 없는 기기"가 유령으로 하나 더 보인다.
                    deviceID: deviceID,
                    files: files,
                    scannedAt: scannedAt
                )
            }
            guard generation == sessionGeneration else { return }
            lastTokenScanHeartbeatAt = scannedAt
        } catch {
            // 조용히 삼킨다 — 도장을 성공에만 찍으므로 다음 주기가 같은 스캔을 그대로 다시 보고한다.
        }
    }

    // MARK: - 옛 표 현재값 하루 1회 장부 (M8)

    /// 옛 표(token_usage_monthly) 현재값 GET 의 하루 1회 장부 키(UserDefaults). 값은
    /// "<userID>|<month>|<KST 날짜>|<total>" — 계정·달·날짜 중 하나라도 다르면 없는 것으로 본다.
    /// 날짜 산식은 codexDiagnosticsStamp 와 같은 TokenUsageIncrementalScanner.dayBounds(now:).date 다
    /// (이 저장소는 KST 경계 산식이 흩어지면 어긋난 이력이 있어, 그 함수 하나만 쓴다).
    static let legacyTokenTotalLedgerKey = "check.tokenUpload.legacyTotalLedger"

    /// 오늘(KST) 이미 읽어 둔(또는 내가 쓴) 옛 표 총량. nil 이면 오늘 아직 안 읽었다 = GET 한 번 나간다.
    func legacyTokenTotalKnownToday(userID: String, month: String, now: Date) -> Int? {
        guard let raw = defaults.string(forKey: Self.legacyTokenTotalLedgerKey) else { return nil }
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 4,
              parts[0] == userID,
              parts[1] == month,
              parts[2] == TokenUsageIncrementalScanner.dayBounds(now: now).date,
              let total = Int(parts[3])
        else { return nil }
        return total
    }

    /// 장부에 오늘치 옛 표 총량을 적는다(GET 성공 직후와 옛 표 쓰기 직후, 두 곳에서만 부른다).
    func recordLegacyTokenTotal(_ total: Int, userID: String, month: String, now: Date) {
        let day = TokenUsageIncrementalScanner.dayBounds(now: now).date
        defaults.set("\(userID)|\(month)|\(day)|\(total)", forKey: Self.legacyTokenTotalLedgerKey)
    }

    // MARK: - 팀 상태 신선도 (팝오버 재오픈 스로틀, Q10)

    /// 팝오버 재오픈(activateStoredSession fast path)에서 팀 상태 4 GET 을 건너뛰는 창(초).
    /// 30초 폴링이 도는 동안 사용자가 이 시간 안에 다시 열면 첫 프레임은 캐시(teamMembers)로 그린다.
    static let teamStatusReopenThrottleSeconds: TimeInterval = 15

    /// 팀 상태가 재오픈 스로틀 창 안에 있는가(= fast path 가 4 GET 을 건너뛰어도 되는가).
    /// 근거 스탬프 `lastTeamStatusAt` 은 WorkTimerStore.swift 의 저장 프로퍼티다(δ 가 두었던 약참조 측면 표는 ε 가 이관).
    func teamStatusIsFresh(now: Date) -> Bool {
        now.timeIntervalSince(lastTeamStatusAt) < Self.teamStatusReopenThrottleSeconds
    }

    /// 마지막으로 Codex 진단을 **서버에 올린** 시점의 도장(UserDefaults). 값은 "<CFBundleVersion>:<KST 날짜>"
    /// 문자열이다(예 "39:2026-08-18"). 진단 관련 키는 이것 하나뿐이다 — 빌드만 담던 키는 남기지 않았다.
    ///
    /// **왜 빌드만으로는 안 되는가**(이 도장의 출발점): 진단이 답해야 하는 질문은 "**지금** 왜 부풀었나"다.
    /// 빌드 단위 도장이면 **설치당 한 번**이 되어, 한 번 찍힌 사람은 그 뒤로 거의 빈 스냅샷을 서버에 고정해 둔 채
    /// 정작 사용량만 쌓는다(실측: 이 맥의 2026-08 은 전 필드 0, 6·7월엔 실데이터).
    ///
    /// **왜 월로도 모자라는가**(월 → 날짜로 바꾼 이유, 두 가지):
    /// (1) 진단과 codex_input 의 **시각 어긋남**. codex_input 은 30초마다 갱신되는데 진단은 도장당 1회라,
    ///     월 도장이면 스냅샷과 현재값이 최대 한 달까지 벌어진다(음수 정정량 사고의 원인).
    /// (2) **재발을 못 본다**. v0.2.32 가 고친 증분 캐시 유령 항목이 다시 쌓이는지는 반복 측정으로만 보이는데,
    ///     월 도장은 사용자당 월 1표본뿐이라 시계열이 서지 않는다. 날짜 도장이면 하루 1표본이 쌓인다.
    /// 비용은 무시할 수준이다 — 전량 패스가 이 맥 실측 444파일 0.39초, 하루 한 번이다.
    ///
    /// **마이그레이션 코드는 없다.** 옛 키에 월 형식("39:2026-08")이 들어 있던 사용자는 날짜 형식과 자연히
    /// 불일치해 다음 실행에 1회 더 보고하고 그 뒤로 하루 1회 리듬을 탄다 — 그게 원하는 동작이다.
    ///
    /// **UserDefaults 에 영속하는 이유**(reportedAppVersionStamp 는 일부러 메모리에만 둔다):
    /// 저쪽은 못 보내면 남이 나에게 메시지를 못 보내는 **기능**이라 실행마다 다시 말해 자가치유해야 하지만,
    /// 이쪽은 그 달에 한 번 받으면 그만인 **계측**이고 값을 만드는 데 전량 디스크 순회가 든다. 실행마다 다시 재면
    /// 앱을 자주 켜는 사람에게만 반복 비용을 물리면서 서버에는 같은 숫자가 다시 쌓인다.
    ///
    /// 계정별 접미사가 없다: 진단은 이 **맥의 로그**를 잰 값이라 누가 로그인해 있든 같은 숫자가 나온다
    /// (deviceIDKey 와 같은 성격 — 기기 단위 사실이다).
    static let codexDiagnosticsReportedStampKey = "check.codexDiag.reportedStamp"

    /// 도장 문자열의 **유일한** 산식. 건너뛸지 판정하는 곳(codexDiagnosticsIfUnreported)과 찍는 곳
    /// (업로드 성공 지점)이 반드시 이 함수를 함께 쓴다 — 두 곳이 각자 문자열을 만들면 한 글자만 어긋나도
    /// 판정이 영영 불일치해 30초마다 전량 스캔을 도는(정반대의) 사고가 된다.
    ///
    /// 날짜는 **TokenUsageIncrementalScanner.dayBounds(now:).date** 가 준다 — 여기서 새로 계산하지 않는다.
    /// 이 저장소는 KST 경계 산식이 흩어지면 어긋난 이력이 있어, "오늘 +N" 창을 가르는 그 함수 하나만 쓴다
    /// (D1 이 usage.todayDate 에 담는 값과 같은 산식이라, 도장의 날짜와 업로드한 행의 날짜가 어긋나지 않는다).
    static func codexDiagnosticsStamp(build: Int, now: Date) -> String {
        "\(build):\(TokenUsageIncrementalScanner.dayBounds(now: now).date)"
    }

    /// 이 빌드·오늘(KST) 아직 진단을 보고하지 않았다면 계산해 돌려준다. 이미 보고했거나 빌드를 모르면 **nil**
    /// (= 업로드 본문에 codex_diag_* 키가 붙지 않고, 서버의 기존 진단값이 그대로 보존된다).
    ///
    /// 호출 규약: **반드시 `guard tokenUsageCollect` 뒤에서 부를 것.** 수집을 거부한 사람에게선 업로드는 물론
    /// 계산(홈 디렉터리 순회)도 일어나면 안 된다. 이 함수 자신은 그 플래그를 보지 않는다 — 가드는 호출부에 있다.
    ///
    /// 비싼 부분(전량 순회, 실측 0.39초/444파일)은 Task.detached(.utility) 에서 돈다. 메인 액터는 await 로
    /// 비켜 주므로 화면은 멈추지 않는다. 30초마다 이 비용을 치르지 않게 막는 것이 위의 도장이다(하루 1회로 줄인다).
    ///
    /// month 와 now 는 역할이 다르다: **month 는 무엇을 재는가**(스캐너가 집계할 대상 달 = 업로드하는 행의 달),
    /// **now 는 언제 재는가**(도장의 날짜). 둘을 한 인자로 합치지 마라 — 달 경계 첫날에 어제(지난달) 도장으로
    /// 이번 달 진단을 건너뛰거나 그 반대가 된다.
    ///
    /// 빌드를 모르면(개발 빌드 등 CFBundleVersion 미심음) 계산하지 않는다: 진단값은 **어느 산식이 만든
    /// 숫자인가**와 짝일 때만 쓸모가 있어서, 출처 없는 숫자를 서버에 남기면 코호트 분석이 오히려 오염된다
    /// (AppVersionReport 가 '모르면 침묵'을 택한 것과 같은 판단).
    ///
    /// 실패는 없다 — 스캐너는 던지지 않고, 홈에 ~/.codex 가 없으면 0으로 채운 스냅샷을 돌려준다
    /// (그 0 도 "이 기기는 Codex 를 안 쓴다"는 유효한 관측이다). 이 함수가 어떤 값을 돌려주든 본 기능인
    /// 토큰 업로드는 그대로 진행된다.
    func codexDiagnosticsIfUnreported(month: String, now: Date) async -> CodexUsageDiagnostics? {
        guard let build = appVersionProvider()?.build, build > 0 else { return nil }
        // 이 빌드 + 오늘 날짜로 이미 한 번 올렸으면 여기서 끝난다 — 스캔에 들어가지 않는다.
        guard defaults.string(forKey: Self.codexDiagnosticsReportedStampKey)
                != Self.codexDiagnosticsStamp(build: build, now: now) else { return nil }
        // 홈은 메인 액터에서 미리 읽어 값으로 넘긴다(detached 클로저가 캡처하는 것은 Sendable 한 URL 뿐).
        // 스캐너와 **같은 홈**이어야 항등식이 선다 — 앱스토어 판은 샌드박스 컨테이너가 아니라 진짜 홈(v0.3.51 `AIToolHome`).
        let home = AIToolHome.current(edition: macEdition)
        // 프로덕션 스캐너와 같은 Codex 홈(로그인 셸 CODEX_HOME 캐시)을 본다 — 루트가 다르면 항등식이 깨진다.
        let codexHome = CodexAccountUsageProbe.cachedCodexHome()
        return await Task.detached(priority: .utility) {
            CodexUsageDiagnosticsScanner.compute(homeDirectory: home, codexHome: codexHome, month: month, appBuild: build)
        }.value
    }

    /// 근무중일 때 서버에 생존신호(last_seen_at)를 보낸다. 근무중이 아니거나 세션 정보가 없으면 보내지 않는다.
    func sendHeartbeatIfWorking() async {
        // 하트비트는 '내가 이 세션의 소유 맥이다'라는 선언이다. 흡수 세션(다른 맥이 연 세션)에서 보내면
        // work_statuses.last_seen_at 이 계속 신선해져 close_abandoned_work_sessions
        // (coalesce(last_seen_at, updated_at) < now() - 10분)가 **영영 발화하지 못한다**. 이 맥의 자동 마감
        // (잠자기·12시간·종료 동기화)이 흡수 세션을 건드리지 않게 막아 둔 상태에서 하트비트만 남으면
        // 그 세션은 '아무도 못 닫는 세션'이 된다 — 맥A 를 꺼도 맥B 가 밤새 생존신호를 대신 보내
        // 타이머가 40시간이 되고 팀원 화면은 '근무중'에 고착된다.
        // 이 한 줄이 연쇄를 닫는다: 소유 맥 사라짐 → 신호 공백 10분 → 흡수 맥 자신의 클라 스캐빈저
        // (scavengeAbandonedTeamSessionsIfNeeded 는 stale 판정에 자타 구분이 없어 내 행도 대상이고,
        // 서버 RPC 는 security definer 라 내 세션을 마감한다) → 다음 폴링이 (.offWork, .some) 로
        // 로컬을 정확히 내린다. 사용자가 직접 누른 종료(stop)는 이 가드와 무관하게 그대로 나간다.
        // ★ **입력 관측은 소유 여부보다 앞이다.** 사람이 이 맥에서 타이핑하고 있다는 사실은 어느 맥이 세션을
        //   열었든 같은 무게를 갖는다 — 이 한 줄이 없으면 "아이맥에서 시작 → 노트북으로 옮겨 작업"이
        //   결정론적으로 매일 오마감된다(소유 맥의 last_input_at 은 얼어붙고, 노트북은 아무 말도 하지 않는다).
        //   새 타이머는 만들지 않는다: 이 함수가 이미 30초마다 돌고 있다.
        let observedInput = advanceMeaningfulInput(now: clock())
        guard startedAt != nil, session != nil, let keying = workWriteKeying else { return }
        // 흡수 세션이어도 **입력만은** 자기 기기 행에 남긴다. session_id/last_seen_at 은 절대 건드리지 않으므로
        // (SupabaseWorkService.reportDeviceInput) 아래 가드가 지키는 계약 — "흡수 맥은 그 세션의 생존신호를
        // 대신 보내지 않는다" — 은 한 글자도 약해지지 않는다. 그 계약이 깨지면 '아무도 못 닫는 세션'이 된다.
        guard !adoptedRemoteSession else {
            await reportDeviceInputIfPossible(keying: keying, lastInputAt: observedInput)
            return
        }
        // ★ **확인된 세션만 공유 행에 실린다.** `currentSessionID` 가 아니라 `confirmedSessionID` 다 —
        //   서버가 그 행의 존재를 확인해 준 적이 없는 id 는 여기서 한 건도 못 나간다.
        //   2026-10-09 사고: INSERT 가 23505 로 거절돼 서버에 없는 세션인데, 이 자리가 `currentSessionID` 를
        //   보고 30초마다 그 유령 id 를 `work_statuses` 와 `work_status_devices` 에 써넣었다.
        //
        //   확인 전에도 **입력 관측은 살린다.** 게이트만 걸고 끝내면 `last_input_at` 보고까지 얼어
        //   away 판정의 재료가 죽는다(그 사람은 자리 비움 마감에서 조용히 빠진다).
        //   `reportDeviceInput` 은 session_id/last_seen_at/opened_session 을 담지 않으므로 세션 주장이 아니다 —
        //   위 흡수 맥 가지와 정확히 같은 처지로 떨어뜨리는 것이다.
        guard let sessionID = confirmedSessionID else {
            await reportDeviceInputIfPossible(keying: keying, lastInputAt: observedInput)
            return
        }
        let generation = sessionGeneration
        // 시도 시각 — 성공·실패와 무관하게 센다(과부하 중 구조 하트비트를 120초에 한 번으로 묶는 근거, holdTickDuringOverload).
        lastHeartbeatAttemptAt = clock()
        do {
            try await withSessionRetry { activeSession in
                try await service.heartbeat(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    sessionID: sessionID,
                    lastInputAt: awayServerSupported ? observedInput : nil
                )
            }
            // 성공 시각 — work_tick 과부하 중 "하트비트 한 건" 을 보낼지의 근거(holdTickDuringOverload).
            if generation == sessionGeneration { lastHeartbeatSucceededAt = clock() }
        } catch {
            // 하트비트 실패는 조용히 무시하고 다음 주기에 재시도한다(표시 문구를 흔들지 않는다).
            guard generation == sessionGeneration else { return }
        }
        // 기기별 소유 주장(work_status_devices). 위 가드를 다 통과했다는 것은 '이 맥이 이 세션의 소유자라고
        // 믿고 있다'는 뜻이므로, 그 사실을 **다른 맥이 지울 수 없는 자리**에 남긴다 — 공유 셀(work_statuses)은
        // 내가 폴링 직전에 매번 덮어써 남의 흔적이 남지 않아, 시각만으로는 다른 인스턴스의 존재를 원리적으로
        // 관측할 수 없다(실측 seen−mine = [-0.89, -0.89, -0.90]).
        // 상태 upsert 와 **별도 do/catch** 인 이유: 이 표가 없는 서버(마이그레이션 미적용)에서 404 가 나도
        // 하트비트 자체는 이미 나갔어야 하고, 실패가 위 경로의 재시도/문구에 아무 영향도 주면 안 되기 때문이다.
        guard generation == sessionGeneration else { return }
        // 신원 없는 실행은 주장을 남기지 않는다(work_tick 쪽 nil 과 같은 규약 — 그 주석에 근거가 있다).
        // 아래 catch 가 말하는 "못 남기면 백스톱으로 되돌아갈 뿐"과 정확히 같은 결말이다.
        guard hasDeviceIdentity else { return }
        // 강/약을 **함께** 싣는다. 이 값이 없으면 상대 맥은 내 주장이 사실인지 추측인지 알 길이 없어 반납을
        // 사전식 device_id 로 정할 수밖에 없고, 그건 랜덤 UUID 라 절반의 배치에서 진짜 소유자를 밀어낸다.
        // 매 하트비트마다 **지금의** 강도를 덮어써, 옛 세션의 strong 이 다음 세션의 약한 주장에 눌러앉지 않게 한다.
        let openedSession = ownsCurrentSessionStrongly
        do {
            try await withSessionRetry { activeSession in
                try await service.upsertStatusDevice(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    deviceID: deviceID,
                    sessionID: sessionID,
                    openedSession: openedSession,
                    lastInputAt: awayServerSupported ? observedInput : nil
                )
            }
        } catch {
            // 주장 기록 실패는 조용히 무시한다. 못 남기면 상대 맥이 나를 '판정 불가'로 보고 백스톱(7분)으로
            // 되돌아갈 뿐이다 — v0.2.14 와 같은 수준이지 더 나빠지지 않는다.
        }
    }

    /// 비소유 맥(흡수 상태)이 **자기 기기 행에 last_input_at 만** 올린다. 실패는 조용히 무시한다 —
    /// 이 값이 없으면 away 자격이 서지 않아 그 사용자가 면제될 뿐이고, 그건 안전한 쪽이다.
    private func reportDeviceInputIfPossible(keying: WorkWriteKeying, lastInputAt: Date?) async {
        guard awayServerSupported, let lastInputAt else { return }
        // 신원 없는 실행은 입력 보고도 거른다 — 실행마다 새 기기 행이 생겨 away 판정 재료가 유령들에게
        // 흩어진다. 이 함수의 실패가 이미 안전한 쪽(그 사람이 면제될 뿐)이라고 적어 둔 그 결말과 같다.
        guard hasDeviceIdentity else { return }
        let generation = sessionGeneration
        lastHeartbeatAttemptAt = clock()
        do {
            try await withSessionRetry { activeSession in
                try await service.reportDeviceInput(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    deviceID: deviceID,
                    lastInputAt: lastInputAt
                )
            }
            // 흡수·미확인 맥에선 이 입력 보고가 곧 이 맥의 "하트비트" 다(work_tick 도 같은 처지에선 입력만 싣는다) —
            // 과부하 중 120초 규칙이 같은 근거로 돈다. 세션 생존신호(last_seen_at)는 아니므로 스캐빈저와는 무관하다.
            if generation == sessionGeneration { lastHeartbeatSucceededAt = clock() }
        } catch {
            guard generation == sessionGeneration else { return }
        }
    }

    // MARK: - 자리 비움 정책 (v0.2.35 / docs/away-close.md)

    /// away_sync() 를 불러 정책·판정 재료를 받아 온다. 근무 중에는 매 폴링, 비근무면 스로틀.
    ///
    /// **실패는 전부 "모른다"로 접는다**: 정책을 비우면 evaluateAwaySession 이 그대로 통과하므로 마감이 멈춘다.
    /// 이 방향이 유일하게 안전한 실패다 — 반대(마지막으로 본 임계를 계속 쓰기)는 서버가 임계를 올렸는데도
    /// 옛 값으로 남의 근무를 계속 끊는 상태가 되고, 그걸 되돌릴 수단이 클라 배포뿐이다.
    func refreshAwayStateIfNeeded(now: Date? = nil) async {
        let now = now ?? clock()
        guard let session else {
            // 로그아웃/세션 없음 — 남의 계정 화면에 배너가 남지 않게 통째로 비운다.
            clearAwayState()
            return
        }
        if startedAt == nil, now.timeIntervalSince(lastAwaySyncAt) < Self.awaySyncIdleThrottleSeconds {
            return
        }
        lastAwaySyncAt = now
        let generation = sessionGeneration
        let ownerUserID = session.userID
        do {
            let sync = try await withSessionRetry { activeSession in
                try await service.awaySync(accessToken: activeSession.accessToken)
            }
            guard generation == sessionGeneration, self.session?.userID == ownerUserID else { return }
            applyAwaySync(sync)
        } catch is AwaySyncUnavailable {
            // 마이그레이션이 아직 안 나간 서버. 정책을 비워 마감을 멈추고, 새 컬럼 전송도 함께 끈다
            // (그 서버에 last_input_at 을 보내면 하트비트가 400 이 되어 세션이 방치로 마감된다).
            guard generation == sessionGeneration else { return }
            awayServerSupported = false
            awayPolicy = nil
            awayOpenSession = nil
        } catch {
            // 네트워크 실패·취소. 서버 미배포와 달리 스키마 판단은 건드리지 않고 판정 재료만 무효화한다.
            guard generation == sessionGeneration else { return }
            awayPolicy = nil
            awayOpenSession = nil
        }
    }

    /// away_sync 응답을 스토어 상태로 반영한다(요청/응답과 분리해 테스트가 그대로 부를 수 있게 둔다).
    ///
    /// 서버 응답의 `restorable` 조각은 **읽지 않는다**(v0.2.46 — 이어붙이기 제거). 서버는 계속 실어 보내지만
    /// 클라는 정책·열린 세션만 가져간다.
    func applyAwaySync(_ sync: AwaySync) {
        // 응답이 왔다 = 이 서버는 자리 비움 스키마를 갖고 있다. 상태가 invalid(비로그인)여도 참이다.
        awayServerSupported = true
        awayPolicy = sync.policy
        awayOpenSession = sync.openSession
    }

    /// 서버상 내 세션이 열려 있고 로컬은 비근무(startedAt==nil, pendingItems 비어 있음)이며 마지막 신호와의
    /// 공백이 adoptedReclaimStaleSeconds(7분)를 넘으면 그 세션을 마지막 신호 시각으로 마감한다. 마감했으면 true.
    /// 네트워크가 끊긴 채 앱이 계속 살아 일하던 경우(startedAt != nil)는 절대 마감하지 않는다.
    private func autoCloseAbandonedOwnSessionIfNeeded() async -> Bool {
        guard startedAt == nil, pendingItems.isEmpty else { return false }
        // 마감 RPC 왕복 전의 근무 상태 write 세대를 캡처한다. 응답을 반영할 때 값이 달라졌다면 그 사이 사용자가
        // [근무 시작]을 눌렀다는 뜻이고, 그때 로컬을 옛 세션 기준으로 오프로 되돌리면 방금 만든 세션이 서버에
        // 열린 채 추적을 잃는다(팀원 화면 '근무중' 고착 + 되돌리기 배너가 옛 세션으로 갈아치움).
        let writeGeneration = workStateWriteGeneration
        guard let keying = workWriteKeying else { return false }
        guard let session, let member = teamMembers.first(where: { $0.id == session.userID }) else {
            return false
        }
        guard member.status == .working, let sessionStart = member.currentSessionStartedAt else {
            return false
        }
        // 임계는 백스톱과 **같은 상수**에서 나온다(= sleepGraceSeconds + 4주기 = 7분). 하드코딩 90초이던 시절,
        // 같은 계약("이 앱 자신의 규약상 6분까지의 무신호는 정상 근무다" — adoptedReclaimStaleSeconds 주석)을
        // 두 임계가 서로 다르게 해석했다: 맥 A 가 뚜껑을 3분 닫고 낮잠 중인데(A 자신은 잠자기 유예 안이라
        // 그대로 근무를 이어간다) 맥 B 를 켜는 것만으로 A 의 **살아 있는** 세션이 마감됐다
        // (실측: PATCH 1건, ended_at = 180.9초 전, "자리 비움으로 자동 근무종료됨"). 그 뒤 A 의 근무는 통째로 유실된다.
        // 한 상수에서 파생시키면 '주장(백스톱)'과 '마감(여기)'이 구성상 어긋날 수 없어 한쪽만 바뀌는 재발이 불가능하다.
        // 상한도 그대로다: 7분 + 관측 1주기 ≈ 7.5분 < 10분(abandonedSessionThresholdSeconds) — 스캐빈저까지 여유가 남는다.
        // '지금'은 전부 주입 시계에서 온다(clock). 프로덕션은 Date() 그대로이고, 테스트는 이 계약이 KST
        // 자정과 얼마나 떨어진 시각에 실행되는지에 좌우되지 않게 시각을 고정한다.
        let now = clock()
        guard let seen = member.lastSeenAt ?? member.updatedAt,
              now.timeIntervalSince(seen) > Self.adoptedReclaimStaleSeconds
        else {
            return false
        }

        // 마감하는 세션의 '오늘 몫'(KST 자정 클리핑). 서버 스냅샷의 todayDurationSeconds 는 마감 **전** 값이라
        // 이 세션을 아직 포함하지 않으므로 여기서 더해 준다. 그래야 (1) 마감 직후 표시가 세션 몫만큼 꺼지지 않고,
        // (2) 곧 도착할 정상 폴링이 채워 넣는 서버 today(= 이 세션 포함)와 값이 같아져, 되돌리기가 폴링 전/후
        // 어느 시점에 눌리든 lastAutoClosedSeconds 를 그대로 빼면 정합해진다.
        let closedTodaySeconds = max(
            0,
            Int(seen.timeIntervalSince(max(sessionStart, TeamWeeklyGoal.koreanDayStart(for: now))))
        )
        accumulatedSeconds = member.todayDurationSeconds + closedTodaySeconds
        accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: now)
        let duration = max(0, Int(seen.timeIntervalSince(sessionStart)))
        let generation = sessionGeneration
        do {
            try await withSessionRetry { activeSession in
                try await service.stopWork(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    startedAt: sessionStart,
                    endedAt: seen,
                    durationSeconds: duration,
                    // **열린 행의 id 다 — 공유 셀이 아니다.** 셀(`activeSessionID`)을 쓰면 그 값이 유령일 때
                    // 그 유령 id 로 폴백 POST 가 나가 **실재 세션과 겹치는 닫힌 행이 하나 더** 생긴다
                    // (= 오늘/주간 이중 계상). 2026-10-09 향룡 사고 당시 셀이 정확히 그 상태였다.
                    fallbackSessionID: member.openSession?.id
                        ?? currentSessionID
                        ?? Self.canonicalSessionID(UUID().uuidString)!,
                    // ★ (0.4.9 · 리뷰 12-18 셋째) 서버 스캐빈저가 약 3분 뒤 쓸 것과 **같은 사유**(abandoned)를 남긴다. 사유 없이 닫으면 그 행은
                    //   '사람이 [근무 종료]를 눌렀다'(폰 work_phone_stop · 맥 stop — 사유 없음)와 가를 수 없어, 되열기 전 서버 행 검사
                    //   (autoClosedRowStillAllowsResume)가 막는다: (가) 같은 계정 **다른 맥**이 뚜껑 닫힌 · 인터넷 끊긴 맥 A 의 세션을 먼저
                    //   정리하면 A 가 깨어나 보내는 잠자기 종료는 0행이고(ended_at is null 필터), 사유 정정은 abandoned 행만 고쳐(correctAutoClose)
                    //   사유가 빈 채 남는다 → A 의 [근무 시작] · 넛지 둘 다 잇지 못해 사람이 끄지 않은 공백이 통째로 빠진다.
                    //   (나) 재실행 뒤 이 맥 자신의 정리(충돌 · 전원) → 넛지 재개가 0.4.8 처럼 되열지 못한다.
                    //   사람이 끝낸 행을 고쳐 쓸 길은 없다: 이 PATCH 는 `ended_at=is.null`(열린 행만)이고, 0행(이미 닫힘)이면 stopWork 는
                    //   abandoned 사유에 정정 PATCH 를 내지 않는다(폴백 POST 는 on_conflict=id 무시 — 있는 행은 그대로). 요청 모양은 사유 없이
                    //   닫던 때와 같고 본문에 사유만 실린다. [근무 시작]의 30분 이어 가기는 여전히 이 길을 잇지 않는다 — 아래에서 계정 · 팀을
                    //   비워 둔다(리뷰 지적 3 그대로).
                    autoClosedReason: .abandoned
                )
            }
            guard generation == sessionGeneration else { return true }
            // 세대 재확인(await 이후). 사용자가 왕복 중 새 근무를 시작/종료했다면 그 조작이 최신이므로
            // 서버 마감만 유효로 두고 로컬 반영(오프 스냅백 + 재개 대상 등록)은 통째로 건너뛴다.
            // 서버에 열린 새 세션은 그대로 살아 있고, 지금 로컬 상태가 그 세션을 정확히 가리키고 있다.
            guard writeGeneration == workStateWriteGeneration else { return true }
            // 위 stopWork 가 보낸 것과 **같은 출처**여야 한다(열린 행의 id). 셀을 쓰면 재개가 방금 마감한
            // 세션이 아니라 유령을 앵커로 삼는다.
            lastAutoClosedSessionID = member.openSession?.id
            lastAutoClosedStartedAt = sessionStart
            // ★ 자동 재개 30분 창의 앵커. 이 마감의 ended_at 은 **마지막 신호(seen)** 다 — 위 stopWork 가
            //   endedAt 으로 보낸 바로 그 값이라, 되살아나는 양(지금 − ended_at)이 서버 기록과 정확히 같다.
            lastAutoClosedEndedAt = seen
            // 사유. 이 경로는 신호가 끊긴 내 세션을 주워 닫는 것이므로 서버 스캐빈저와 같은 어휘다.
            lastAutoClosedReason = .abandoned
            // 이 세션을 **누가 열었는지**를 releaseSessionOwnership() 이 증거를 지우기 전에 붙잡아 둔다.
            // 재개가 무조건 '강한 소유'를 주장하면 강한 소유자가 두 명이 될 수 있다: 맥 A 의 세션 S 가
            // 7분 침묵으로 **맥 B** 에게 자동 마감되고 B 에서 재개가 발화하면, S 를 실제로 연 것은
            // A 인데 B 도 strong 이 된다 → 두 strong 이 만나면 규칙이 다시 사전식 동전 던지기로 떨어진다.
            // 마감 전에 이 맥이 그 세션의 소유자였을 때만 강도를 물려받아, "강한 소유자는 최대 한 명"이라는
            // 이 규칙의 전제를 재개 경로에서도 깨지지 않게 한다.
            lastAutoClosedClaimStrength = isOwnedByThisMac(member.openSession?.id)
                ? ownedSessionClaimStrength
                : .weak
            // [근무 시작]의 30분 이어 가기(0.4.9)는 이 대상을 잇지 않는다 — 계정 · 팀을 **비워 둔다**(판정자가 계정 모름으로 거절).
            // 이 길은 로컬이 비근무(startedAt == nil · 큐 빔)일 때만 돌아, 이 맥이 강하게 소유한 열린 세션을 쥐는 것은 재실행 뒤뿐이다
            // (근무 소유 id 는 영속하고 startedAt 은 영속하지 않는다) — 충돌 · 강제 종료 · 전원 꺼짐이지 대표 문장의 '인터넷이 잠깐
            // 끊기거나 뚜껑을 닫아'가 아니다(리뷰 12-18 지적 3). 인터넷 끊김은 맥이 살아 근무 중인 채 서버 10분 마감을 다시 붙어
            // 알아채는 (.offWork, .some) 갈래다. 넛지의 저절로 되는 30분 재개는 이 두 칸을 안 봐 예전 그대로다(위 stopWork 가 서버 행에
            // abandoned 를 남겨 되열기 전 서버 행 검사도 지난다 — 0.4.8 과 같은 결과).
            lastAutoClosedOwnerUserID = nil
            lastAutoClosedTeamID = nil
            // 재개할 때 누적에서 도로 빼야 할 몫(위에서 누적에 넣은 값과 같은 수). 재개하면 이 세션이 다시
            // 진행 세션이 되어 startedAt 기준으로 라이브 계산되므로, 빼지 않으면 그 구간을 두 번 센다.
            lastAutoClosedSeconds = closedTodaySeconds
            // 마감이 **발화한** 시각(진단·문구용). 재개 판정은 이 값이 아니라 위 ended_at 을 본다.
            lastAutoClosedAt = clock()
            startedAt = nil
            currentSessionID = nil
            // 이 경로는 세션을 **실제로 마감한다**(위 stopWork). 그런데 소유 표식/영속 ID 를 내리지 않아
            // 닫힌 세션 ID 가 UserDefaults 에 그대로 남았다: 다음 실행이 그 죽은 ID 를 '내 세션'으로 되찾으려
            // 들고(1차 판정 오염), 그 사이 서버가 같은 사용자에게 연 **다른** 세션이 있으면 그 세션을 내 것이라
            // 우기게 된다. 마감했으면 소유권도 함께 놓는 것이 대칭이다(stop/autoStop 과 같은 규약).
            // 위 writeGeneration 가드를 통과한 뒤라, 왕복 중 사용자가 새로 시작한 근무의 소유 ID 를
            // 지워 버릴 위험은 없다(그 경우 이 블록 자체에 들어오지 못한다).
            releaseSessionOwnership()
            snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: accumulatedSeconds)
            refreshMenuBarTitle()
            syncMessage = "자리 비움으로 자동 근무종료됨"
        } catch {
            guard generation == sessionGeneration else { return true }
            syncMessage = authMessage(for: error, fallback: "동기화 실패")
        }
        return true
    }

    /// **자동 재개(30분 창)의 유일한 판정자.** 다섯 가지를 모두 만족해야 한다:
    ///  (1) 재개할 자동 마감 세션이 있다(내 소유 — 흡수 세션은 애초에 등록되지 않는다),
    ///  (2) 지금 근무중이 **아니다**(근무중이면 재개가 현 세션을 옛 세션으로 갈아치운다),
    ///  (3) 사유를 안다 — 모르면 되살리지 않는다(안전한 실패는 "사용자의 시간을 늘리지 않는 쪽"이다),
    ///  (4) 사유가 `long_session` 이 **아니다** — 재개가 12시간 상한을 무력화하면 안 된다.
    ///      (갭이 정확히 응답 창 30분이라 시간 판정만으로는 경계에 걸린다. 그래서 사유로 못 박는다.)
    ///  (5) `ended_at` 이 지금으로부터 30분 이내다.
    ///
    /// ★ 앵커가 `lastAutoClosedAt`(마감이 발화한 시각)이 아니라 **`lastAutoClosedEndedAt`** 인 것이 이
    ///   기능의 급소다. 되살아나는 시간은 정확히 `지금 − ended_at` 이므로 그 값을 묶어야 재계상 상한이
    ///   구조적으로 30분이 된다(recentAutoCloseResumeWindowSeconds 주석에 근거 전문).
    ///   `away`(임계 2시간 30분) 마감은 ended_at 이 마지막 입력이고 마감은 그로부터 임계만큼 뒤에
    ///   발화하므로 이 창에 **원리적으로** 들어오지 못한다 — 별도 사유 필터가 필요 없는 이유다.
    ///
    /// now 가 Optional 인 이유: 인스턴스 메서드의 기본 인자는 self.clock 을 참조할 수 없다.
    func canResumeRecentlyClosedSession(now: Date? = nil) -> Bool {
        let now = now ?? clock()
        guard lastAutoClosedSessionID != nil, lastAutoClosedStartedAt != nil else { return false }
        guard startedAt == nil else { return false }
        guard let reason = lastAutoClosedReason, reason != .longSession else { return false }
        guard let endedAt = lastAutoClosedEndedAt else { return false }
        let gap = now.timeIntervalSince(endedAt)
        // 음수 갭(시계 되돌림·서버 시각 어긋남)은 "모른다"로 접는다 — 미래에 끝난 세션을 되살리지 않는다.
        return gap >= 0 && gap <= Self.recentAutoCloseResumeWindowSeconds
    }

    /// 최근(30분 이내) 자동 마감된 내 세션을 **배너 없이** 재개한다. 부르는 자리는 "사람이 돌아왔다"가
    /// 확실한 지점 하나뿐이다 — 넛지 자동 시작(CheckOverlayController.nudgeAutoStart). 잠에서 깨어난 뒤의
    /// 복귀도 그 경로로 들어온다(NudgeScheduler 는 didWake 에 활성 누적을 0 으로 되돌리므로, 깨어난 뒤
    /// 실제 사용 5분을 다시 채워야 발화한다 = 사람이 돌아왔다는 증거).
    ///
    /// 사람이 누른 [근무 시작](팝오버 알약 · 단축키)은 이 함수를 부르지 않는다(0.4.9): start() 가 `autoCloseResumeCandidate` 로 판정해
    /// 5분 이어 가기와 같은 직렬 큐의 `.reopen` 으로 잇는다(WorkTimerStoreAutoCloseResume) — 깨어난 직후 아직 큐에 있는 잠자기
    /// 종료보다 먼저 서버에 닿지 않게, 그리고 되열지 못하면 누른 시각으로 새 근무를 열게. 이 함수는 넛지 한 곳 그대로다.
    /// 되열기 직전의 서버 행 검사(사람이 폰에서 끝낸 근무를 되살리지 않는다)는 두 길이 같다 — 막히면 이 길은 넛지의 새 근무로 떨어진다.
    ///
    /// 반환값이 **호출 순서의 계약**이다: nil 이면 재개 대상이 없다는 뜻이고, 그때만 호출자가 새 세션을
    /// 만들어야 한다. 순서가 뒤바뀌면(먼저 start 하고 재개를 보면) 세션이 두 개가 되거나 재개가 조용히
    /// 죽는다 — v0.2.46 에서 지운 이어붙이기의 결함이 정확히 그 순서 문제였다.
    @discardableResult
    func resumeRecentlyClosedSession() -> Task<Void, Never>? {
        guard canResumeRecentlyClosedSession() else {
            clearRecentAutoCloseResume()
            return nil
        }
        return Task { @MainActor in await performResumeRecentlyClosedSession() }
    }

    func performResumeRecentlyClosedSession() async {
        // 재개할 세션 ID 도 정규화 경유다 — 이 값이 곧 currentSessionID/소유 ID 가 되고, 다음 폴링에서
        // 서버가 돌려주는 소문자 값과 비교된다(대문자로 들어오면 재개하자마자 흡수로 뒤집힌다).
        guard let sessionID = Self.canonicalSessionID(lastAutoClosedSessionID),
              let restoredStart = lastAutoClosedStartedAt
        else {
            return
        }
        // ★ 30분 상한(과 사유 제외, 근무중 금지)을 **여기서 한 번 더** 건다. 게이트를 판정자에만 두면
        //   이 함수를 직접 부르는 새 경로가 상한을 조용히 우회한다 — 그 상한이 이 기능과 이어붙이기
        //   버그(289분 수면 재계상)를 가르는 유일한 선이므로 우회 경로를 남기지 않는다.
        guard canResumeRecentlyClosedSession() else {
            clearRecentAutoCloseResume()
            return
        }
        // 재개 성공 시 누적에서 뺄 몫. clearRecentAutoCloseResume 가 0으로 되돌리기 전에 미리 붙잡아 둔다.
        let closedSeconds = lastAutoClosedSeconds
        guard let keying = workWriteKeying else { return }
        let generation = sessionGeneration
        // 재개 RPC 왕복 전의 근무 상태 write 세대. 위 startedAt 가드는 await '이전'만 보므로, 응답을 반영할 때
        // 이 값을 한 번 더 확인해야 왕복 중 시작한 근무를 옛 세션으로 갈아치우지 않는다.
        let writeGeneration = workStateWriteGeneration
        let closedAt = lastAutoClosedEndedAt
        do {
            // ★ 그 마감 뒤의 **내 다른 세션**(그룹 개편 계약 §8 끝 '함께 알게 된 것' — 5분 이어 가기와 같은 검사).
            //   자동 마감과 재개 사이에 폰 · 다른 맥이 근무를 열었거나(열린 행) 잠깐 켰다 껐으면(닫힌 행), 되연 세션이
            //   그 구간을 덮어 폰 · 안드로이드의 오늘 · 이번 주 합계가 그 분을 두 번 센다. 그때는 되열지 않는다 —
            //   로컬은 이미 비근무라(위 startedAt 가드) 재개 대상만 치운다. 열린 근무는 다음 폴링의 흡수가 그대로 받아 오고,
            //   새 근무는 다음 넛지 주기가 정상으로 연다(재개 왕복 실패와 같은 규약 — CheckOverlayWindow.nudgeAutoStart).
            //   조회 실패(네트워크)는 아래 catch 로 — 재개 실패와 같다(모르는 채 되열지 않는다).
            //   ★ 이 GET 과 아래 되열기 PATCH 필터(id+user_id)는 **사람 키 문과 무관하게 두 모드 같은 바이트**다 — legacy(지금 운영)에서도
            //   0.3.88 과 다르게 나간다(의도: 계약 §8 1·5번 '큰 맥 판에 합치면 1번 모양' · §8 끝 ◇ '그 길에도 건다' · 설계 정본 §0 결정 7 ·
            //   §4-6 reopenSession 줄). 사람 키로 갈리는 것은 상태 행 쓰기뿐이다. 바이트는 GroupWorkWriteKeyingTests 가 못 박는다.
            if let closedAt {
                let rows = try await withSessionRetry { activeSession in
                    try await service.fetchMyOverlappingSessions(
                        accessToken: activeSession.accessToken,
                        userID: activeSession.userID,
                        since: closedAt
                    )
                }
                guard generation == sessionGeneration else { return }
                if rows.contains(where: { Self.canonicalSessionID($0.id) != sessionID }) {
                    clearRecentAutoCloseResume()
                    return
                }
            }
            // ★ (0.4.9 · 리뷰 12-18 남은 틈) 그 행이 정말 **저절로 닫힌 그대로**인가 — [근무 시작]의 큐 `.reopen` 과 같은 읽기 · 같은 판정자
            //   (id + 나 · 사유 sleep/abandoned · 끝 시각 ≤ 이 맥이 아는 마감 + 60초). 뚜껑을 닫은 · 인터넷이 끊긴 사이 사람이 폰에서 그 근무를
            //   끝냈으면(사유 없음) · 그 뒤 다른 기기가 들고 있다 닫았으면(끝 시각이 늦다) 되열지 않는다 — 되열면 사람이 끝낸 뒤의 시간이 근무가
            //   된다. 그때는 재개 대상이 없을 때와 **같은 넛지의 새 근무**로 떨어진다(nudgeAutoStart 의 start() — 지금 시각 새 세션).
            //   사이 세션 검사 **다음**이다(열린 · 닫힌 다른 세션이 있으면 위에서 이미 끝났다 — 그 길은 예전 그대로).
            //   조회 실패(네트워크)는 아래 catch — 재개 실패와 같다(모르는 채 되열지 않는다).
            let rowAllowsResume = try await autoClosedRowStillAllowsResume(sessionID: sessionID, expectedEndedAt: closedAt)
            guard generation == sessionGeneration else { return }
            guard rowAllowsResume else {
                clearRecentAutoCloseResume()
                // 왕복 중 사람이 [근무 시작] · 다른 기기 근무 흡수 등으로 근무 상태를 바꿨으면 그 조작이 최신이다 — 새 근무를 덧대지 않는다.
                // 자동 시작 스위치 · 수동 종료 억제는 넛지가 이미 본 자격이지만, 왕복 사이에 바뀌었을 수 있어 여기서 한 번 더 본다.
                guard writeGeneration == workStateWriteGeneration, startedAt == nil,
                      autoWorkStartEnabled, !autoStartSuppressed
                else { return }
                start(now: clock())
                return
            }
            try await withSessionRetry { activeSession in
                try await service.reopenSession(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    sessionID: sessionID
                )
            }
            guard generation == sessionGeneration else { return }
            // 세대/근무 상태 재확인(await 이후). 왕복 중 사용자가 [근무 시작]/[근무 종료]를 눌렀다면 그 조작이
            // 최신이므로 옛 세션으로 startedAt/currentSessionID 를 덮지 않고 재개 대상만 정리한다(타이머 과거 점프 금지).
            // 서버에서 다시 열린 옛 세션은 하트비트가 없어 서버 스캐빈저가 마지막 신호 시각으로 정리한다.
            guard writeGeneration == workStateWriteGeneration, startedAt == nil else {
                clearRecentAutoCloseResume()
                return
            }
            // 재개도 내가 확정한 근무 상태 변경이라 세대를 올린다 — 이 순간 in-flight 였던 팀 상태 응답이
            // 방금 재개한 근무를 다시 '종료'로 되돌리지 못하게 한다.
            workStateWriteGeneration &+= 1
            // 재개한 세션의 '오늘 몫'을 누적에서 뺀다. 이 세션은 지금부터 다시 진행 세션이라 todayDuration 이
            // startedAt 기준으로 라이브 계산하므로, 누적에 남겨 두면 같은 구간을 두 번 세어 메뉴바 라벨·팝오버
            // 큰 타이머·캐릭터 오버레이가 일제히 두 배로 뛴다(다음 폴링 전까지 유지).
            // 날짜 스탬프(accumulatedDayStart)는 건드리지 않는다 — 자정을 넘겼다면 남은 값은 어제 몫이라
            // 오늘 기여로 승격시키면 안 된다.
            accumulatedSeconds = max(0, accumulatedSeconds - closedSeconds)
            startedAt = restoredStart
            currentSessionID = sessionID
            // 재개는 이 맥이 그 세션의 소유권을 **다시 주장한** 것이다(이 맥이 reopen 을 보냈다).
            // 표식을 내려야 하트비트가 다시 나가고, 안 그러면 재개하자마자 신호가 끊겨 10분 뒤 스캐빈저가
            // 방금 되살린 세션을 도로 마감한다. 소유 ID 도 함께 영속해, 재개 직후 앱이 재시작돼도
            // 이 세션이 다시 '남의 것'으로 판정되지 않게 한다.
            // 강도는 **마감 직전에 이 맥이 그 세션의 소유자였는가**를 그대로 물려받는다(자세한 근거는
            // autoCloseAbandonedOwnSessionIfNeeded 의 lastAutoClosedClaimStrength 주석).
            // 내가 연 세션을 내가 닫았다가 재개한 경우에만 strong 이고, 남의 세션을 주워 닫았다가 재개한
            // 경우는 weak 다 — 그래야 강한 소유자가 둘이 되어 규칙이 동전 던지기로 되돌아가지 않는다.
            claimSessionOwnership(sessionID, strength: lastAutoClosedClaimStrength)
            longSessionAnchor = restoredStart
            // 표시 시계는 맞춰 두되 계산은 주입 시계로 한다 — 팝오버 시계는 닫힌 동안 얼어 있다(M1).
            let now = clock()
            stampDisplayClocks(now)
            snapshot = WorkStatusSnapshot(
                status: .working,
                elapsedSeconds: max(0, Int(now.timeIntervalSince(restoredStart)))
            )
            clearRecentAutoCloseResume()
            startTimer()
            refreshMenuBarTitle()
            syncMessage = "근무 재개됨"
        } catch {
            guard generation == sessionGeneration else { return }
            syncMessage = authMessage(for: error, fallback: "재개 실패")
        }
    }

    /// 아바타 업로드 + 프로필 갱신 + 팀 새로고침. 결과는 syncMessage 로 알린다.
    func updateAvatar(imageData: Data) {
        Task { @MainActor in await performAvatarUpdate(imageData: imageData) }
    }

    func performAvatarUpdate(imageData: Data) async {
        guard session != nil else { return }
        let generation = sessionGeneration
        do {
            // 서버 문(avatar_folder)이 열렸으면 새 경로 — 12-01 켜는 날부터 옛 <uid>.jpg 올리기는 막혔다(WorkTimerStoreAvatarFolder).
            _ = try await withSessionRetry { activeSession in
                try await uploadAvatarForServer(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID,
                    imageData: imageData
                )
            }
            guard generation == sessionGeneration else { return }
            await refreshTeamStatus()
            guard generation == sessionGeneration else { return }
            syncMessage = "프로필 사진 변경됨"
        } catch {
            guard generation == sessionGeneration else { return }
            syncMessage = authMessage(for: error, fallback: "사진 업로드 실패")
        }
    }

    /// 사진 되돌리기 행을 **처음 상태로 접는다**(확인 단계 · 결과 한 줄). 설정 창 컨트롤러가 창을 열 때와
    /// 닫을 때 부르고, 로그아웃도 부른다 — 이 창은 닫아도 뷰가 살아 있어서(`orderOut`) 아무도 안 접으면
    /// 다음에 열 때 빨간 [되돌리기]가 이미 무장된 채로 서 있다(v0.3.36 검토 지적 ④).
    func resetAvatarRemovalRow() {
        isConfirmingAvatarRemoval = false
        avatarRemovalNotice = nil
        avatarRemovalNoticeTone = .success
    }

    /// 프로필 사진 삭제 + 팀 새로고침. 사진이 없던 사람이 눌러도 **성공**이다(서버 404 를 코어가 "없다"로 읽는다) —
    /// 그래서 화면은 사진 유무로 이 버튼을 감추거나 잠그지 않는다.
    func removeAvatar() {
        Task { @MainActor in await performAvatarRemoval() }
    }

    /// 결과를 **행 안에** 남긴다(`avatarRemovalNotice`). `syncMessage` 는 팝오버에만 보이므로 그것만 세우면
    /// 설정 창에서 누른 사람은 성공도 실패도 못 본다(v0.3.36 검토 지적 ②). 둘 다 세운다 — 팝오버를 보던 사람도 있다.
    @discardableResult
    func performAvatarRemoval() async -> Bool {
        // 연타 가드. 없으면 확인 버튼 두 번에 두 요청이 나가고, 둘째가 늦게 실패하면 방금 성공한 화면 위에
        // 실패 문구가 덮인다(별명 저장이 같은 이유로 같은 가드를 쓴다).
        guard !isRemovingAvatar else { return false }
        // 로그인 전에는 **말은 한다**. 조용히 return 하면 눌러도 아무 일이 없는 버튼이 된다(검토 지적 ⑤ —
        // 뷰도 이 상태에서 버튼을 잠그지만, 게이트는 짝으로 있어야 한다).
        guard session != nil else {
            setAvatarRemovalNotice(AvatarRemovalText.signedOutMessage, tone: .failure)
            return false
        }
        isRemovingAvatar = true
        defer { isRemovingAvatar = false }
        let generation = sessionGeneration
        do {
            // 서버 문이 열렸으면 새 길 — 옛 자리 파일이 공개 주소에 남았으면 '되돌렸어요'가 아니라 '파일이 남았다'(아이폰과 같은 판정).
            let outcome = try await withSessionRetry { activeSession in
                try await removeAvatarForServer(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID
                )
            }
            guard generation == sessionGeneration else { return false }
            // 낙관 대입을 하지 않는다 — 표시는 서버가 돌려준 팀 목록에서 온다(아바타 업로드와 같은 규약).
            await refreshTeamStatus()
            guard generation == sessionGeneration else { return false }
            switch outcome {
            case .removed:
                // ← 반드시 refresh 뒤(그 함수가 성공 경로 끝에서 syncMessage 를 "동기화됨"으로 덮는다).
                setAvatarRemovalNotice(AvatarRemovalText.successMessage, tone: .success)
                return true
            case .tableClearedFileLeft:
                // 표는 비었으니 화면에는 기본 캐릭터가 뜬다 — 그런데 공개 버킷에는 얼굴이 남아 있다.
                // 이걸 "되돌렸어요"라고 말하면 거짓말이다(검토 지적 ③).
                setAvatarRemovalNotice(AvatarRemovalText.fileLeftMessage, tone: .warning)
                return false
            }
        } catch {
            guard generation == sessionGeneration else { return false }
            setAvatarRemovalNotice(
                authMessage(for: error, fallback: AvatarRemovalText.failureMessage),
                tone: .failure
            )
            return false
        }
    }

    /// 결과 한 줄을 행과 팝오버 **양쪽에** 세운다. 한 곳에서만 세우면 본 사람과 못 본 사람이 갈린다.
    /// 되돌리기 결과를 **두 자리**에 세운다. 설정 행에는 전문(`avatarRemovalNotice`)을, 팝오버 푸터에는 짧은 쪽
    /// (`shortForFooter`)을 둔다 — 푸터는 한 줄이라 긴 문장은 **뒤가 잘리고, 잘리는 쪽이 하필 "다시 시도해 주세요"**다
    /// (검토 지적 ①). 버튼을 누른 사람은 설정 창을 보고 있으므로 행이 정본이고, 푸터는 곁눈질용 요약이다.
    private func setAvatarRemovalNotice(_ message: String, tone: AvatarRemovalNoticeTone) {
        avatarRemovalNotice = message
        avatarRemovalNoticeTone = tone
        syncMessage = AvatarRemovalText.shortForFooter(message)
    }

    /// 별명(표시명) 변경. 서버 set_display_name 이 정규화·길이·중복·쿨타임을 **전부** 판정하고 여기서는
    /// 그 status 를 화면 문구로 옮기기만 한다. 반환값(성공 여부)으로 뷰가 편집 행을 닫을지 정한다
    /// (실패면 입력을 유지해 바로 고쳐 재시도할 수 있게 한다).
    ///
    /// **문구(syncMessage)는 반드시 refreshTeamStatus 뒤에 세운다.** 그 함수가 성공 경로 끝에서 syncMessage 를
    /// "동기화됨"으로 덮으므로 앞에 두면 안내가 즉시 사라진다 — 바로 위 performAvatarUpdate 가 같은 이유로
    /// 같은 순서를 쓴다.
    @discardableResult
    func updateDisplayName(_ raw: String) async -> Bool {
        // 연타 가드가 없으면 저장 버튼 두 번에 두 요청이 나가고, 첫 요청이 성공한 뒤 두 번째가 unchanged/cooldown 을
        // 받아 방금 성공한 화면 위에 실패 문구를 덮는다.
        guard session != nil, !isUpdatingDisplayName else { return false }
        let name = Self.normalizedDisplayName(raw)
        guard !name.isEmpty else {
            displayNameNotice = "별명을 입력해 주세요"
            isDisplayNameNoticeError = true
            return false
        }
        guard name.unicodeScalars.count <= Self.displayNameMaxLength else {
            displayNameNotice = "별명은 \(Self.displayNameMaxLength)자까지 쓸 수 있어요"
            isDisplayNameNoticeError = true
            return false
        }
        isUpdatingDisplayName = true
        defer { isUpdatingDisplayName = false }
        let generation = sessionGeneration
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.setDisplayName(accessToken: activeSession.accessToken, name: name)
            }
            guard generation == sessionGeneration else { return false }
            switch DisplayNameChangeOutcome(response: response) {
            case .ok(let applied):
                // 서버가 실제로 저장한 값을 그대로 쓴다 — 클라 정규화와 한 글자라도 다르면 다음 폴링에서
                // 이름이 눈앞에서 바뀌는 깜빡임이 된다(그래서 낙관 대입도 하지 않는다).
                let stored = applied.isEmpty ? name : applied
                if displayName != stored { displayName = stored }
                defaults.set(stored, forKey: Self.displayNameKey)
                let now = Date()
                displayNameChangedAt = now
                displayNameAvailableAt = now.addingTimeInterval(Self.displayNameCooldownSeconds)
                displayNameNotice = nil
                isDisplayNameNoticeError = false
                refreshDisplayNameLock(now: now)
                // 팀 목록 내 행 이름은 서버 응답에서 온다 — 낙관 대입 대신 왕복 후 갱신(아바타와 같은 규약).
                await refreshTeamStatus()
                guard generation == sessionGeneration else { return false }
                syncMessage = "별명 변경됨"          // ← 반드시 refresh 뒤
                return true
            case .unchanged:
                // 이미 같은 이름 — 서버가 아무것도 바꾸지 않았고 쿨타임도 소모되지 않았다. 조용히 닫는다.
                displayNameNotice = nil
                isDisplayNameNoticeError = false
                return true
            case .taken:
                displayNameNotice = "이미 쓰고 있는 별명이에요"
                isDisplayNameNoticeError = true
                return false
            case .cooldown(let retryAfterSeconds):
                // 서버가 준 잔여 시간을 **그대로** 만료 시각으로 쓴다(기준 시각 역산 없음 — 왕복은 경계에서
                // 화면의 월·일을 하루 밀어 버릴 여지만 키운다).
                let availableAt = Date().addingTimeInterval(TimeInterval(retryAfterSeconds))
                displayNameAvailableAt = availableAt
                displayNameNotice = Self.displayNameCooldownMessage(availableAt: availableAt)
                isDisplayNameNoticeError = false     // 쿨타임은 오류가 아니라 상태다.
                refreshDisplayNameLock()
                return false
            case .tooLong(let maxLength):
                displayNameNotice = "별명은 \(maxLength)자까지 쓸 수 있어요"
                isDisplayNameNoticeError = true
                return false
            case .empty:
                displayNameNotice = "별명을 입력해 주세요"
                isDisplayNameNoticeError = true
                return false
            case .invalid:
                // 마이그레이션 미적용 서버의 RPC 404(PGRST202)도 여기로 수렴한다.
                displayNameNotice = "지금은 별명을 바꿀 수 없어요"
                isDisplayNameNoticeError = true
                return false
            }
        } catch {
            guard generation == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            displayNameNotice = "연결이 불안정해요. 잠시 후 다시 시도해 주세요"
            isDisplayNameNoticeError = true
            return false
        }
    }

    func syncCurrentStatus(
        durationSeconds: Int? = nil,
        sessionStartedAt: Date? = nil,
        endedAt: Date? = nil,
        autoCloseReason: AutoCloseReason? = nil
    ) {
        guard session != nil else {
            snapshot.pendingSync = true
            syncMessage = "로그인 필요"
            refreshMenuBarTitle()
            return
        }

        // 조작을 큐에 추가한다(덮어쓰지 않는다). 각 항목은 자체 세션 정보를 동봉해 나중 드레인에서 정확히 재생된다.
        // 소유자(userID)도 함께 실어, 강제 로그아웃 후 다른 계정이 로그인하면 그 계정 것이 아닌 항목만 버린다.
        let ownerUserID = session?.userID
        // 세션 ID 가 없어 새로 만드는 폴백도 정규화해 둔다 — 이 값이 그대로 서버 work_sessions.id 가 되고,
        // 다음 폴링에서 소문자로 되돌아와 로컬 값과 비교되기 때문이다(정규화 지점을 한 곳으로 모으는 규약).
        let fallbackSessionID = Self.canonicalSessionID(UUID().uuidString)!
        let item: PendingWorkItem
        if snapshot.isWorking {
            item = PendingWorkItem(
                id: UUID(),
                operation: .start,
                sessionID: currentSessionID ?? fallbackSessionID,
                sessionStartedAt: startedAt,
                endedAt: nil,
                ownerUserID: ownerUserID
            )
        } else {
            item = PendingWorkItem(
                id: UUID(),
                // 폴백도 인자 시각 기준이다(팝오버 시계가 아니라 — 닫힌 팝오버에서 그 시계는 얼어 있다, M1).
                operation: .stop(durationSeconds: durationSeconds ?? todayDuration(at: endedAt ?? clock())),
                sessionID: currentSessionID ?? fallbackSessionID,
                sessionStartedAt: sessionStartedAt,
                endedAt: endedAt,
                ownerUserID: ownerUserID,
                autoCloseReason: autoCloseReason
            )
        }
        // in-flight 동안 '대기' 표시를 켜지 않는다(정상 왕복마다 라벨이 깜빡이는 것 방지).
        // 실패 시 runPendingSync 의 catch 가 pendingSync 를 켜고, 드레인 완료가 끈다.
        pendingItems.append(item)
        refreshMenuBarTitle()

        enqueueSync()
    }

    func retryPendingSync() async {
        guard !pendingItems.isEmpty, session != nil else {
            return
        }
        enqueueSync()
        await syncTask?.value
    }

    func enqueueSync() {
        let previous = syncTask
        syncTask = Task { @MainActor [weak self] in
            await previous?.value
            // 깨움 결합 게이트가 서 있으면(v0.2.38 M7) 결합(또는 상한 10초)까지 기다린다 — 뚜껑을 연 직후의 잠자기 정정
            // PATCH 가 Wi-Fi 가 붙기 전에 나가 실패 → "대기" 라벨 → 재시도로 도는 헛왕복을 없앤다. 게이트는 이 큐를
            // 기다리지 않으므로(루프를 내렸다 되살릴 뿐) 순환 대기는 없고, 큐 항목 자체는 영속이라 잃지 않는다.
            await self?.awaitWakeGate()
            await self?.runPendingSync()
        }
    }

    private func runPendingSync() async {
        guard session != nil, !pendingItems.isEmpty else {
            return
        }
        // 막힌 동안(판 1 §7-2)은 내보내지 않는다 — **버리지도 않는다**. 큐는 디스크에 남아 풀리면 다음 박자가, 업데이트하면
        // 새 판이 이어 보낸다(WorkTimerStoreBootstrap 머리말).
        guard !isBlockedForUpdate else { return }
        let generation = sessionGeneration

        // 큐를 순서대로 드레인한다. 한 항목이라도 실패하면 그 지점에서 멈춰(순서 보존) 다음 주기에 재시도한다.
        while let item = pendingItems.first {
            do {
                try await performPendingOperation(item)
                // 서버 실행이 끝난 항목은 세대와 무관하게 큐에서 제거한다(세대 가드보다 앞에 둔다) — 세대 증가로
                // 완료 항목이 잔류하면 큐는 clearPersistedSession(강제 로그아웃)을 살아남는 로컬 장부라
                // 재로그인 후 같은 sessionID 로 이중 재생(409)된다. 계정이 바뀐 경우엔 로그인 시점의
                // adoptWorkStateOwner 가 이미 남의 항목을 걷어냈으므로 first 가 달라져 이 제거가 no-op 이 된다.
                if pendingItems.first?.id == item.id {
                    pendingItems.removeFirst()
                }
                guard generation == sessionGeneration else { return }
            } catch {
                guard generation == sessionGeneration else { return }
                snapshot.pendingSync = true
                syncMessage = authMessage(for: error, fallback: "동기화 실패")
                refreshMenuBarTitle()
                return
            }
        }

        guard generation == sessionGeneration else { return }
        snapshot.pendingSync = false
        refreshMenuBarTitle()
        await refreshTeamStatus()
    }

    /// `.start` 가 23505(`work_sessions_one_open_per_user`)로 거절됐을 때 **큐를 녹인다.**
    ///
    /// ── 이 함수가 있는 이유 (2026-10-09 운영 사고) ────────────────────────────────────────────────
    /// 아이맥이 세션을 열어 둔 채 남았고 맥북의 [근무 시작] INSERT 가 23505 에 걸렸다. `runPendingSync` 는
    /// 순서 보존 때문에 **실패한 항목 자리에서 멈춘다** — 그래서 그 뒤의 근무 조작 4건이 통째로 갇혔다
    /// (실측: 1시간 7분 + 12분 + 2초 + 진행 중 세션. 슬롯을 비워 주자 2분 만에 전부 올라왔다).
    ///
    /// ── 계약 ─────────────────────────────────────────────────────────────────────────────────────
    /// **정상 반환 = 이 항목은 끝났다**(호출자가 큐에서 뺀다). **던지기 = 순서 보존 재시도**(오늘과 같은 결말).
    /// 그 둘 말고는 없다. 그리고 **로컬 상태를 건드리지 않는다** — 흡수·타이머·소유권은 드레인 끝의
    /// `refreshTeamStatus()`(:1761) → `applyRemoteOwnStatus` 재흡수 경로가 **이미 감사된 세대 가드와 함께**
    /// 수행한다. 여기서 로컬을 덮으면 왕복 중 사용자가 누른 종료가 조용히 되돌려진다.
    ///
    /// ★ **끝 시각을 절대 고르지 않는다.** 끝의 정본은 셋뿐이다 — 큐의 `.stop` · 잠자기 마커 ·
    ///   "아직 안 끝났다". 셋 중 아무것도 없으면 **아무것도 쓰지 않고** 되던진다. 설계 심사에서 끝을
    ///   추정하는 안들이 전부 깨졌다(최악 3시간 55분을 지어냈다).
    private func resolveStartBlockedByOpenSession(_ item: PendingWorkItem, keying: WorkWriteKeying) async throws {
        let authGeneration = sessionGeneration
        let writeGeneration = workStateWriteGeneration
        let mineID = Self.canonicalSessionID(item.sessionID)
        guard let mineStart = item.sessionStartedAt else {
            // 시작 시각을 모르면 겹침도 정산도 판단할 수 없다. 아무 판단도 하지 않는다.
            throw SupabaseWorkServiceError.sessionAlreadyOpen
        }

        // ── (1) 사실을 읽는다. 오류 **문자열**을 근거로 움직이지 않는다.
        //    SupabaseWorkHTTP.swift:92~99 의 23505 판정은 `rawBody.contains("23505")` 라 다른 표의 유니크
        //    위반도 같은 값으로 접힌다. 그 넓은 OR 는 **고치지 않는다**(제약명을 안 실어 주는 서버에서
        //    해소가 통째로 죽는다). 대신 "내 열린 세션이 실제로 있다"를 본 뒤에만 움직여 오분류를 무해하게 만든다.
        let rows = try await withSessionRetry { activeSession in
            try await service.fetchMyOverlappingSessions(
                accessToken: activeSession.accessToken,
                userID: activeSession.userID,
                since: mineStart
            )
        }
        guard authGeneration == sessionGeneration else { throw CancellationError() }
        guard writeGeneration == workStateWriteGeneration else {
            // 왕복 중 사용자가 시작/종료를 눌렀다 = 방금 읽은 사실이 이미 낡았다. 다음 주기가 다시 본다.
            throw SupabaseWorkServiceError.sessionAlreadyOpen
        }

        /// 한 번 더 열어 본다. 성공하면 도장까지 찍고 항목을 끝낸다.
        func retryStart() async -> Bool {
            guard let id = try? await withSessionRetry({ activeSession -> String? in
                try await service.startWork(
                    accessToken: activeSession.accessToken, keying: keying,
                    userID: activeSession.userID, sessionID: item.sessionID, startedAt: mineStart
                )
            }) else { return false }
            if id == mineID { confirmedServerSessionID = id }
            return true
        }

        guard let blocker = rows.first(where: { $0.endedAt == nil }),
              let blockerID = Self.canonicalSessionID(blocker.id)
        else {
            // 열린 행이 안 보인다 = 23505 오분류였거나, 그 사이 닫혔거나, 탈퇴한 팀의 세션이라 RLS 로 안 보인다.
            // 한 번만 다시 열어 보고 아니면 되던진다 — 보이지 않는 것을 근거로 정산하지 않는다.
            if await retryStart() { return }
            throw SupabaseWorkServiceError.sessionAlreadyOpen
        }

        if blockerID == mineID {
            // 방어: 막은 행이 **내 것**이다(ack 유실 뒤 재발사). 이미 올라가 있으니 항목은 끝났다.
            confirmedServerSessionID = blockerID
            return
        }

        // ── (2) 슬롯을 **서버 기준으로** 비워 본다. 아무것도 잃지 않는 최선의 결말이다.
        //    마감 시각은 서버가 last_signal 로 정하므로 우리가 시각을 고르지 않는다.
        if clock().timeIntervalSince(lastScavengeAt) >= Self.scavengeThrottleSeconds {
            lastScavengeAt = clock()
            _ = try? await withSessionRetry { activeSession in
                try await service.closeAbandonedSessions(accessToken: activeSession.accessToken)
            }
            guard authGeneration == sessionGeneration else { throw CancellationError() }
            guard writeGeneration == workStateWriteGeneration else {
                throw SupabaseWorkServiceError.sessionAlreadyOpen
            }
            if await retryStart() { return }
        }

        // ── (3) 여전히 막혔다. **끝 시각의 정본이 어디 있는가**로만 가른다.

        // (3-a) 같은 세션의 `.stop` 이 뒤에 줄 서 있다 → 끝은 그 항목이 들고 있다. 여기서 앞 구간을 적으면
        //       같은 시간이 두 번 기록된다. `stopWork` 의 0행 폴백 POST 가 시작·종료 **정본**을 담은
        //       닫힌 행을 자립적으로 만든다(닫힌 INSERT 는 부분 유니크에 안 걸린다).
        if pendingItems.contains(where: { other in
            guard other.id != item.id,
                  Self.canonicalSessionID(other.sessionID) == mineID
            else { return false }
            if case .stop = other.operation { return true }
            return false
        }) {
            return
        }

        // (3-b) 이 맥이 **지금 그 세션을 살고 있다** → 끝은 "아직 안 끝났다"이다. 이 앱의 다른 모든 자리
        //       (로컬 타이머·메뉴바 라벨·언젠가 나갈 stop)가 하는 주장과 **같은 주장**이라 새 사실을
        //       지어내지 않는다. 그래서 [내 시작, 서버가 덮기 시작하는 지점) 만 닫힌 행으로 정산한다 —
        //       두 끝 모두 정본이고 어떤 행과도 겹치지 않는다.
        if startedAt != nil, Self.canonicalSessionID(currentSessionID) == mineID {
            var coverageStart = Date.distantFuture
            for row in rows {
                guard let at = await service.parseDate(row.startedAt) else { continue }
                coverageStart = min(coverageStart, max(at, mineStart))
            }
            if coverageStart == .distantFuture { coverageStart = mineStart }
            // 1초도 안 되는 구간은 적지 않는다(경계에서 0초·음수 행이 생긴다).
            if coverageStart.timeIntervalSince(mineStart) >= 1 {
                try await withSessionRetry { activeSession in
                    try await service.insertClosedSession(
                        accessToken: activeSession.accessToken, keying: keying,
                        userID: activeSession.userID, sessionID: item.sessionID,
                        startedAt: mineStart, endedAt: coverageStart
                    )
                }
            }
            // 이 id 는 **열린 행으로는** 서버에 없다 — 공유 행 쓰기 금지를 명시한다.
            // 흡수는 드레인 끝의 refreshTeamStatus 가 한다.
            confirmedServerSessionID = nil
            return
        }

        // (3-c) 이 항목은 **낡은 초안**이다(프로세스가 죽어 로컬 세션이 없는데 그 뒤 다른 세션이 열렸다).
        //       버린다. 이 설계가 시간을 잃는 **유일한 자리**이고, 그래서 여기 적어 둔다 — 남겨 두면
        //       슬롯이 비는 순간 끝을 모르는 행이 열려 사용자의 **현재** 근무를 다시 막는다.
        if startedAt != nil, Self.canonicalSessionID(currentSessionID) != mineID {
            return
        }

        // (3-d) 그 밖 전부 → 오늘과 똑같이 되던진다. 순서는 지켜지고 문구는 이제 정확해진다
        //       ("이미 다른 곳에서 근무 중이에요" — AuthErrorRules.swift:60).
        //       결함 B 수리로 내 유령 하트비트가 사라지므로 공유 셀이 낡아 **서버의 10분 그물이 되살아난다**:
        //       cron 또는 다음 폴링의 스캐빈저가 블로커를 마지막 신호로 마감하고, 그 다음 드레인에서
        //       이 항목이 **사용자가 누른 시각 그대로** 성공한다. 손실 0, 위조 0.
        throw SupabaseWorkServiceError.sessionAlreadyOpen
    }

    private func performPendingOperation(_ item: PendingWorkItem) async throws {
        guard let keying = workWriteKeying else {
            // 소속 팀이 없으면(사람 키 문이 아직 안 열린 서버) 근무 시작/종료를 서버에 반영할 수 없다.
            throw SupabaseWorkServiceError.authMessage("소속 팀이 없어요 — 팀 코드로 참여해 주세요")
        }
        switch item.operation {
        case .start:
            // 항목이 동봉한 세션ID/시작시각을 쓴다 — 오프라인 복구 시 서버 started_at 이 실제 시작시각으로 기록된다.
            do {
                let insertedID: String? = try await withSessionRetry { activeSession in
                    return try await service.startWork(
                        accessToken: activeSession.accessToken,
                        keying: keying,
                        userID: activeSession.userID,
                        sessionID: item.sessionID,
                        startedAt: item.sessionStartedAt ?? Date()
                    )
                }
                // 도장 규칙 (a): **서버가 그 행을 돌려줬다.** 공유 행 쓰기가 열리는 정상 경로가 여기다.
                // nil(= 내 id 를 가진 행이 이미 있다 — 큐 재재생)은 찍지 않는다: 그 행이 열려 있는지
                // 닫혀 있는지 모르기 때문이다. 다음 폴링의 openSession 이 규칙 (b)/(c)로 정확히 판정한다.
                if let insertedID, insertedID == Self.canonicalSessionID(item.sessionID) {
                    confirmedServerSessionID = insertedID
                }
            } catch SupabaseWorkServiceError.sessionAlreadyOpen {
                // ★ 23505 는 "중복"이지 "무효"가 아니다. 버리지도 않고(근무가 사라진다) 영원히 재시도하지도
                //   않는다(큐 전체가 멈춘다 — 2026-10-09 사고의 정체). 해소기로 넘긴다.
                try await resolveStartBlockedByOpenSession(item, keying: keying)
            }
        case .stop(let durationSeconds):
            try await withSessionRetry { activeSession in
                try await service.stopWork(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    startedAt: item.sessionStartedAt ?? Date(),
                    endedAt: item.endedAt ?? Date(),
                    durationSeconds: durationSeconds,
                    fallbackSessionID: item.sessionID,
                    // 사유는 큐 항목이 나른다. 서버가 이 세션을 먼저 닫아 뒀다면(뚜껑 닫고 나간 사람 —
                    // 스캐빈저가 10분 뒤 'abandoned' 로 마감한다) stopWork 가 그 자리에서 사유를 sleep 으로
                    // 정정한다. 정정이 빠지면 서버에 사실과 다른 마감 사유가 남는다.
                    autoClosedReason: item.autoCloseReason
                )
            }
        case .reopen:
            try await performQuickResumeReopen(item, keying: keying)
        }
    }

    /// 5분 이어 가기의 서버 몫(0.3.89 — WorkTimerStoreQuickResume). 같은 큐에서 그 세션의 `.stop` 뒤에 돈다.
    ///  (1) 그 종료(`item.endedAt`) 뒤에 시작했거나 그 뒤까지 이어진 **내 다른 세션**이 있으면 되열지 않는다 — 열린 것이면
    ///      (다른 기기에서 지금 근무 중) 로컬만 내리고 드레인 끝의 흡수가 그 근무를 받아 오게 하고, 닫힌 것이면(폰에서
    ///      잠깐 켰다 끔) 누른 시각으로 새 근무를 연다.
    ///  (2) 되연다. 행이 돌아오면 끝. 0행(그새 사라졌다)이면 새 근무를 연다. 23505(그 사이 다른 기기가 근무를 열었다)면
    ///      로컬만 내린다.
    /// 네트워크 오류는 그대로 던진다 — 순서 보존 재시도(이 큐의 다른 항목과 같다).
    private func performQuickResumeReopen(_ item: PendingWorkItem, keying: WorkWriteKeying) async throws {
        let mine = Self.canonicalSessionID(item.sessionID)
        if let since = item.endedAt {
            let rows = try await withSessionRetry { activeSession in
                try await service.fetchMyOverlappingSessions(
                    accessToken: activeSession.accessToken,
                    userID: activeSession.userID,
                    since: since
                )
            }
            let others = rows.filter { Self.canonicalSessionID($0.id) != mine }
            if others.contains(where: { $0.endedAt == nil }) {
                abandonFailedQuickResume(sessionID: item.sessionID, notify: false)
                return
            }
            if !others.isEmpty {
                restartFreshAfterFailedQuickResume(item)
                return
            }
        }
        // 저절로 끝난 근무의 30분 이어 가기(0.4.9 — 사유를 실은 항목)만: 서버의 그 행이 정말 저절로 닫힌 그대로인가. 뚜껑을 닫은 ·
        // 인터넷이 끊긴 사이 사람이 폰에서 그 근무를 끝냈으면(사유 없음) · 그 뒤 다른 기기가 들고 있다 닫았으면(끝 시각이 늦다)
        // 되열지 않고 누른 시각으로 새 근무를 연다 — 되열면 사람이 끝낸 뒤의 시간이 근무가 된다(리뷰 12-18 지적 1).
        // 5분 이어 가기(사유 없음)는 이 조회를 하지 않는다(예전 바이트 그대로). 네트워크 오류는 던진다(순서 보존 재시도).
        if item.autoCloseReason != nil {
            guard try await autoClosedRowStillAllowsResume(sessionID: mine ?? item.sessionID, expectedEndedAt: item.endedAt) else {
                restartFreshAfterFailedQuickResume(item)
                return
            }
        }
        do {
            let reopenedID = try await withSessionRetry { activeSession in
                try await service.reopenSession(
                    accessToken: activeSession.accessToken,
                    keying: keying,
                    userID: activeSession.userID,
                    sessionID: item.sessionID,
                    statusOnlyWhenReopened: true
                )
            }
            if let reopenedID, reopenedID == mine {
                // 도장 규칙 (a): 서버가 그 행을 돌려줬다.
                confirmedServerSessionID = reopenedID
                // 이어 가기가 누적에서 뺀 몫은 이제 진행 세션이 센다 — 되돌릴 일이 없다.
                if let share = quickResumeWithdrawnShare, share.sessionID == mine { quickResumeWithdrawnShare = nil }
                return
            }
            restartFreshAfterFailedQuickResume(item)
        } catch SupabaseWorkServiceError.sessionAlreadyOpen {
            abandonFailedQuickResume(sessionID: item.sessionID, notify: false)
        }
    }

    /// 내 소유 세션이 서버에서 abandoned 로 닫혀 강하할 때의 사용자 통보 한 줄(v0.2.36 W3).
    /// 노출 수명은 refreshTeamStatus 의 정규화 가드가 준다(세운 그 주기는 살고, 다음 정상 폴링이 덮는다).
    static let remoteAbandonedCloseNotice = "연결이 끊겨 근무가 자동 종료됐어요"
    /// 신호가 신선한 채 서버에서 내려간 근무(0.3.51) — 폰의 [근무 종료] · 다른 맥의 종료가 대표다. 사고가 아니라 사용자의 손이다.
    static let remoteEndedElsewhereNotice = "다른 기기에서 근무를 끝냈어요"

    /// 서버 스냅샷의 '내 행'을 로컬 상태로 흡수한다(앱 재시작 복구/타 기기 조작 반영).
    /// writeGeneration 은 이 응답을 발사하기 직전의 workStateWriteGeneration 이다. 값이 그 사이 올랐다면
    /// (= 사용자가 방금 시작/종료를 눌렀다면) 흡수를 통째로 건너뛴다 — 낡은 응답이 방금 누른 조작을 되돌리는
    /// 스냅백 금지. 팀원 목록/문구 반영은 호출자가 이미 마친 뒤라 팀 뷰는 정상적으로 갱신된다.
    func applyRemoteOwnStatus(writeGeneration: Int) {
        guard writeGeneration == workStateWriteGeneration else {
            return
        }

        guard pendingItems.isEmpty else {
            return
        }

        guard let session,
              let ownMember = teamMembers.first(where: { $0.id == session.userID })
        else {
            return
        }

        // ★ 도장 규칙 (c): **열린 행이 내 도장과 다르면 즉시 지운다.** 도장은 "그때 있었다"가 아니라
        //   "지금 있다"여야 한다 — 흡수 맥이 블로커를 종료하면 원 소유 맥의 세션은 서버에서 닫히는데,
        //   이 지움이 없으면 그 맥이 **닫힌 id 를 계속 방송한다**(2026-10-09 아이맥이 정확히 그랬다:
        //   내가 그 세션을 마감한 뒤에도 4시간 동안 그 id 로 하트비트가 나갔다).
        //
        //   **'다르면'이지 '없으면'이 아니다.** 찢어진 읽기(work_statuses 만 먼저 도착 — 병렬 GET,
        //   SupabaseWorkService.swift:88)에서는 openSession 이 nil 로 오는데, 그때 지우면 멀쩡한 세션의
        //   하트비트가 한 주기 끊긴다. 증거의 부재는 아무것도 증명하지 않는다(이 파일의 일방향 원칙).
        if let serverOpenID = ownMember.openSession?.id,
           serverOpenID != confirmedServerSessionID {
            confirmedServerSessionID = nil
        }

        // [v0.2.36 W2 — 잠자기 정정 수용 지점] 서버 스캐빈저가 abandoned(복원 불가)로 먼저 닫아 둔
        // **이 맥 소유** 세션을 폴링이 발견한 순간. didWake 가 아니라 여기가 발화점이어야 하는 이유:
        //  (1) 깨어난 직후엔 폴링 루프의 Task.sleep 이 즉시 재개돼 이 함수가 didWake 보다 먼저 로컬을
        //      내리고, 그 뒤의 handleWake 는 startedAt 가드에서 조기 반환한다(경쟁의 결정적 패자),
        //  (2) 다크웨이크는 didWake 자체가 없다,
        //  (3) 잠자는 사이 앱이 죽으면(업그레이드·크래시) 메모리 상태가 통째로 없다.
        // 세 경우 모두 handleSleep 이 영속해 둔 마커(PendingSleepClose)가 유일한 관측이고, 이 지점은
        // 세 경우 전부가 반드시 지난다. 정정 stop(reason=sleep)이 드레인되면 서버 stopWork 의 0행
        // 갈래가 correctAutoClose 로 사유를 sleep 으로 고친다 — 마감 사유가 사실과 같아야 사후 분석도
        // 정정도 가능하다.
        // ★ 아래 서버 today 덮어쓰기보다 **앞**이어야 한다(이중 가산 금지). (a) 갈래의 autoStop 관문은
        //   회계를 스스로 하는데(accumulatedSeconds += 정정 몫), 서버 today 는 이 세션의 abandoned 마감
        //   몫을 이미 포함하므로 먼저 덮으면 같은 구간이 두 번 더해진다. "정정 전 로컬 누적 + 정정 몫"은
        //   handleWake 정상 경로와 같은 값이고, 정정이 서버에 닿은 뒤의 폴링이 서버 값으로 수렴시킨다.
        if ownMember.status == .offWork, let marker = pendingSleepCloseMarker() {
            // 마감 시각 산식은 handleWake 와 동일 계약: min 은 절전 대기 시간만큼의 덤 제거,
            // 바깥 max 는 시작 시각 클램프(0초 세션 = 근무 전체 소실 방지).
            let sleepEndedAt = max(
                marker.sessionStartedAt,
                min(marker.sleepBeganAt, marker.lastInputAt ?? marker.sleepBeganAt)
            )
            if startedAt != nil, !adoptedRemoteSession,
               Self.canonicalSessionID(currentSessionID) == marker.sessionID {
                // (a) 경쟁 갈래: 로컬은 아직 근무중인데 서버는 이미 닫았다. autoStop 관문
                //     (closeOwnedSessionLocally)이 세대 증가·회계·큐잉(reason=sleep)·소유권 해제·
                //     teardown·라벨/배너 갱신·마커 소거까지 전부 수행하므로 여기서는 그중 무엇도
                //     중복하지 않는다(이중 가산·이중 teardown 금지의 근거). 마커 소거를 여기서도
                //     명시하는 이유: 이 소거가 이 갈래의 "정정은 1회"를 지키는 계약이다.
                clearPendingSleepClose()
                closeOwnedSessionLocally(
                    endedAt: sleepEndedAt,
                    message: "잠자기로 자동 근무종료됨",
                    reason: .sleep
                )
                // 서버가 이미 닫은 id 다 — (.offWork,.some) 가지의 기존 계약 그대로 잔존 세션 ID 를
                // 끊는다(닫힌 id 가 재흡수/폴백 POST 로 서버에 되돌아가는 사고 방지). autoStop **뒤**인
                // 이유: 큐 항목이 이 값을 실어야 정정 PATCH 가 그 세션을 명중한다.
                currentSessionID = nil
                // 이후의 강하 로직(startedAt=nil·소유 해제·스냅샷)은 autoStop 이 방금 한 일과 겹친다
                // (이중 teardown) — 여기서 끝낸다. 꼬리의 백스톱/반납 관측도 소유 해제로 전부 no-op 이다.
                return
            }
            if startedAt == nil, isOwnedByThisMac(marker.sessionID) {
                // (b) 재실행 갈래: 잠자는 사이 앱이 죽어 didWake 도 로컬 근무 상태도 없다. 영속 마커 +
                //     영속 소유 ID 가 "그 세션은 잠자기로 닫혔어야 했다"의 증거 전부다. autoStop 은
                //     부를 수 없고(startedAt 가드) 회계도 아래 서버 today 반영이 이미 옳으므로,
                //     정정 stop 항목만 큐에 실어 기존 드레인 → 0행 → correctAutoClose 경로를 태운다.
                clearPendingSleepClose()
                pendingItems.append(PendingWorkItem(
                    id: UUID(),
                    operation: .stop(
                        durationSeconds: max(0, Int(sleepEndedAt.timeIntervalSince(marker.sessionStartedAt)))
                    ),
                    sessionID: marker.sessionID,
                    sessionStartedAt: marker.sessionStartedAt,
                    endedAt: sleepEndedAt,
                    ownerUserID: session.userID,
                    autoCloseReason: .sleep
                ))
                // 서버가 닫은 세션의 소유 표식은 증거 수명을 다했다((.offWork,.some) 가지와 같은 규약 —
                // 남기면 다음 실행이 죽은 ID 를 '내 세션'으로 되찾으려 든다).
                releaseSessionOwnership()
                enqueueSync()
                // 강하시킬 로컬 근무가 없으므로 아래 정상 흐름(서버 today 반영 등)은 그대로 계속한다.
            }
        }

        accumulatedSeconds = ownMember.todayDurationSeconds
        accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock())

        switch (ownMember.status, startedAt) {
        case (.working, nil):
            adoptRemoteSession(ownMember)
        case (.offWork, .some(let closedSessionStart)):
            // [v0.2.36 W3 — 침묵 제거] 이 맥 소유 세션이 서버에서 닫혀 내려가는데(잠자기 마커도 없다 —
            // 깨어있는 채 네트워크 단절 → 10분 뒤 abandoned 마감이 대표) 지금까지는 통보·배너·정정이
            // 전부 0이었다. 피해자는 아무것도 모른 채 재시작 지연을 겪는다. 10분 되돌리기 배너가 유일한 구제다.
            //
            // 신호 공백 게이트(> 스캐빈저 임계 10분)를 거는 이유: 신선한 신호의 (.offWork,.some) 강하는
            // "다른 맥에서 사용자가 방금 직접 누른 종료"가 대표라 사고가 아니다(통보하면 헛경보).
            // seen 미상은 기존대로 침묵한다(모를 때 헛경보를 만들지 않는다).
            if !adoptedRemoteSession,
               let seen = ownMember.lastSeenAt ?? ownMember.updatedAt,
               clock().timeIntervalSince(seen) > Self.abandonedSessionThresholdSeconds {
                // 재개 대상 등록은 아래 releaseSessionOwnership() 이 증거(소유 강도)를 지우기
                // **전**이어야 한다 — autoCloseAbandonedOwnSessionIfNeeded 의 lastAutoClosedClaimStrength
                // 규약 그대로다(강도 상속 없이는 재개가 강한 소유자를 둘로 만든다).
                lastAutoClosedSessionID = Self.canonicalSessionID(currentSessionID)
                lastAutoClosedStartedAt = closedSessionStart
                // ★ 자동 재개 30분 창의 앵커. 서버의 마감 시각은 응답에 없고, 스캐빈저가 정확히
                //   마지막 신호(coalesce(last_seen_at, updated_at))로 마감하므로 그 값이 곧 ended_at 이다.
                //   여기 위 게이트가 이미 "신호 공백 > 10분"을 요구하므로 갭은 10분 이상이고,
                //   30분을 넘기면 재개 대상에서 자동으로 빠진다(= 오래 끊겼던 근무는 되살아나지 않는다).
                lastAutoClosedEndedAt = seen
                lastAutoClosedReason = .abandoned
                lastAutoClosedClaimStrength = isOwnedByThisMac(currentSessionID)
                    ? ownedSessionClaimStrength
                    : .weak
                stampAutoCloseResumeScope()
                // 재개하면 이 세션이 다시 진행 세션이 되므로, 위에서 서버 today 로 덮은 누적에서 도로
                // 빼야 할 이 세션 몫(같은 seen 기준).
                lastAutoClosedSeconds = max(
                    0,
                    Int(seen.timeIntervalSince(max(closedSessionStart, TeamWeeklyGoal.koreanDayStart(for: clock()))))
                )
                lastAutoClosedAt = clock()
                // performResumeRecentlyClosedSession 이 이 마감을 실제로 감당하는지는 코드로 확인했다:
                // reopenSession 은 id 필터 PATCH 로 ended_at/duration 을 null 로 되돌리고 상태행을
                // working 으로 세우므로, 누가 닫았든(클라 stopWork/서버 스캐빈저) 닫힌 행의 모양이 같아
                // 동일하게 동작한다. 문구는 refreshTeamStatus 의 정규화 가드가 이 주기 동안 지켜 준다.
                syncMessage = Self.remoteAbandonedCloseNotice
                // 셋째 판: 아래 줄 알림 대신 시간 말풍선이 다음 근무 시작까지 까닭을 말한다(마지막 신호 시각).
                lastWorkEndNote = WorkEndNote(cause: .abandoned, endedAt: seen)
            } else if let seen = ownMember.lastSeenAt ?? ownMember.updatedAt,
                      clock().timeIntervalSince(seen) <= Self.abandonedSessionThresholdSeconds {
                // [0.3.51 — 폰도 근무를 끝낸다] 신호가 신선한 강하 = **다른 기기에서 사람이 끝냈다**(폰 [근무 종료]는 서버가
                // last_seen_at 을 지금으로 찍는다 — 20261014130000 결정 ④). 흡수 세션이든 이 맥이 연 세션이든 같다.
                //   · 짧게 알린다(예전엔 침묵 — 폰에서 끝낸 근무가 맥에서 말없이 사라졌다).
                //   · **재개 대상으로 등록하지 않는다**(위 abandoned 갈래와 다르다) — 사용자가 끈 근무를 30분 창이 되살리면 안 된다.
                //   · 자동 시작을 억제한다(수동 [근무 종료]와 같은 장치) — 맥 앞에서 계속 타이핑하는 사람에게 5분 뒤 새 근무를
                //     열어 버리면 방금 폰에서 누른 종료가 무의미해진다. 억제는 1시간 부재로 풀린다(스케줄러 onAbsenceGap) —
                //     폰 근무가 자리비움으로 끝난 경우(맥 입력도 2시간 30분 넘게 없었다)는 돌아오는 순간 공백이 이미 1시간을 넘는다.
                syncMessage = Self.remoteEndedElsewhereNotice
                lastWorkEndNote = WorkEndNote(cause: .elsewhere, endedAt: seen)
                suppressAutoStart(now: clock())
            }
            startedAt = nil
            // 흡수 세션이든 이 맥이 연 세션이든 서버에서 이미 닫혔다 — 표식과 잔존 세션ID를 **함께** 끊는다.
            // 예전엔 currentSessionID 를 남겨, 이미 닫힌 id 가 뒤이은 경로로 서버에 되돌아갔다:
            // (1) 다음 폴링이 (.working, nil) 로 재흡수할 때 activeSessionID 가 비어 온 찢어진 읽기면
            //     이 낡은 id 가 살아남아(?? currentSessionID) 하트비트의 active_session_id 로 올라간다.
            // (2) autoCloseAbandonedOwnSessionIfNeeded 의 fallbackSessionID 사슬(member.activeSessionID
            //     ?? currentSessionID)이 닫힌 id 를 집어 폴백 POST 를 만드는데, 그 POST 는
            //     on_conflict=id + ignore-duplicates 라 서버가 **조용히 버린다** — 마감 기록이 통째로 유실된다.
            // 상태표 쪽 좀비는 트리거(20260717040000)가 강등해 주지만 work_sessions 쓰기는 걸러 주지 않는다.
            currentSessionID = nil
            // 영속된 소유 ID 도 여기서 끊는다 — 서버가 닫았다는 것은 이 맥이 되찾을 세션이 더는 없다는 뜻이다.
            // 남기면 다음 실행이 이미 닫힌 ID 를 '내 세션'으로 되찾으려 들어 죽은 세션에 하트비트를 쏜다.
            releaseSessionOwnership()
            longSessionAnchor = nil
            clearLongSessionPrompt()
            snapshot = WorkStatusSnapshot(status: .offWork, elapsedSeconds: accumulatedSeconds)
            stopTimerIfIdle()
        default:
            // (.working, .some) + 세션ID 만 비어 있는 조합이 실재한다: 토큰 만료 강제 로그아웃이 currentSessionID 만
            // 지우고 진행 중 근무(startedAt)와 큐는 일부러 남기기 때문이다(clearPersistedSession 주석). 같은 계정으로
            // 다시 로그인하면 근무는 그대로 흐르는데 세션ID 가 없어 sendHeartbeatIfWorking 이 매 폴링마다 조용히
            // 반환하고(생존신호 영구 정지), 90초 뒤 팀원 화면에 '자리비움', 10분 뒤에는 내 앱의 스캐빈저가
            // close_abandoned_work_sessions 로 내 세션을 로그아웃 시각으로 마감해 그 뒤 근무가 통째로 유실됐다.
            // 서버가 여전히 '근무중'으로 들고 있는 그 행의 세션ID 로 되살린다.
            //
            // 세션ID 가 **다른 값으로 남아 있는** 경우는 이제 재흡수한다(계약 변경). 부분 유니크 인덱스
            // (work_sessions_one_open_per_user, where ended_at is null)상 사용자당 열린 세션은 하나뿐이라,
            // 서버가 다른 id 를 들고 있다는 것은 내가 든 id 가 **이미 닫혔다**는 뜻이다. 이 재흡수가 없으면
            // 흡수 세션의 자동 마감을 막은 뒤로 흡수 맥이 어제 시작시각을 든 채 오늘 세션을 미러링해
            // 타이머가 20시간이 된다(= 자동 마감 차단이 더 나쁜 버그가 되는 지점이라 반드시 한 커밋).
            //
            // 비교는 **반드시 정규화 경유**다. 서버가 돌려주는 값은 Postgres uuid 라 소문자이고 앱이 만든
            // 값은 대문자였다 — 원시 != 로 비교하던 시절 이 조건은 **항상 참**이었고, 그래서 근무 시작 후
            // 첫 폴링(≈30초)마다 내가 방금 연 세션이 '서버가 다른 id 를 들고 있다'로 오독돼 흡수로 뒤집혔다.
            // 흡수가 되면 하트비트가 멈추고, 그 창에서 뚜껑을 5분 넘게 닫거나 앱을 끄면 마감이 나가지 못해
            // 스캐빈저가 시작 시각으로 마감한다(= 그 근무가 0초로 기록된다).
            let localSessionID = Self.canonicalSessionID(currentSessionID)
            // **열린 행의 id 다.** 위 문단의 추론("서버가 다른 id 를 들고 있다 = 내 id 는 이미 닫혔다")은
            // 부분 유니크에서 나오는데, 그 전제는 비교 대상이 **실재하는 열린 행**일 때만 성립한다.
            // 공유 셀을 쓰면 유령 id 하나로 그 추론이 통째로 거짓이 된다 — 멀쩡히 살아 있는 내 세션이
            // '이미 닫혔다'로 오독돼 흡수로 뒤집힌다(2026-10-09 사고에서 셀이 바로 그 상태였다).
            if ownMember.status == .working,
               let serverSessionID = ownMember.openSession?.id,
               serverSessionID != localSessionID {
                if localSessionID == nil, startedAt != nil {
                    // 강제 로그아웃 → 재로그인 복구. 진행 중 근무는 이 맥의 것 그대로이므로 표식은 건드리지 않는다.
                    // 영속된 소유 ID 도 손대지 않는다: clearPersistedSession 이 그 키를 일부러 남기므로
                    // 이 세션이 내 것이었다면 값은 이미 살아 있고, 흡수 세션이었다면 여기서 소유를 주장하는 순간
                    // 살아 있는 다른 맥의 근무를 가로챈다.
                    currentSessionID = serverSessionID
                    // 도장 규칙 (b): 이 값은 **열린 행에서 직접 온 것**이라 실재가 증명돼 있다.
                    // 같은 줄에서 찍지 않으면 복구 직후의 하트비트가 게이트에 막혀 영영 안 나간다.
                    confirmedServerSessionID = serverSessionID
                } else if ownMember.currentSessionStartedAt != nil {
                    // 열린 세션 행이 실제로 함께 온 경우에만 재흡수한다. work_statuses 와 work_sessions 는
                    // 병렬 GET 이라(SupabaseWorkService.swift:88) 찢어진 읽기에서 상태표만 먼저 도착하면
                    // currentSessionStartedAt 이 nil 이 되고, 그대로 흡수하면 시작시각이 now 로 리셋돼
                    // 진행 중이던 근무 시간이 0초로 증발한다.
                    adoptRemoteSession(ownMember)
                }
            }
            snapshot.pendingSync = false
        }
        // 오판 자가정정(릴리스 규칙). 백스톱은 '주장하는' 방향뿐이라 한 번 틀리면 되돌릴 길이 없었다 —
        // 이 대칭 규칙이 그 고착을 푼다. 백스톱 관측보다 **앞서** 돌아야, 방금 흡수로 되돌아간 상태의
        // 첫 관측이 같은 폴링에서 곧바로 seed 되어 '전진 없음' 시계가 그 시점부터 다시 시작한다.
        releaseOwnershipIfAnotherDeviceClaims(ownMember)
        // 흡수 상태의 생존성 백스톱. 분기와 무관하게 **매 폴링** 돌아야 한다 — 정상 흡수 상태는 위 switch 의
        // default 로 빠져 아무 것도 하지 않으므로, 여기서 보지 않으면 '전진 여부'를 관측할 지점이 아예 없다.
        updateAdoptedPresenceTracking(ownMember)
        // 세 분기 모두 snapshot/accumulated 를 건드리므로 라벨 문자열을 한곳에서 재계산한다(== 가드는 내부에서).
        refreshMenuBarTitle()
    }

    /// 서버가 들고 있는 내 열린 세션을 로컬 상태로 되살린다(앱 재시작 복구 / 다른 맥이 시작한 근무 미러링).
    /// 되살리는 모양은 같지만 **소유권 판정은 세션 ID 로 갈린다**:
    /// - 서버의 activeSessionID == 이 맥이 영속해 둔 소유 ID → 내가 **이전 실행에서 연 내 세션**이다.
    ///   표식을 내려 하트비트를 즉시 재개한다. 이 갈래가 없던 시절엔 근무 중 재시작이 반드시 흡수로 판정돼
    ///   생존신호가 영구 정지했고, 90초 뒤 팀원 화면은 '연결 끊김', 10분 뒤 내 앱 자신의 스캐빈저가
    ///   내 살아 있는 세션을 마감했다(사유 문구도 되돌리기도 없이).
    /// - 다르거나 알 수 없으면 → 다른 맥이 연 세션이다. adoptedRemoteSession 표식을 세워 이 맥의 자동 마감
    ///   경로와 하트비트를 그 세션에서 통째로 물러나게 한다(사용자가 직접 누른 종료는 그대로 허용).
    ///
    /// 대입은 전부 != 가드를 건다. 이 함수는 재흡수 경로에서 30초 폴링마다 재진입할 수 있는데,
    /// @Observable 은 같은 값 대입도 관찰자를 발화시켜 팝오버 서브트리 전체가 매 폴링 무효화된다.
    /// (호출자인 applyRemoteOwnStatus 가 끝에서 refreshMenuBarTitle 을 부르므로 여기선 생략한다.)
    private func adoptRemoteSession(_ ownMember: TeamMemberStatus) {
        // 서버의 근무(다른 기기 · 재시작 복귀)를 받아 오는 순간 이어 가기 대상은 **둘 다** 끝이다 — 그 뒤의 [근무 시작]이
        // 받아 온 근무 이전의 세션을 되살리지 않게. 5분 대상(0.3.89)과 함께 자동 마감 재개 대상(30분 — 0.4.9 [근무 시작] · 넛지)도
        // 지운다: 받아 온 세션이 있다는 것은 그 자동 마감 세션이 더는 내 마지막 세션이 아니라는 뜻이다. 남기면 폰 근무를 받아 왔다가
        // 폰에서 끝난 뒤 맥 [근무 시작]이 로컬에서 그 옛 세션을 '이어 간' 모양(옛 시작 시각 · 오늘 몫 빼기)으로 섰다가 드레인 뒤에야
        // 새 근무로 바뀐다(오프라인이면 다시 붙을 때까지 — 리뷰 12-18 지적 2). clearRecentAutoCloseResume 가 5분 대상도 지운다.
        clearRecentAutoCloseResume()
        // 표시 시계는 맞춰 두되 계산은 주입 시계로 한다 — 팝오버 시계는 닫힌 동안 얼어 있다(M1).
        let now = clock()
        let restoredStart = ownMember.currentSessionStartedAt ?? now
        stampDisplayClocks(now)
        if startedAt != restoredStart { startedAt = restoredStart }
        // 열린 **행**의 id 다. 비어 온 찢어진 읽기에서는 내가 들고 있던 id 를 유지한다(nil 로 덮으면 하트비트가
        // 끊긴다). 행의 id 는 이미 소문자라(OpenSessionFact 규약) 여기서 정규화가 한 번 더 필요하지 않다 —
        // 아래 1차 판정(isOwnedByThisMac)과 currentSessionID 대입이 모두 같은 축을 본다.
        // 셀(activeSessionID)을 쓰면 흡수가 **존재하지 않는 세션을 흡수**하고, 그 id 로 하트비트가 나간다.
        let resolvedID = ownMember.openSession?.id ?? currentSessionID
        if currentSessionID != resolvedID { currentSessionID = resolvedID }
        // 도장 규칙 (b): **서버 읽기의 열린 행 id 가 그 값이었다.** 흡수한 세션은 정의상 서버에 실재하므로
        // 여기가 가장 흔한 도장 자리다(재시작 복귀도 이 경로로 온다 — startedAt 이 영속되지 않기 때문).
        // 찢어진 읽기(openSession == nil)에서는 찍지 않는다: 그때 resolvedID 는 내가 들고 있던 값이고,
        // 그 값이 실재한다는 증거는 아무 데도 없다.
        if let open = ownMember.openSession, open.id == resolvedID {
            confirmedServerSessionID = open.id
        }
        // 12시간 카운터도 서버 시작시각 기준으로 되맞춘다 — 옛 앵커를 남기면 흡수 직후 확인 배너가 즉시 터진다.
        if longSessionAnchor != restoredStart { longSessionAnchor = restoredStart }
        clearLongSessionPrompt()
        // 직전 로컬 세션이 남긴 잠자기 스탬프를 끊는다. 남겨 두면 깨어날 때 남의 세션을 옛 잠자기 시각으로 마감한다.
        sleepBeganAt = nil
        // 1차 판정(결정적). start() 가 클라에서 만든 세션 ID 를 영속해 두므로, 서버가 든 ID 와 같으면
        // 그건 '재시작한 나'이지 '남의 맥'이 아니다 — 이 한 줄이 재시작 자살 연쇄를 끊는다.
        if isOwnedByThisMac(resolvedID) {
            // 강도는 **영속된 값을 그대로 물려받는다**(strong 으로 승격시키지 않는다). 이 갈래는 "영속해 둔
            // 소유 ID 와 서버 세션이 같다"만 말하는데, 그 ID 는 start() 가 남긴 것일 수도 있고 백스톱이
            // 추측으로 남긴 것일 수도 있다. 여기서 strong 으로 올리면 추측이 **재시작 한 번으로 사실이 되어**
            // (weak→persist→restart→strong) 진짜 소유자가 이 맥 앞에서 물러난다 — 없애려던 사고를
            // 세탁 경로로 되살리는 셈이다.
            claimSessionOwnership(resolvedID, strength: ownedSessionClaimStrength)
        } else {
            adoptedRemoteSession = true
            // 생존신호 관측은 이 세션에 대해 처음부터 다시 시작해야 한다(직전 세션의 신호를 근거로 쓰면
            // 첫 폴링에 곧장 소유권을 주장해 살아 있는 남의 근무를 가로챈다). 초기화는 호출자 뒤에 도는
            // updateAdoptedPresenceTracking 이 세션 ID 불일치를 보고 수행한다.
        }
        snapshot = WorkStatusSnapshot(
            status: .working,
            elapsedSeconds: max(0, Int(now.timeIntervalSince(restoredStart)))
        )
        startTimer()
    }

    /// 생존성 백스톱(2차). 영속된 소유 ID 가 없는 실행에서도 내 세션을 되찾게 하는 유일한 구조대다.
    /// **가장 중요한 케이스는 v0.2.14 → v0.2.15 업그레이드 재시작**이다 — 그 순간 근무 중인 사람은 전원이
    /// 소유 ID 없이 재시작하므로, 1차 판정만으로는 한 명도 빠짐없이 '내 앱이 내 세션을 죽이는' 연쇄를 탄다.
    ///
    /// 판정은 신선도가 아니라 **전진 여부**다. 살아 있는 소유 인스턴스가 있으면 30초마다 하트비트로
    /// last_seen_at 이 전진하므로 절대 주장하지 않는다(= 원래 D2 성질 보존). 신선도만 보면 빠른 재시작
    /// (신호가 아직 신선)과 살아 있는 남의 근무를 가를 수 없어 반드시 전진을 본다.
    ///
    /// 주장하려면 **세 조건이 모두** 성립해야 한다(하나라도 빠지면 살아 있는 맥의 근무를 가로챈다):
    ///  1. 연속 '전진 없음'을 adoptedReclaimMinObservations 회 이상 관측했다,
    ///  2. **내 시계로 잰** 정체 지속이 adoptedReclaimStaleSeconds(7분) 이상이다,
    ///  3. 신호의 나이(now - lastSeenAt)도 같은 임계를 넘었다.
    /// 2 와 3 을 함께 요구하는 이유는 last_seen_at 을 **상대가 자기 시계로 쓰기** 때문이다
    /// (SupabaseWorkService.upsertStatus — DB 기본값/트리거가 덮어 주지 않는다). 나이만 보면 두 맥의 시계가
    /// 어긋난 만큼 처음부터 임계를 넘긴 것처럼 보여, 하트비트가 딱 한 번 밀리는 순간 곧바로 주장이 성립했다.
    /// 반대로 내 시계로 잰 정체만 보면 상대가 값을 아주 느리게라도 갱신하는 병리 상황을 못 거른다.
    ///
    /// 임계가 90초가 아니라 7분인 이유는 adoptedReclaimStaleSeconds 주석을 보라 — 이 앱 자신의 계약상
    /// 6분까지의 무신호는 정상 근무다(잠자기 5분 유예). 노출 상한은 임계 + 관측 1주기 ≈ 7.5분이라
    /// 10분 스캐빈저보다 여전히 앞선다.
    func updateAdoptedPresenceTracking(_ ownMember: TeamMemberStatus, now: Date = Date()) {
        guard adoptedRemoteSession, startedAt != nil else {
            resetAdoptedPresenceTracking()
            return
        }
        let seen = ownMember.lastSeenAt ?? ownMember.updatedAt
        let sessionID = Self.canonicalSessionID(currentSessionID)
        // 첫 관측(또는 세션이 바뀐 직후)은 비교 대상이 없다 — 값만 적어 두고 다음 폴링을 기다린다.
        // 여기서 나이만 보고 주장하면, 네트워크가 잠깐 끊겨 신호가 밀린 살아 있는 맥의 근무를 가로챈다.
        guard adoptedLastSeenSessionID == sessionID, let previous = adoptedLastSeenAt else {
            adoptedLastSeenSessionID = sessionID
            adoptedLastSeenAt = seen
            adoptedStallBeganAt = nil
            adoptedStallObservations = 0
            return
        }
        if let seen, seen > previous {
            // 전진했다 = 다른 인스턴스가 살아서 하트비트를 보내고 있다. 흡수 상태를 그대로 유지하고
            // 정체 장부를 **완전히 되돌린다** — 누적으로 세면 '가끔 한 번 밀리는' 정상 맥도 결국 임계에 닿는다.
            adoptedLastSeenAt = seen
            adoptedStallBeganAt = nil
            adoptedStallObservations = 0
            return
        }
        // 신호 미상(seen == nil)은 presence 규칙과 같이 '살아 있음'으로 본다 — 모를 때 뺏지 않는다.
        // 정체 장부도 건드리지 않는다(서버가 값을 잠깐 빼먹은 것으로 주장이 성립해선 안 된다).
        guard let seen else { return }
        // 전진 없음. 정체의 시작을 **내 시계로** 찍고 관측 횟수를 센다.
        if adoptedStallBeganAt == nil { adoptedStallBeganAt = now }
        adoptedStallObservations += 1
        guard adoptedStallObservations >= Self.adoptedReclaimMinObservations,
              let stallBeganAt = adoptedStallBeganAt,
              now.timeIntervalSince(stallBeganAt) >= Self.adoptedReclaimStaleSeconds,
              now.timeIntervalSince(seen) > Self.adoptedReclaimStaleSeconds
        else {
            return
        }
        // 전진 없음이 여러 폴링에 걸쳐 7분 넘게 확인됐다 — 하지만 **남의 기기가 이 세션을 주장한 기록이
        // 있으면 되찾지 않는다**(강약 불문). 그 행은 "이 세션을 연/돌보던 맥이 따로 있다"는 물증이다:
        // 그 맥이 죽었다면 옳은 결말은 스캐빈저가 마지막 신호 시각으로 마감하는 것이지(+10분, ended_at 정확),
        // 내가 이어받아 하트비트로 되살리는 것이 아니다 — 이어받는 순간 last_seen 이 계속 신선해져 스캐빈저가
        // 영영 발화하지 못하고, 뚜껑 닫고 퇴근한 사람의 타이머가 밤새 흐른다(사용자 불만 "원하지 않는데
        // 계속 동작"의 원인). 그 맥이 살아 있다면 신호가 다시 전진해 어차피 여기 오지 않는다.
        // 내 기기 행이거나 행이 아예 없으면(구버전 맥/표 없는 서버 = 판정 불가) 원래대로 이어받는다 —
        // 업그레이드 재시작·소유 ID 유실 실행의 자기 구조는 그대로 살아 있어야 한다.
        let foreignDeviceClaimsThisSession = ownMember.deviceClaims.contains { claim in
            !claim.deviceID.isEmpty
                && claim.deviceID != deviceID
                && Self.canonicalSessionID(claim.sessionID) == sessionID
        }
        guard !foreignDeviceClaimsThisSession else { return }
        // 이 세션을 돌보는 인스턴스가 아무 데도 없다는 뜻이므로 내가 이어받는다 — 안 그러면 아무도 닫지
        // 못한 채 방치되고 타이머만 계속 흐른다.
        // **약한 소유**: 이건 관측에 근거한 추측이지 사실이 아니다. 상대의 네트워크가 7분 끊겼을 뿐일 수도
        // 있고, 그때 진짜 소유 맥이 돌아오면 **내가** 물러나야 한다. 이 한 줄이 그 판정을 결정적으로 만든다
        // (예전엔 사전식 device_id 비교라 정확히 절반의 배치에서 진짜 소유자가 대신 물러났다).
        claimSessionOwnership(currentSessionID, strength: .weak)
    }

    /// 오판 자가정정(릴리스 규칙). 백스톱/1차 판정은 소유권을 **세우는** 방향뿐이라, 한 번 잘못 주장하면
    /// 남의 세션 ID 가 이 맥의 소유 ID 로 영속되어 재시작해도 그대로 '내 세션'으로 확정됐다(영구 고착).
    /// 그 상태를 두면 두 맥이 같은 세션에 생존신호를 쏘아 스캐빈저가 영영 발화하지 못하고, 한쪽의 잠자기가
    /// 다른 쪽의 **살아 있는** 근무를 자기가 뚜껑 닫은 시각으로 마감한다(그 뒤 근무 전량 유실).
    ///
    /// **왜 시각 비교가 아니라 기기 신원인가**(이 함수의 전부다): 폴링 루프는 하트비트를 먼저 쓰고 그 다음
    /// 읽는다(WorkTimerStore.startStatusRefreshLoop). 그래서 work_statuses 에서 읽히는 last_seen_at 은 언제나
    /// 1초 전 내가 쓴 내 값이고(계량 실증 seen−mine = [-0.89, -0.89, -0.90]), 상대가 그 사이 쓴 값은 내 다음
    /// 쓰기에 덮여 내 눈에 띄지 않는다. 즉 **시각만으로는 다른 인스턴스의 존재를 원리적으로 관측할 수 없다** —
    /// 옛 규칙(서버 신호가 내 하트비트보다 60초 앞서면 반납)은 상대 시계가 내 앞에 있을 때만 발화했으니,
    /// 시계가 맞을수록 죽는 규칙이었다. 그 자리를 기기별 행(work_status_devices)이 대신한다: 내 upsert 는
    /// 남의 행을 건드릴 수 없으므로 증거가 지워지지 않는다.
    ///
    /// 반납하려면 **네 조건이 모두** 성립해야 한다(하나라도 빠지면 멀쩡한 내 근무를 스스로 놓는다):
    ///  1. 그 행이 **남의 기기**다(내 기기 행은 내가 쓴 것이라 정보량이 0 이다),
    ///  2. 그 행이 **내 세션 ID** 를 들고 있다 — 없으면 정상적인 맥 간 인수인계(A 가 끝내고 B 가 새 세션 시작)에서
    ///     B 가 방금 연 자기 세션을 남의 것으로 오인해 즉시 반납한다,
    ///  3. 그 행의 last_seen_at 이 **직전 폴링 대비 전진**했다 — 첫 관측은 증거가 아니다(그 행은 몇 시간 전
    ///     죽은 맥이 남긴 화석일 수 있다). 그래서 감지에 2폴링(≈60초)이 걸리지만, 사고(뚜껑 6분)까지는 넉넉하다,
    ///  4. **내가 물러날 쪽이다**(yieldsToClaim — 주장 강도 우선, 동급일 때만 사전식). 아래 함수 주석 참조.
    ///
    /// **일방향 원칙**: 신선하게 전진하는 남의 주장은 반납의 증거다. 그 **부재는 아무것도 증명하지 않는다** —
    /// 기기 행이 없다고 "내가 유일 소유자"라고 단정하지 않는다(소유 주장은 여전히 1차 판정 + 백스톱 7분만 한다).
    /// 이 한 줄이 혼합 함대(이 표를 모르는 v0.2.10~v0.2.16 맥)의 침묵을 '다른 맥 없음'으로 승격시키지 않는다.
    func releaseOwnershipIfAnotherDeviceClaims(_ ownMember: TeamMemberStatus) {
        guard !adoptedRemoteSession, startedAt != nil, ownMember.status == .working else { return }
        guard let sessionID = Self.canonicalSessionID(currentSessionID) else { return }
        // 서버가 다른 세션을 들고 있는 경우는 이 규칙의 대상이 아니다(재흡수 분기가 이미 처리한다).
        // 비교 대상은 열린 **행**이다 — 셀이 유령이면 이 게이트가 항상 닫혀 반납 규칙 전체가 죽는다.
        guard ownMember.openSession?.id == sessionID else { return }
        // 세션이 바뀌었으면 장부를 처음부터 — 이전 세션에서 본 남의 신호를 새 세션의 '전진' 근거로 쓰면
        // 방금 내가 연 세션을 첫 폴링에 그대로 반납한다.
        if foreignDeviceTrackingSessionID != sessionID {
            foreignDeviceTrackingSessionID = sessionID
            foreignDeviceLastSeenAt = [:]
        }

        var shouldRelease = false
        for claim in ownMember.deviceClaims {
            guard !claim.deviceID.isEmpty, claim.deviceID != deviceID else { continue }
            // 서버가 uuid 를 소문자로 돌려주므로 세션 비교는 반드시 정규화 경유다(원시 비교였다면 이 조건이
            // 항상 거짓이 되어 규칙이 통째로 죽는다 — canonicalSessionID 주석의 그 함정 그대로다).
            guard Self.canonicalSessionID(claim.sessionID) == sessionID else { continue }
            guard let seen = claim.lastSeenAt else { continue }
            let previous = foreignDeviceLastSeenAt[claim.deviceID]
            foreignDeviceLastSeenAt[claim.deviceID] = seen
            // 첫 관측은 값만 적어 두고 판정하지 않는다(전진을 봐야 '지금 살아 있다'가 성립한다).
            guard let previous, seen > previous else { continue }
            // 여기까지 왔다 = "살아 있는 **남의 맥**이 **내 세션**에 지금 신호를 보내고 있다"는 사실이 섰다.
            // 남은 질문은 하나뿐이다 — 둘 중 누가 물러나는가.
            guard yieldsToClaim(claim) else { continue }
            shouldRelease = true
        }
        guard shouldRelease else { return }

        // 소유권 반납. releaseSessionOwnership() 을 쓰지 않는 이유는 그 함수가 표식을 **내려서**
        // '내가 연 세션'으로 만들기 때문이다 — 여기서 필요한 것은 정확히 그 반대(흡수 상태로 복귀)다.
        adoptedRemoteSession = true
        setOwnedWorkSessionID(nil)
        // 관측 장부를 비워 백스톱이 이 세션을 처음부터 다시 지켜보게 한다. 상대가 정말 살아 있으면 값이
        // 계속 전진해 영영 주장하지 않고, 상대가 사라지면 7분 뒤 정상적으로 되찾는다.
        resetAdoptedPresenceTracking()
        resetForeignDeviceTracking()
    }

    /// 살아 있는 남의 주장 앞에서 **내가** 물러나야 하는가. 반납 규칙의 마지막 한 줄이자, 이 라운드가 바꾼 것.
    ///
    /// **예전(사전식 단독)**: `claim.deviceID < deviceID`. 이 비교는 "누가 진짜 세션을 열었는가"를 전혀 보지
    /// 않는다. deviceID 는 랜덤 UUID 라 두 배치가 정확히 50:50 이고, 절반에서는 **진짜 소유자가 물러났다** —
    /// 그 뒤 오판한 맥이 뚜껑을 6분 닫으면 살아 있는 세션이 마감되고, 진짜 소유자의 수동 [근무 종료]는
    /// `ended_at=is.null` 필터가 0행이라 PATCH 도 못 하고 폴백 POST 도 ignore-duplicates 로 서버가 버려서
    /// **마감 기록이 0건**이 된다(= v0.2.16 사고가 바이트 그대로 재현). 동전 던지기가 유일한 결정자였다.
    ///
    /// **지금**: 앱 안에 이미 결정적 구분자가 있다. 소유는 두 출처로만 생긴다 —
    /// start()/되돌리기 재개가 세운 **강한 소유**(이 맥이 실제로 열었다)와 백스톱이 세운 **약한 소유**(추측).
    /// `work_sessions_one_open_per_user` 부분 유니크상 열린 세션은 사용자당 하나뿐이라 **강한 소유자는 최대
    /// 한 명**이다. 그러므로 규칙은 자명하다: **약한 쪽이 언제나 강한 쪽에게 물러난다.** 배치(사전식 순서)와
    /// 무관하게 항상 진짜 소유자가 남는다.
    ///
    /// 둘 다 약할 때만 사전식으로 대칭을 깬다. 이 폴백이 없으면 양쪽이 서로를 보고 동시에 반납해 아무도
    /// 하트비트를 안 보내고, 7분 뒤 양쪽이 동시에 재주장하는 7.5분 주기 발진이 생긴다(그 사이 두 맥 다
    /// 흡수 상태라 자기 잠자기·종료 마감조차 걸지 못한다). 진 쪽은 흡수 = 미러링이라 화면 표시는 정상이다.
    ///
    /// 둘 다 강한 경우(위 유니크 인덱스상 성립할 수 없다 — 서버가 두 번째 start 를 23505 로 거절한다)에도
    /// 사전식으로 떨어뜨린다: 불가능하다고 믿는 상태에서 **아무도 물러나지 않는 것**이 가장 나쁘기 때문이다.
    private func yieldsToClaim(_ claim: StatusDeviceClaim) -> Bool {
        // 강/약이 갈리면 강한 쪽이 이긴다(= 약한 쪽인 내가 물러난다).
        if claim.openedSession != ownsCurrentSessionStrongly {
            return claim.openedSession
        }
        // 동급이면 결정적·대칭인 사전식으로 정확히 한쪽만 물러나게 한다.
        return claim.deviceID < deviceID
    }
}

struct TokenBoardFetchInFlight {
    let month: String
    let generation: Int
    let id: UUID
    let task: Task<[TokenBoardRow], Error>
    /// 순위 범위(그룹 개편 — "group|팀" · "global|"). legacy 는 빈 글자 — 지금과 같은 열쇠다.
    var scopeKey: String = ""
}
