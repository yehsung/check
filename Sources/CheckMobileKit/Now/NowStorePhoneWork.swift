import CheckCore
import CheckMobileShared
import Foundation

// 지금 탭의 근무 시작 · 종료 · 생존 신호(0.3.51 / iOS 1.0.7 — 서버 20261014130000_phone_work.sql).
//
// 사장님 결정(2026-10-14): 지금 탭 맨 위 버튼으로 폰이 근무를 시작·종료한다(위젯 버튼 없음). 폰을 잠가도 근무는 이어지고,
// 마지막 앱 활동(+ 그 근무를 미러링하는 맥의 입력)에서 2시간 30분이 지나면 확인 알림 한 번 → 10분 유예 → 안 열면 마지막
// 신호 시각으로 서버가 끝낸다. **판정은 전부 서버가 한다** — 폰은 버튼 둘과 '앱을 열었다'는 신호 하나만 보낸다.
//
// 규칙
// - 본문에 시각을 싣지 않는다(서버 now()). 실패하면 큐에 넣지 않고 안내만 한다 — 클라 시각으로 재시도하면 근무 시간 위조(P0)가 열린다.
// - 함수가 없는 서버(404 PGRST202)는 이 세대 동안 `phoneWorkAvailable = false` — 버튼을 숨긴다(앱이 db push 보다 먼저 나간 창).
// - 세대 가드: 왕복 중 로그아웃·계정 전환이 있었으면 응답을 버린다(다른 스토어와 같은 규칙).
// - 시작·종료 뒤에는 팀 상태를 다시 읽고(카드 · 위젯 스냅샷) 위젯 타임라인을 바로 새로고침한다.
// - 〔1.0.25 · 대표 12-11 #82D48453〕 누르는 즉시 카드 · 단추가 바뀐다(`NowPendingWork`) — 서버가 실패 · 거절하면 되돌리고 안내 한 줄.
//   서버가 받았으면 고른 그룹 현황을 **새로** 읽는다(`groupBoardNeedsFetch`). 1.0.20 ~ 1.0.24 는 그룹 연결이 누르기 전에 꽂아 둔 현황을
//   다시 써서, 안내만 '근무를 시작했어요'이고 카드는 '근무 안 함' · 단추는 [근무 시작]에 머물렀다(앱을 다시 열어야 바뀜).
//   이 기록은 화면만의 것이다 — 서버에 시각을 싣지 않는 규칙(위)은 그대로다.
extension NowStore {
    /// 앱이 active 가 될 때 생존 신호 최소 간격. 앱 전환이 잦아도 1분에 한 번이면 2시간 30분 판정에 충분하다.
    package nonisolated static let phoneTouchOnActiveSeconds: Double = 60
    /// 앱을 켜 둔 채(active 유지) 보내는 생존 신호 간격.
    package nonisolated static let phoneTouchWhileActiveSeconds: Double = 300

    // MARK: - 화면 값

    /// 버튼 줄을 그릴지(소속이 있고 팀 상태를 받았고 서버에 함수가 있다). 소속이 없으면 꺼진 버튼 + 이유를 따로 그린다.
    package var showsWorkControl: Bool {
        // 〔1.0.20〕 group 모드 개인은 소속 없이도 버튼이 선다 — 내 근무를 받은 뒤에(`my_work_state`).
        if isPersonalInGroupMode { return phoneWorkAvailable && personalWorkFetchedAt != nil }
        return phoneWorkAvailable && !hasNoTeam && !isSettlingTeam && membership != nil && hasLoadedTeam
    }

    /// 무소속이라 버튼이 꺼진 자리를 그릴지(서버에 함수가 있을 때만 — 없으면 아예 안 보인다).
    package var showsDisabledWorkControlForNoTeam: Bool {
        phoneWorkAvailable && hasNoTeam && !isPersonalInGroupMode
    }

