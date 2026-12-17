import Foundation

// 아잉 탱크 1:1 판 구동(계약 §6 '앱이 할 일' · §7 입력 채널 · NET §2) — 핑 · 준비 · 느린 연결 · 세션 프레임 · 장 · 하트비트 ·
// 최종 보고 · 결과 폴링 · 키.
//  · 준비 전: 입력 채널에 붙어 빈 장 핑(`LockstepPinger`)으로 왕복 10개 → 준비 보고(`p_rtt_ms` = p90, 창이 보일 때만). 10개가 안 모이면
//    상대 핑을 처음 받고 8초 뒤 모인 만큼(하나도 없으면 8000)으로 낸다 — 상대가 늦게 들어온 시간은 세지 않는다(12-08). 시작 시각이
//    생길 때까지 1초마다 state(초인종이 오면 바로). 핑은 판이 설 때까지 계속 보낸다(상대도 내 메아리로 10개를 모은다).
//  · 판 중: 루프가 `loopStepSeconds` 마다 세션 프레임 한 번(`frame(now:inbox:seat:latch:)` — L1 은 세션이 한다) · 나온 장을 소켓에.
//    '골!' · 점수판 · '연장!' 은 **확정 사건**에서만(`out.confirmed`). 번쩍 · 고리 · 별은 예측 사건(가벼운 연출).
//  · 하트비트(`beat`) 3초(state `heartbeat_ms`) · 하한 250ms · desync 는 곧바로. 마지막 채널 닫힘은 다음 beat 에 한 번(`p_rt_close`).
//  · 끝 걸음이 확정되면 곧바로 `final` · 상대가 끝 걸음까지 받았다고 할 때까지 장을 계속 보낸다 · `finished` 가 될 때까지
//    1.5초마다 state(계약 §6-6 — 두 최종 보고가 같은 순간이면 서버가 못 닫고 다음 호출이 닫는다).
//  · 나가 있는 보고가 3초 넘게 답이 없으면 놓고 새로 낸다(언덕 bb540cd4 · 길건너 · 테트리스와 같은 3초).
//  · 다른 기기가 두는 판은 쓰기 0 — 창이 보이면 2초마다 state 만.

extension TankDuelStore {
    package nonisolated static let reportStallSeconds: TimeInterval = 3
    package nonisolated static let watchPollSeconds: TimeInterval = 2
    /// 시작 시각을 기다리는 동안 · 최종 보고 뒤 결과를 기다리는 동안의 state 간격(계약 §6-2 1초 · §6-6 1~2초).
    package nonisolated static let waitPollSeconds: TimeInterval = 1
    package nonisolated static let finalPollSeconds: TimeInterval = 1.5
    /// 입력 채널이 잇달아 끊긴 수의 상한(넘으면 같은 토큰으로는 다시 열지 않는다).
    package nonisolated static let frameRetryLimit = 10

    // MARK: 화면 한 장(굵은 값)

    /// 지금 화면 단계.
    package var screen: TankDuelScreen { screen(at: uptime()) }

    package func screen(at now: TimeInterval) -> TankDuelScreen {
        guard let match else { return .lobby }
        if match.isFinished { return .finished }
        if match.otherDevice { return .waiting }
        guard let startClock, session != nil else {
            if match.startAtServerMs == nil, match.slowLink != nil { return .slowLink }
            return .waiting
        }
        return startClock.seconds(localNow: now) < 0 ? .countdown : .playing
    }

    /// 판 시작부터 지난 초(카운트다운 중 음수). 판이 안 섰으면 nil.
    package func matchSeconds(at now: TimeInterval) -> Double? { startClock?.seconds(localNow: now) }

    /// 3-2-1 숫자(카운트다운 중만).
    package func countdownDigit(at now: TimeInterval) -> Int? {
        guard let t = matchSeconds(at: now), t < 0 else { return nil }
        return min(3, max(1, Int((-t).rounded(.up))))
    }