    /// 지금 근무 중인가(내 팀 상태 행 기준 — 카드와 같은 값). 〔1.0.25〕 방금 누른 근무가 있으면 그쪽(카드 `myCard` 와 같은 규칙).
    package var isMyWorkOpen: Bool {
        if let pendingWork { return pendingWork.working }
        if isPersonalInGroupMode { return personalWork?.isWorking == true }
        return myStatus?.status == .working
    }

    /// 내 열린 근무의 출처. 폰 RPC 가 알려 준 세션이 팀 상태의 열린 행과 같을 때만 믿는다(다르면 그 사이 바뀌었다 — 모른다).
    /// 서버에 폰 근무 함수가 없으면 모든 근무는 맥이 연 것이다(옛 서버에는 폰 쓰기 경로가 없다).
    package func workOrigin(of me: TeamMemberStatus) -> NowWorkOrigin {
        guard me.status == .working else { return .unknown }
        guard phoneWorkAvailable else { return .mac }
        guard let phoneSession,
              let open = (me.openSession?.id ?? me.activeSessionID)?.lowercased(),
              open == phoneSession.id
        else { return .unknown }
        return phoneSession.origin
    }

    /// 지금 근무의 출처(버튼 아래 안내 · 종료 확인 문구).
    package var myWorkOrigin: NowWorkOrigin {
        if let pendingWork {
            guard pendingWork.working else { return .unknown }
            if !serverSaysWorking { return pendingWork.origin }
        }
        if isPersonalInGroupMode {
            guard let state = personalWork, state.isWorking else { return .unknown }
            return NowWorkOrigin(source: state.openSession?.source)
        }
        guard let me = myStatus else { return .unknown }
        return workOrigin(of: me)
    }

    package func clearWorkNotice() {
        workNotice = nil
    }

    /// 단추 아래 '방금 일어난 일' 자리에 보일 글.
    /// - 〔1.0.27 · 7번〕 글이 선 뒤 근무 상태가 바뀌었거나(맥에서 끝냄 · 다른 기기에서 시작) KST 날이 바뀌었으면 지난 글이다 — 안 보인다.
    /// - 〔1.0.27 · 13번〕 서버가 자동 종료 한 줄을 주면 폰이 짐작한 자리비움 마감 안내는 접는다(같은 일을 두 번 말하지 않게).
    package var visibleWorkNotice: String? {
        guard let entry = workNoticeEntry else { return nil }
        if NowWorkNoticeRules.isStale(entry, workingNow: isMyWorkOpen, now: context.clock.now()) { return nil }
        if entry.isIdleClose, autoEndLine != nil { return nil }
        return entry.text
    }

    /// 지난 안내를 걷는다(새로고침 끝 — 화면은 `visibleWorkNotice` 로 이미 안 그린다 · 상태도 맞춰 둔다).
    func expireWorkNoticeIfStale() {
        guard let entry = workNoticeEntry,
              NowWorkNoticeRules.isStale(entry, workingNow: isMyWorkOpen, now: context.clock.now()) else { return }
        workNoticeEntry = nil
    }

    // MARK: - 시작 · 종료

    /// [근무 시작]. 서버가 세션을 연다(시각 = 서버 now). 이미 열린 근무가 있으면(맥 포함) 새로 열지 않는다.
    package func clockIn() async {
        guard context.session.isSignedIn, !isWorkBusy, phoneWorkAvailable else { return }
        // 〔1.0.20〕 group 모드 개인은 팀 없이 시작한다(서버 `work_phone_start` 가 받는다 — 계약 §5 '팀 없이 시작').
        guard isPersonalInGroupMode || (membership != nil && !hasNoTeam) else {
            workNotice = NowText.workNeedsTeam
            return
        }
        isWorkBusy = true
        workNotice = nil
        beginPendingWork(working: true)
        defer { isWorkBusy = false }
        let generation = context.generation
        let service = context.service
        let response: PhoneWorkResponse
        do {
            response = try await context.withMobileSessionRetry { session in
                try await service.startPhoneWork(accessToken: session.accessToken)
            }
        } catch {
            guard generation == context.generation else { return }
            pendingWork = nil
            workNotice = failureNotice(for: error, fallback: NowText.startFailed)
            return
        }
        guard generation == context.generation else { return }
        applyPhoneWallet(response.wallet)
        switch PhoneWorkOutcome.from(response) {
        case .working(let info, let alreadyWorking):
            if let next = Self.phoneSession(from: info, response: response) {
                phoneSession = next
            }
            lastPhoneTouchAt = context.clock.now()
            if alreadyWorking {
                switch NowWorkOrigin(rawValue: info.origin ?? "") ?? .unknown {
                case .mac: workNotice = NowText.alreadyWorkingOnMac
                case .windows: workNotice = NowText.alreadyWorkingOnPC
                case .phone, .unknown: workNotice = NowText.alreadyWorking
                }
            } else if response.resumed == true {
                // 5분 안에 다시 눌러 서버가 방금 끝낸 근무를 다시 열었다(계약 §8 #3 — 맥 0.3.89 와 같은 한 줄).
                workNotice = NowText.workResumed
            } else {
                workNotice = NowText.workStarted
            }
            confirmPendingWork()
        case .noTeam:
            pendingWork = nil
            workNotice = NowText.workNeedsTeam
        default:
            pendingWork = nil
            workNotice = NowText.startFailed
        }
        await refreshAfterWorkChange()
    }

    /// [근무 종료](확인 뒤). **내 열린 근무**를 서버가 닫는다 — 맥이 연 근무도(사람당 하나). 보던 세션 id 를 실어
    /// 그 사이 바뀐 세션(맥이 닫고 새로 열었다)은 닫지 않는다(mismatch).
    package func clockOut() async {
        guard context.session.isSignedIn, !isWorkBusy, phoneWorkAvailable else { return }
        isWorkBusy = true
        workNotice = nil
        defer { isWorkBusy = false }
        let generation = context.generation
        let service = context.service
        // 〔12-23〕 `personalWork` 는 그룹이 없을 때만 새로 받는다 — 그룹에 든 뒤에도 쓰면 들기 전 근무 번호가 계속 나가 서버가 닫지 않는다.
        let personalID = isPersonalInGroupMode ? personalWork?.openSession?.id : nil
        let sessionID = (myStatus?.openSession?.id ?? myStatus?.activeSessionID ?? personalID ?? phoneSession?.id)?.lowercased()
        beginPendingWork(working: false)
        let response: PhoneWorkResponse
        do {
            response = try await context.withMobileSessionRetry { session in
                try await service.stopPhoneWork(accessToken: session.accessToken, sessionID: sessionID)
            }
        } catch {
            guard generation == context.generation else { return }
            pendingWork = nil
            workNotice = failureNotice(for: error, fallback: NowText.stopFailed)
            return
        }
        guard generation == context.generation else { return }
        applyPhoneWallet(response.wallet)
        switch PhoneWorkOutcome.from(response) {
        case .stopped:
            phoneSession = nil
            workNotice = NowText.workStopped
            confirmPendingWork()
            // 근무가 막 닫혔다 — 이번 주 누적이 확정됐으니 주간 보상을 스로틀 없이 다시 읽는다(나 탭 카드 · 루비 미러).
            context.links.me?.weeklyWorkDidChange()
        case .notWorking:
            phoneSession = nil
            workNotice = NowText.alreadyStopped
            confirmPendingWork()
            context.links.me?.weeklyWorkDidChange()
        case .mismatch:
            // 그 사이 다른 기기가 근무를 바꿨다 — 누른 것은 걷고, 받아 둔 현황도 낡았으니 새로 읽는다.
            // 답에 실린 지금 근무의 번호를 받아 둔다 — 그룹 현황 줄에는 번호가 없어, 두지 않으면 다시 눌러도 같은 답만 온다.
            pendingWork = nil
            if let info = response.session, let current = Self.phoneSession(from: info, response: response) { phoneSession = current }
            groupBoardNeedsFetch = true
            workNotice = NowText.workChanged
        default:
            pendingWork = nil
            workNotice = NowText.stopFailed
        }
        await refreshAfterWorkChange()
    }

    // MARK: - 생존 신호