    /// 가림막 숫자 N(초) — 상대(또는 내 연결이 끊긴 동안은 나)의 남은 자리 비움. 서버 `away_left_ms`(마지막 응답)와 세션 어림 중
    /// 작은 쪽(어림은 서버 식 — 4초 넘는 틈만 (틈 − 3초) · L3). 0 이면 화면은 '판정 중…'.
    /// 서버 값이 앞 답보다 줄었으면(지금 세어지는 중) 답 사이에도 받은 뒤 지난 만큼 줄인다 — 하트비트 답은 3초마다라 그대로 두면
    /// 숫자가 15 → 12 → 9 로 계단을 뛴다.
    package func curtainSeconds(at now: TimeInterval) -> Int {
        guard let match, let session, let t = matchSeconds(at: now) else { return 0 }
        let mine = curtainIsMine
        let budget = match.awayBudgetSeconds
        let seat = mine ? session.side : 1 - session.side
        var left = budget - session.awaySeconds(seat: seat, now: t)
        if let server = mine ? match.myAwayLeftMs : match.opponentAwayLeftMs {
            var serverLeft = Double(server) / 1_000
            if mine ? match.myAwayAccruing : match.opponentAwayAccruing, let at = awayLeftUptime { serverLeft -= max(0, now - at) }
            left = min(left, serverLeft)
        }
        return max(0, Int(left.rounded(.up)))
    }

    /// 가림막 까닭이 내 연결인가(채널이 끊겼다).
    package var curtainIsMine: Bool { !framesJoined }

    // MARK: 판 루프