    /// 앱 활동 신호를 보낸다(스로틀). 도는 중이면 겹쳐 보내지 않는다(`force` 면 끝난 뒤 한 번 더). 함수가 없는 서버면 아무것도 안 한다.
    package func touchPhoneWorkIfNeeded(minimumInterval: Double, force: Bool = false) {
        guard phoneWorkAvailable, context.session.isSignedIn else { return }
        guard phoneTouchTask == nil else {
            if force { phoneTouchRerun = true }
            return
        }
        let now = context.clock.now()
        if let last = lastPhoneTouchAt {
            let age = now.timeIntervalSince(last)
            if age >= 0, age < minimumInterval { return }
        }
        lastPhoneTouchAt = now
        let generation = context.generation
        // 〔1.0.27 · 2번〕 근무 확인 신호는 알림을 누르고 곧바로 앱을 내려도 끝까지 가게 시스템에 짧은 시간을 청한다(iOS).
        let endBackgroundTime = workCheckOwed ? NowBackgroundTask.begin("aing.work-check") : nil
        phoneTouchTask = Task { [weak self] in
            defer { endBackgroundTime?() }
            guard let self else { return }
            await self.performPhoneTouch(generation: generation)
            self.phoneTouchTask = nil
            if self.phoneTouchRerun, generation == self.context.generation {
                self.phoneTouchRerun = false
                self.lastPhoneTouchAt = nil
                self.touchPhoneWorkIfNeeded(minimumInterval: 0)
            }
        }
    }

    /// 근무 확인 알림을 받았다(앱이 앞에 있거나 알림을 눌러 열었다) — 스로틀 없이 바로 신호를 보내고 카드를 새로 읽는다.
    package func didReceiveWorkCheckPush() {
        guard context.session.isSignedIn else { return }
        lastPhoneTouchAt = nil
        // 〔1.0.27 · 13번〕 '근무를 끝냈어요'(data state=ended — 같은 work_check)일 수도 있다 — 자동 종료 한 줄을 새로 읽는다.
        autoEndNeedsFetch = true
        // 〔1.0.27 · 2번〕 이 신호는 꼭 닿아야 한다 — 실패하면 5 · 15 · 30초 뒤, 연결이 돌아올 때, 앱이 다시 앞에 올 때 또 보낸다.
        workCheckOwed = true
        workCheckRetryCount = 0
        workCheckRetryTimer?.cancel()
        workCheckRetryTimer = nil
        touchPhoneWorkIfNeeded(minimumInterval: 0, force: true)
        refresh()
    }

    /// 〔1.0.27 · 기능 조사 12-18 2번 · 대표 #d_xFMCxcpAnMct〕 못 닿은 근무 확인 신호를 지금 다시 보낸다(연결이 돌아옴 · 60초 틱 · 다시 걸어 둔 때).
    /// 빚이 없으면 아무것도 안 한다. 알림 단추 · 시간 민감 알림은 만들지 않는다 — 앱 안 신호만.
    package func resendWorkCheckIfOwed() {
        guard workCheckOwed, context.session.isSignedIn else { return }
        lastPhoneTouchAt = nil
        touchPhoneWorkIfNeeded(minimumInterval: 0, force: true)
    }

    /// 다시 보내기 간격(초) — 안드로이드와 같다. 다 써도 못 닿으면 경고 한 줄을 세우고, 그 뒤로는 연결 · 앞으로 옴 · 60초 틱에서만 보낸다.
    package nonisolated static let workCheckRetrySeconds: [Double] = [5, 15, 30]

    private func scheduleWorkCheckRetry() {
        guard workCheckOwed else { return }
        workCheckRetryTimer?.cancel()
        workCheckRetryTimer = nil
        guard workCheckRetryCount < Self.workCheckRetrySeconds.count else {
            workCheckUndelivered = true
            return
        }
        let delay = Self.workCheckRetrySeconds[workCheckRetryCount]
        workCheckRetryCount += 1
        workCheckRetryTimer = timers.schedule(after: delay) { [weak self] in
            guard let self else { return }
            self.workCheckRetryTimer = nil
            self.resendWorkCheckIfOwed()
        }
    }

    /// 신호가 닿았다(서버가 답했다 — 근무 중이든 이미 끝났든) · 함수가 없다 · 로그아웃 — 빚을 지운다.
    func settleWorkCheck() {
        workCheckOwed = false
        workCheckRetryCount = 0
        workCheckRetryTimer?.cancel()
        workCheckRetryTimer = nil
        if workCheckUndelivered { workCheckUndelivered = false }
    }

    private func performPhoneTouch(generation: Int) async {
        let service = context.service
        phoneTouchCount += 1
        let response: PhoneWorkResponse
        do {
            response = try await context.withMobileSessionRetry { session in
                try await service.touchPhoneWork(accessToken: session.accessToken)
            }
        } catch {
            guard generation == context.generation else { return }
            if MobileDeviceRPC.isMissingFunction(error) {
                phoneWorkAvailable = false
                phoneSession = nil
                settleWorkCheck()
            } else {
                // 닿지 못했다 — 다음 활성화가 바로 다시 보내게 스로틀을 푼다(서버 판정은 마지막으로 닿은 신호 기준).
                lastPhoneTouchAt = nil
                // 〔1.0.27 · 2번〕 근무 확인 신호였다면 다시 걸어 둔다(다 썼으면 경고 한 줄).
                scheduleWorkCheckRetry()
            }
            return
        }
        guard generation == context.generation else { return }
        settleWorkCheck()
        applyPhoneWallet(response.wallet)
        switch PhoneWorkOutcome.from(response) {
        case .working(let info, _):
            guard let next = Self.phoneSession(from: info, response: response) else { return }
            let known = (myStatus?.openSession?.id ?? myStatus?.activeSessionID)?.lowercased()
            phoneSession = next
            // 카드가 모르는 근무다(다른 기기가 방금 열었다) — 다시 읽는다. 〔1.0.25〕 카드가 '근무 안 함'이면 받아 둔 그룹 현황도 낡았다 —
            // 새로 읽는다(그룹 현황 줄에는 세션 id 가 없어 `known` 이 늘 nil 이다 — 카드가 이미 근무 중이면 받아 둔 것을 그대로 쓴다).
            if known != next.id {
                if !isMyWorkOpen { groupBoardNeedsFetch = true }
                refresh()
            }
        case .notWorking(let last):
            let cardSaysWorking = isMyWorkOpen
            phoneSession = nil
            if let last, last.reason == "idle", let id = last.id?.lowercased(), !hasAcknowledgedIdleClose(id) {
                acknowledgeIdleClose(id)
                let ended = last.endedAt.flatMap(Self.parseServerDate).map(NowFormat.clockTime)
                // 서버가 이미 끝낸 근무의 안내다 — '근무 안 함'에 속한 글로 적는다(카드가 아직 근무 중이라 해도 다음 새로고침에 걷히지 않게).
                workNoticeEntry = NowWorkNoticeEntry(text: NowText.idleClosed(at: ended), at: context.clock.now(), working: false, isIdleClose: true)
            }
            if cardSaysWorking {
                groupBoardNeedsFetch = true   // 〔1.0.25〕 받아 둔 그룹 현황은 아직 근무 중이라고 한다 — 새로 읽는다.
                refresh()
            }
        default:
            break
        }
    }

    // MARK: - 내부

    func resetPhoneWork() {
        phoneTouchTask?.cancel()
        phoneTouchTask = nil
        phoneTouchRerun = false
        lastPhoneTouchAt = nil
        phoneWorkAvailable = true
        isWorkBusy = false
        workNotice = nil
        phoneSession = nil
        pendingWork = nil
        groupBoardNeedsFetch = false
        settleWorkCheck()
    }

    // MARK: - 누른 근무(1.0.25)

    /// 받은 값만 볼 때 근무 중인가(`isMyWorkOpen` 에서 누른 근무를 뺀 것).
    private var serverSaysWorking: Bool {
        if isPersonalInGroupMode { return personalWork?.isWorking == true }
        return myStatus?.status == .working
    }