    func ensureLoop() {
        guard loopTask == nil, let match, !match.isFinished else { return }
        let generation = resetGeneration
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.resetGeneration == generation else { return }
                guard let current = self.match, !current.isFinished else {
                    self.loopTask = nil
                    return
                }
                self.tick()
                try? await Task.sleep(for: .seconds(self.loopStepSeconds))
            }
        }
    }

    /// 판 루프 한 걸음(시험이 직접 부른다).
    package func tick() {
        guard let match, !match.isFinished else { return }
        let now = uptime()
        if match.otherDevice {
            if isWindowVisible, !isWindowOccluded, now - lastPollUptime >= Self.watchPollSeconds { pollStateFromLoop(at: now) }
            return
        }
        abandonStalledReportIfNeeded(at: now)
        guard session != nil else {
            preStartStep(match: match, now: now)
            return
        }
        pump(now: now)
        reportStep(now: now)
    }

    /// 판이 서기 전 — 핑 · 준비 · 시작 시각 기다림.
    private func preStartStep(match: TankDuelMatch, now: TimeInterval) {
        if var p = pinger {
            // 참을성 시계는 상대 핑을 처음 받은 때 열린다(`LockstepPinger.startedAt` — 12-08). 붙지 못한 동안은 흐르지 않는다.
            if framesJoined, let ping = p.next(now: now) { channel?.send(ping) }
            pinger = p
        }
        if !match.meReady {
            // 준비 = 창이 보일 때만(받은 사람이 창을 열지 않고 수락만 한 판이 저 혼자 서지 않게 — 30초 뒤 no_show).
            if !readySent, isWindowVisible, !reportInFlight, let rtt = pinger?.readyRTT(now: now) {
                readySent = true
                if readyRTTMs != rtt { readyRTTMs = rtt }
                sendReport(.ready, rtt: rtt)
                return
            }
        }
        sendSlowAnswerIfNeeded()
        if now - lastPollUptime >= Self.waitPollSeconds { pollStateFromLoop(at: now) }
    }

    /// 세션 프레임 한 번(루프 · 화면이 부른다 — 몇 번을 불러도 시간만큼만 간다).
    package func pump(now: TimeInterval) {
        guard var current = session, let startClock, let match, let seat = match.seat else { return }
        let t = startClock.seconds(localNow: now)
        let received = inbox
        inbox = []
        var l = latch
        let out = current.frame(now: t, inbox: received, seat: seat, latch: &l)
        latch = l
        session = current
        // 끝이 확정된 뒤에도 상대가 끝 걸음까지 받았다고 할 때까지 + 1초 더 보낸다(마지막 받은 끝이 상대에게 닿게 — 계약 §6-5).
        if current.final != nil, current.isPeerCaughtUp, caughtUpUptime == nil { caughtUpUptime = now }
        let stillSending = caughtUpUptime.map { now - $0 < 1 } ?? true
        if let frame = out.outgoing, frameTopicOpen != nil, stillSending {
            pushFrameTokenIfChanged()
            channel?.send(frame)
        }
        if out.advanced > 0 { noteEffects(current.engine) }
        noteConfirmed(out.confirmed, seat: seat)
        let score = (seat.myScore(current.confirmedState), seat.theirScore(current.confirmedState))
        if score.0 != myScore { myScore = score.0 }
        if score.1 != theirScore { theirScore = score.1 }
        let level = current.waitLevel(now: t)
        if level != waitLevel { waitLevel = level }
    }

    /// 확정 사건 → 맞힘! · 연장! (점수판은 확정 상태에서 읽는다).
    private func noteConfirmed(_ confirmed: [(tick: Int64, events: TankDuelEvents)], seat: TankDuelSeat) {
        for (tick, events) in confirmed {
            if let mine = seat.scoredByMe(events) {
                pointFlash = TankDuelPointFlash(tick: tick, screenScorer: mine ? 0 : 1, own: false)
            }
            if events.contains(.overtime) { goldenTick = tick }
        }
    }

    /// 예측 걸음의 연출(엔진 `fx` — 마지막 걸음 것만. 되감기로 다시 돈 걸음의 연출은 겹쳐 쌓지 않는다).
    private func noteEffects(_ engine: TankDuelEngine) {
        guard !engine.fx.isEmpty else { return }
        let t = Int64(engine.tickNo)
        guard !effects.contains(where: { $0.tick == t }) else { return }
        effects += engine.fx.map { TankDuelEffect(fx: $0, tick: t) }
        if effects.count > 16 { effects.removeFirst(effects.count - 16) }
    }

    // MARK: 보고

    private func reportStep(now: TimeInterval) {
        guard let match, let session else { return }
        let since = now - lastBeatUptime
        if let final = session.final {
            if !finalSent || (!match.meFinalSent && !reportInFlight && since >= 1) {
                // 끝 걸음 확정 → 곧바로(실패 · 멎음이면 1초 뒤 다시). 서버에 적히면 그만.
                if !reportInFlight, let report = TankDuelReport(final) {
                    sendReport(.final, final: report)
                }
                return
            }
            // 결과 받기 — finished 가 될 때까지 1.5초마다(계약 §6-6).
            if now - lastPollUptime >= Self.finalPollSeconds { pollStateFromLoop(at: now) }
            return
        }
        guard !reportInFlight else { return }
        let desync = session.desyncTick != nil && !desyncReported
        guard let t = matchSeconds(at: now), t >= 0 else {
            if now - lastPollUptime >= Self.waitPollSeconds * 2 { pollStateFromLoop(at: now) }
            return
        }
        if desync, since >= match.reportFloorSeconds {
            desyncReported = true
            sendReport(.beat)
        } else if since >= match.heartbeatSeconds {
            sendReport(.beat)
        }
    }

    /// 판 루프의 state 조회 — 앞 조회가 아직 나가 있으면(멎은 지 3초 전) 새로 내지 않는다.
    func pollStateFromLoop(at now: TimeInterval) {
        lastPollUptime = now
        if let sent = statePollSentUptime, now - sent < Self.reportStallSeconds { return }
        statePollTicket &+= 1
        let ticket = statePollTicket
        statePollSentUptime = now
        Task { [weak self] in
            await self?.refreshState()
            guard let self, ticket == self.statePollTicket else { return }
            self.statePollSentUptime = nil
        }
    }

    /// 나가 있는 보고가 3초 넘게 답이 없으면 놓는다(요청은 끊지 않는다 — 늦은 답은 표가 바뀌어 버려진다).
    func abandonStalledReportIfNeeded(at now: TimeInterval) {
        guard reportInFlight, let sent = reportSentUptime, now - sent >= Self.reportStallSeconds else { return }
        reportTicket &+= 1
        reportInFlight = false
        reportSentUptime = nil
        if reportInFlightKind == .ready { readySent = false }
        if reportInFlightKind == .final { finalSent = false }
        if reportInFlightKind == .slowOK || reportInFlightKind == .slowNo { slowAnswerSent = false }
        reportInFlightKind = nil
        reportFailures += 1
        if reportFailures >= 2 { connectionTrouble = true }
        Self.logger.notice("report stalled \(now - sent, format: .fixed(precision: 1))s — abandoned streak=\(self.reportFailures)")
    }

    /// 보고 한 건(한 번에 하나).
    func sendReport(_ kind: TankDuelReportKind, rtt: Int64? = nil, final: TankDuelReport? = nil) {
        guard !reportInFlight, let match, !match.otherDevice, !match.isFinished else { return }
        reportInFlight = true
        reportInFlightKind = kind
        let sentAt = uptime()
        reportSentUptime = sentAt
        if kind == .beat || kind == .final { lastBeatUptime = sentAt }
        if kind == .final { finalSent = true }
        reportTicket &+= 1
        let ticket = reportTicket
        let id = match.id
        let seq = max(match.mySeq, lastSentSeq) + 1
        lastSentSeq = seq
        var beat: TankDuelBeat?
        var close: TankDuelRTClose?
        if kind == .beat || kind == .final, let session {
            beat = TankDuelBeat(session)
            close = pendingRTClose
            if kind == .beat { beatsSent += 1 }
        }
        let request = TankDuelReportRequest(
            pMatchId: id, pSeq: seq, pKind: kind, pRttMs: kind == .ready ? rtt : nil,
            pPlatform: kind == .ready ? platformName : nil, beat: beat, pRtClose: close,
            pFinal: final.map(TankDuelFinalBody.init))
        Task {
            let result = await perform { service, token in try await service.tankDuelReport(accessToken: token, request: request) }
            guard ticket == reportTicket else { return }
            reportInFlight = false
            reportSentUptime = nil
            reportInFlightKind = nil
            guard let result else { return }
            switch result {
            case .failure:
                reportFailures += 1
                if reportFailures >= 2 { connectionTrouble = true }
                if kind == .ready { readySent = false }
                if kind == .final { finalSent = false }
                if kind == .slowOK || kind == .slowNo { slowAnswerSent = false }
            case .success(let response):
                reportFailures = 0
                connectionTrouble = false
                if close != nil, pendingRTClose == close { pendingRTClose = nil }
                noteServerNow(response.state?.serverNowMs ?? response.serverNowMs)
                switch response.status {
                case .otherDevice:
                    notice = TankDuelText.otherDevice
                    closeFrames()
                case .unsupportedClient: updateRequired = true
                case .notFound: if self.match?.id == id { clearMatch() }
                case .invalid:
                    if kind == .ready { readySent = false }
                default: break
                }
                if let state = response.state { applyState(state, sentAt: sentAt) }
                if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            }
        }
    }

    /// 앱을 내리기 직전(잠자기 · 끝내기) — 서버가 이 시각부터 자리 비움을 센다(계약 §4.5 `away`). 할 수 있을 때만.
    package func reportAway() {
        guard let match, !match.isFinished, !match.otherDevice, session != nil, session?.final == nil else { return }
        abandonStalledReportIfNeeded(at: uptime() + Self.reportStallSeconds)
        sendReport(.away)
    }

    // MARK: 키(화면 방향)

    /// 키를 받는 단계인가(카운트다운 · 판 — 끝 확정 전 · 이 기기 판).
    package var takesKeys: Bool {
        guard let match, !match.isFinished, !match.otherDevice, session?.final == nil else { return false }
        let screen = self.screen
        return screen == .countdown || screen == .playing
    }

    /// 이동 키(화면 방향 비트 — `TankInput.up/down/left/right`). 같은 방향 두 키(↑ · W)는 화면이 비트로 합쳐 보낸다.
    package func setMove(_ bit: Int, down: Bool) {
        if down, !takesKeys { return }
        latch.key(bit, down: down)
    }

    /// 안전망 — 실제로 눌린 이동 비트와 맞춘다(키 떼기를 놓친 창 · 맥 `TankMoveLatch.sync`).
    package func syncMoves(physicallyDown: Int) { latch.syncKeys(physicallyDown: physicallyDown) }

    /// 마우스 겨눔(화면 판 위 한 점, u — 내가 아래쪽에 서는 화면 기준).
    package func aim(screenX x: Int, y: Int) { latch.aim(screenX: x, y: y) }

    /// 막대 겨눔(화면 방향 번호 0…255 · nil = 그대로).
    package func aim(screenDirection d: Int?) { latch.aim(screenDirection: d) }

    package func pressFire() {
        guard takesKeys else { return }
        latch.pressFire()
    }

    package func pressMine() {
        guard takesKeys else { return }
        latch.pressMine()
    }

    /// 수식키(⌘ · ⌃ · ⌥)가 눌림 — 누르고 있던 이동만 놓는다(발사 · 지뢰 새 누름은 그대로).
    package func releaseHeldMoves() { latch.syncKeys(physicallyDown: 0) }

    /// 모든 출구(창 숨김 · 닫힘 · 키 창 잃음 · 판 끝)에서 — 눌림을 놓는다(멱등).
    package func releaseKeys() { latch.releaseAll() }

    // MARK: 입력 채널

    func openFramesIfNeeded() {
        guard let match, !match.isFinished, !match.otherDevice, let topic = match.frameTopic, frameTopicOpen != topic,
              let host, let session = host.session, let apiKey = host.service.anonKey else { return }
        if let gaveUp = framesGaveUpToken {
            if gaveUp == session.accessToken { return }
            clearFramesGiveUp()
        }
        if channel == nil { channel = makeChannel() }
        guard let channel else { return }
        frameTopicOpen = topic
        framesJoined = false
        frameAccessToken = session.accessToken
        channel.onEvent = { [weak self] event in self?.receiveChannelEvent(event) }
        channel.connect(url: host.service.projectURL, apiKey: apiKey, accessToken: session.accessToken, topic: topic)
    }

    func closeFrames() {
        channel?.disconnect()
        frameTopicOpen = nil
        if framesJoined { framesJoined = false }
        frameAccessToken = nil
        clearFramesGiveUp()
    }

    func clearFramesGiveUp() {
        framesGaveUpToken = nil
        frameRetries = 0
    }

    func pushFrameTokenIfChanged() {
        guard framesJoined, frameTopicOpen != nil, let token = host?.session?.accessToken, let used = frameAccessToken,
              token != used else { return }
        frameAccessToken = token
        channel?.pushAccessToken(token)
    }

    /// 세션 시계로 본 지금(세션이 없으면 0).
    private var sessionNow: Double { startClock?.seconds(localNow: uptime()) ?? 0 }

    package func receiveChannelEvent(_ event: LockstepChannelEvent) {
        switch event {
        case .frame(let frame):
            guard let match, !match.isFinished, !match.otherDevice else { return }
            if LockstepPinger.isPing(frame) {
                // 핑은 세션에 넣지 않는다(판이 선 뒤 늦게 온 핑도 버린다).
                if session == nil { pinger?.receive(frame, now: uptime()) }
                return
            }
            if session != nil {
                inbox.append(frame)
            } else {
                pendingInbox.append(frame)
                if pendingInbox.count > 256 { pendingInbox.removeFirst(pendingInbox.count - 256) }
            }
        case .rejected:
            break
        case .transport(let transport):
            switch transport {
            case .joined:
                framesJoined = true
                frameRetries = 0
                session?.setLink(up: true, at: sessionNow)
            case .joinRejected(.unauthorized):
                noteClose(code: nil, reason: "join_unauthorized")
                let token = frameAccessToken
                channel?.disconnect()
                frameTopicOpen = nil
                framesJoined = false
                session?.setLink(up: false, at: sessionNow)
                frameRetries = Self.frameRetryLimit
                framesGaveUpToken = token ?? host?.session?.accessToken ?? ""
            case .closed(let code):
                noteClose(code: code, reason: "closed")
                retryFrames()
            case .heartbeatTimedOut:
                noteClose(code: nil, reason: "heartbeat_timeout")
                retryFrames()
            case .joinRejected:
                noteClose(code: nil, reason: "join_rejected")
                retryFrames()
            default:
                break
            }
        }
    }

    private func noteClose(code: Int?, reason: String) {
        pendingRTClose = TankDuelRTClose(code: code, atMs: Int64(estimatedServerNowMs), reason: reason)
    }

    private func retryFrames() {
        let topic = frameTopicOpen
        channel?.disconnect()
        frameTopicOpen = nil
        framesJoined = false
        session?.setLink(up: false, at: sessionNow)
        guard let topic, match?.frameTopic == topic, match?.isFinished == false else { return }
        guard frameRetries < Self.frameRetryLimit else {
            framesGaveUpToken = frameAccessToken ?? host?.session?.accessToken ?? ""
            return
        }
        frameRetries += 1
        let generation = resetGeneration
        let delay = frameRetryDelaySeconds
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, self.resetGeneration == generation else { return }
            self.openFramesIfNeeded()
        }
    }
}