    /// 누르는 순간: 카드 · 단추 · 표정을 바로 바꾼다. 출처는 서버 값이 오면 카드가 말할 것과 같게 고른다 —
    /// 그룹 현황 줄에는 열린 세션 id 가 없어 `workOrigin(of:)` 가 '근무 중'(출처 모름)이라 하므로 그룹원은 같은 글로 둔다(글이 두 번 바뀌지 않게).
    private func beginPendingWork(working: Bool) {
        let origin: NowWorkOrigin
        if !working {
            origin = .unknown
        } else if isPersonalInGroupMode || !context.session.serverMode.isGroup {
            origin = phoneSession?.origin ?? .phone
        } else {
            origin = .unknown
        }
        pendingWork = NowPendingWork(working: working, pressedAt: context.clock.now(), origin: origin)
    }

    /// 서버가 누른 대로 받았다. 이 뒤에 떠나는 새로고침이 내 상태를 새로 받으면 걷힌다. 받아 둔 그룹 현황은 누르기 전 것이니 새로 읽고,
    /// 그룹 카드(근무 중 몇 명 · 이번 주 순위)도 그룹 연결에 한 번 새로 읽힌다.
    private func confirmPendingWork() {
        if var pending = pendingWork {
            pending.confirmedAfterRefresh = refreshStartSerial
            if pending.working, isPersonalInGroupMode || !context.session.serverMode.isGroup, let origin = phoneSession?.origin {
                pending.origin = origin
            }
            pendingWork = pending
        }
        groupBoardNeedsFetch = true
        if context.session.serverMode.isGroup, !hasNoTeam, let groupID = membership?.teamID {
            context.links.groups?.needs(.detail(groupID: groupID))
        }
    }

    /// 새로고침 끝(`performRefresh`): 서버가 받은 뒤에 떠난 새로고침이 내 상태를 새로 받았으면 누른 근무를 걷는다(이제 카드는 서버 값).
    /// 그 전에 떠난 새로고침 · 받아 둔 현황을 다시 쓴 새로고침은 걷지 않는다 — 누르기 전 값을 싣고 올 수 있다.
    func settlePendingWork(refreshSerial: Int, receivedMyWork: Bool) {
        guard receivedMyWork, let pending = pendingWork, let after = pending.confirmedAfterRefresh, refreshSerial > after else { return }
        pendingWork = nil
    }

    /// 시작·종료 뒤: 카드·위젯 스냅샷을 서버 값으로 다시 쓰고, 위젯은 스로틀 없이 바로 새로고침한다(위젯 버튼은 없다 —
    /// 앱에서 누른 결과가 홈 화면에 30초 늦게 뜨지 않게).
    private func refreshAfterWorkChange() async {
        guard context.session.isSignedIn else { return }
        refresh()
        await refreshTask?.value
        guard context.session.isSignedIn else { return }
        context.session.reloadWidgetTimelines()
    }

    private func failureNotice(for error: Error, fallback: String) -> String? {
        if MobileDeviceRPC.isMissingFunction(error) {
            phoneWorkAvailable = false
            phoneSession = nil
            return NowText.workUnavailable
        }
        if AuthErrorRules.classify(error) == .cancelled { return nil }
        return error is URLError ? MobileSessionText.network : AuthErrorRules.message(for: error, fallback: fallback)
    }

    /// 지갑 정산 결과의 루비 잔액을 미러에 싣는다(3시간 랩이 방금 지급됐을 수 있다 — 상점·게임 탭이 같은 값을 본다).
    private func applyPhoneWallet(_ wallet: PhoneWorkWallet?) {
        if let ruby = wallet?.rubyBalance { context.gomokuHost.rubyBalance = ruby }
    }

    private static func phoneSession(from info: PhoneWorkSessionInfo, response: PhoneWorkResponse) -> NowPhoneSession? {
        guard let id = info.id?.lowercased(), !id.isEmpty else { return nil }
        // ★ 모르는 값을 `.mac` 으로 접지 않는다(2026-10-31). 서버는 `20261101120000` 부터 'windows' 를 보내고,
        //   접어 두면 PC 에서 근무를 켠 사람의 폰이 "맥에서 근무 중"이라고 말한다. 모르면 "근무 중"이 정직하다.
        //   (옛 서버는 이 칸 자체가 없지만, 그 서버에는 폰 근무 함수도 없어 `workOrigin(of:)` 가 먼저 .mac 으로 답한다.)
        let origin = NowWorkOrigin(rawValue: info.origin ?? "") ?? .unknown
        return NowPhoneSession(
            id: id,
            origin: origin,
            checkAt: response.checkAt.flatMap(parseServerDate),
            checkAfterSeconds: response.checkAfterSeconds,
            graceSeconds: response.graceSeconds
        )
    }

    /// 서버 timestamptz 문자열("2026-10-14T05:20:00.123456+00:00" · 소수초 없음 둘 다).
    package nonisolated static func parseServerDate(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    /// "자리비움으로 끝났어요" 안내는 세션마다 한 번(계정별 키 — 같은 폰에서 계정을 바꿔도 앞 사람 것을 물려받지 않게).
    private var idleCloseAckKey: String? {
        context.session.userID.map { "aing.now.phoneWorkIdleAck.\($0)" }
    }

    private func hasAcknowledgedIdleClose(_ id: String) -> Bool {
        guard let key = idleCloseAckKey else { return true }
        return context.storage.defaults.string(forKey: key) == id
    }

    private func acknowledgeIdleClose(_ id: String) {
        guard let key = idleCloseAckKey else { return }
        context.storage.defaults.set(id, forKey: key)
    }
}

/// 〔1.0.25 · 대표 12-11 #82D48453〕 방금 누른 근무(화면만의 기록 — 서버에 싣지 않는다). 카드 · 단추 · 초상 표정이 서버 답을 기다리지 않게 한다.
package struct NowPendingWork: Equatable, Sendable {
    /// 누른 쪽: 시작이면 true, 종료면 false.
    package let working: Bool
    /// 누른 시각(앱 시계). 시작이면 오늘 누적을 여기부터 이어 세고, 종료면 여기서 멈춘다.
    package let pressedAt: Date
    /// 카드 글의 출처(시작일 때만 뜻이 있다).
    package var origin: NowWorkOrigin
    /// 서버가 받았을 때까지 떠난 새로고침 수. nil = 아직 답을 기다린다.
    package var confirmedAfterRefresh: Int?

    package init(working: Bool, pressedAt: Date, origin: NowWorkOrigin, confirmedAfterRefresh: Int? = nil) {
        self.working = working
        self.pressedAt = pressedAt
        self.origin = origin
        self.confirmedAfterRefresh = confirmedAfterRefresh
    }

    /// 받은 값으로 만든 카드(`card` — 지금 시각 · `atPress` — 누른 시각)에 누른 쪽을 얹는다. 둘이 같으면 부르지 않는다.
    package func card(over card: NowMyCard, atPress: NowMyCard?, now: Date) -> NowMyCard {
        var next = card
        next.isStale = false
        if working {
            // 근무 안 함 카드의 누적은 닫힌 몫이라 시각에 따라 늘지 않는다 — 누른 때부터 흐른 시간을 더한다(서버 세션 시작 = 서버 now ≈ 누른 때).
            let elapsed = max(0, Int(now.timeIntervalSince(pressedAt)))
            next.isWorking = true
            next.sessionStartedAt = pressedAt
            next.todaySeconds = card.todaySeconds + elapsed
            next.weekSeconds = card.weekSeconds + elapsed
            next.origin = origin
        } else {
            // 누른 때의 누적에서 멈춘다(서버가 닫는 시각 = 서버 now ≈ 누른 때).
            let frozen = atPress ?? card
            next.isWorking = false
            next.sessionStartedAt = nil
            next.todaySeconds = frozen.todaySeconds
            next.weekSeconds = frozen.weekSeconds
            next.origin = .unknown
        }
        return next
    }
}
