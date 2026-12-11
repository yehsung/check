import Foundation

// 아잉 줄다리기 판 구동(tug/SPEC.md §3 '보고 주기' · '방송') — 판 루프 · 누름 · 화면 한 장 · 보고 · 방송 · 연습판.
//  · 보고: 판 중 1초마다(새로 끝난 박자가 있을 때) · 내 화면에서 결판이 보이면 곧바로 · 41박자가 끝나면 곧바로. 그 뒤 끝날 때까지
//    1초마다 state. 보내는 배열 = 서버가 이미 가진 앞부분 + 내 장부의 그 뒤(앱을 다시 켜도 앞부분이 어긋나지 않게).
//  · 방송: 박자 경계마다 한 장(표시 전용 — 상대 줄 힘을 곧바로 그린다). 끊기면 1초 뒤 다시 · 세 번까지. 승패는 보고만.

extension TugStore {
    /// 보고 · 끝난 뒤 조회 간격(초) — 서버 `tug_report_ms` 와 같다.
    package nonisolated static let reportSeconds: TimeInterval = 1
    /// 방송이 끊기면 다시 여는 횟수.
    package nonisolated static let frameRetryLimit = 3

    // MARK: 화면 한 장

    package func snapshot(at now: TimeInterval) -> TugSnapshot {
        var shot = TugSnapshot(screen: .lobby, countdown: nil, elapsedMs: nil, remainingSeconds: nil, beatIndex: nil,
                               beatCloseness: 0, position: 0, lastGrade: nil, lastGradeBeat: nil, myPower: 0, opponentPower: 0,
                               waitingForResult: false)
        guard let match else { return shot }
        shot.rounds = match.rounds
        shot.roundNo = match.roundNo
        shot.myRoundWins = match.myRoundWins
        shot.opponentRoundWins = match.opponentRoundWins
        let elapsed = startUptime.map { Int(((now - $0) * 1000).rounded(.down)) }
        let mine = myArrays(elapsedMs: elapsed ?? -1, open: true)
        let theirs = opponentArrays(elapsedMs: elapsed ?? -1)
        shot.myPower = zip(mine.hits, mine.extras).reduce(0) { $0 + TugRules.power(hit: $1.0, extra: $1.1) }
        shot.opponentPower = zip(theirs.hits, theirs.extras).reduce(0) { $0 + TugRules.power(hit: $1.0, extra: $1.1) }
        shot.position = TugRules.displayPosition(myHits: mine.hits, myExtras: mine.extras,
                                                 opponentHits: theirs.hits, opponentExtras: theirs.extras)
        if match.isFinished {
            shot.screen = .finished
            if let pos = match.finalPos { shot.position = max(-TugRules.line, min(TugRules.line, pos)) }
            return shot
        }
        guard let elapsed else {
            shot.screen = .waiting
            return shot
        }
        shot.elapsedMs = elapsed
        if elapsed < 0 {
            shot.screen = .countdown
            shot.countdown = Double(-elapsed) / 1000
            // 둘째 판부터의 카운트다운 = 판 사이 쉼(방금 끝난 판 · 점수를 함께 보인다).
            if match.roundNo > 1, !match.roundResults.isEmpty {
                shot.isRoundBreak = true
                shot.lastRoundOutcome = match.roundResults.last
            }
            return shot
        }
        shot.screen = .playing
        shot.remainingSeconds = max(0, Int((Double(TugRules.durationMs - elapsed) / 1000).rounded(.up)))
        let k = TugRules.beatIndex(forPressAt: max(elapsed, TugRules.bound(-1) + 1)) ?? (TugRules.beats - 1)
        shot.beatIndex = k
        shot.beatCloseness = max(0, 1 - Double(abs(elapsed - TugRules.beatTimes[k])) / 250)
        let closed = myArrays(elapsedMs: elapsed, open: false)
        if let last = closed.hits.indices.last {
            shot.lastGradeBeat = last
            shot.lastGrade = TugRules.grade(hit: closed.hits[last], extra: closed.extras[last])
            shot.myLastLabel = TugNoticeText.powerLabel(hit: closed.hits[last], extra: closed.extras[last])
        }
        shot.beatGrades = zip(closed.hits, closed.extras).map { TugRules.grade(hit: $0.0, extra: $0.1) }
        if let last = theirs.hits.indices.last, last < theirs.extras.count {
            shot.opponentLastGrade = TugRules.grade(hit: theirs.hits[last], extra: theirs.extras[last])
            shot.opponentLastLabel = TugNoticeText.powerLabel(hit: theirs.hits[last], extra: theirs.extras[last])
        }
        let decided = TugRules.judge(challengerHits: closed.hits, challengerExtras: closed.extras,
                                     opponentHits: theirs.hits, opponentExtras: theirs.extras, final: false).result != .none
        shot.waitingForResult = elapsed >= TugRules.durationMs || (decided && !match.isPractice)
        return shot
    }

    /// 내 박자 — 서버가 이미 가진 앞부분 + 장부의 그 뒤. `open` 이면 지금 열려 있는 박자까지(화면), 아니면 경계가 지난 박자까지(보고).
    func myArrays(elapsedMs: Int, open: Bool) -> (hits: [Int?], extras: [Int]) {
        let local = open ? pressLog.open(elapsedMs: elapsedMs) : pressLog.closed(elapsedMs: elapsedMs)
        guard let match, !match.myServerHits.isEmpty, !match.isPractice else { return local }
        let base = (match.myServerHits, match.myServerExtras)
        guard local.hits.count > base.0.count else { return base }
        return (base.0 + local.hits.dropFirst(base.0.count), base.1 + local.extras.dropFirst(base.1.count))
    }

    func opponentArrays(elapsedMs: Int) -> (hits: [Int?], extras: [Int]) {
        guard let match else { return ([], []) }
        if match.isPractice { return TugPressLog(presses: practicePresses).closed(elapsedMs: elapsedMs) }
        return (match.opponentHits, match.opponentExtras)
    }

    // MARK: 누름

    /// 한 번 당기기(스페이스 · 단추). 키 반복은 부르는 쪽(창)이 거른다. 받았으면 true.
    @discardableResult
    package func press() -> Bool {
        guard let match, !match.isFinished, !match.otherDevice, let startUptime else { return false }
        let elapsed = Int(((uptime() - startUptime) * 1000).rounded(.down))
        guard elapsed >= 0 else { return false }
        return pressLog.press(atMs: elapsed)
    }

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
        if match.isPractice {
            practiceTick(now: now)
            return
        }
        guard !match.otherDevice else { return }
        if !match.meReady {
            // 준비 = 창이 보일 때 첫 보고(빈 배열) — 받은 사람이 창을 열지 않고 수락만 한 판이 저 혼자 시작되지 않게.
            if !readySent, isWindowVisible, !reportInFlight {
                readySent = true
                sendReport(hits: [], extras: [])
            } else if now - lastFinalPollUptime >= Self.reportSeconds * 2 {
                lastFinalPollUptime = now
                Task { await refreshState() }
            }
            return
        }
        guard let startUptime else {
            // 상대 준비를 기다린다 — 초인종이 끊긴 기기도 시작을 놓치지 않게 1초마다 조회.
            if now - lastFinalPollUptime >= Self.reportSeconds {
                lastFinalPollUptime = now
                Task { await refreshState() }
            }
            return
        }
        let elapsed = Int(((now - startUptime) * 1000).rounded(.down))
        guard elapsed >= 0 else { return }
        let closed = myArrays(elapsedMs: elapsed, open: false)
        if closed.hits.count > lastFrameBeats {
            lastFrameBeats = closed.hits.count
            sendFrame(hits: closed.hits, extras: closed.extras)
        }
        let decided = TugRules.judge(challengerHits: closed.hits, challengerExtras: closed.extras,
                                     opponentHits: match.opponentHits, opponentExtras: match.opponentExtras,
                                     final: false).result != .none
        let fresh = closed.hits.count > lastReportedBeats
        let due = now - lastReportUptime >= Self.reportSeconds
        if fresh, due || decided || closed.hits.count >= TugRules.beats {
            sendReport(hits: closed.hits, extras: closed.extras)
        } else if !fresh, elapsed >= TugRules.durationMs || decided, due, now - lastFinalPollUptime >= Self.reportSeconds {
            // 다 보냈다 — 끝날 때까지 1초마다 결과를 묻는다(유예 끝이면 서버가 빠진 박자를 0 으로 닫는다).
            lastFinalPollUptime = now
            Task { await refreshState() }
        }
    }

    func sendReport(hits: [Int?], extras: [Int]) {
        guard !reportInFlight, let match, !match.isPractice else { return }
        reportInFlight = true
        lastReportUptime = uptime()
        let id = match.id
        let seq = match.mySeq + 1
        let count = hits.count
        let round = match.roundNo
        Task {
            let result = await perform { service, token in
                try await service.tugReport(accessToken: token, matchID: id, seq: seq, hits: hits, extras: extras, round: round)
            }
            reportInFlight = false
            guard let result else { return }
            switch result {
            case .failure:
                reportFailures += 1
                if reportFailures >= 2 { connectionTrouble = true }
                if count == 0 { readySent = false }
            case .success(let response):
                reportFailures = 0
                connectionTrouble = false
                noteServerNow(response.state?.serverNowMs)
                // 보낸 판이 아직 지금 판일 때만 보고 셈을 올린다(판이 넘어간 뒤 온 앞 판 응답이 다음 판 보고를 막지 않게).
                if response.status == .ok || response.status == .stale, self.match?.id == id, self.match?.roundNo == round,
                   (response.state?.currentRound ?? round) == round {
                    lastReportedBeats = max(lastReportedBeats, response.status == .ok ? count : (response.state?.me?.hits?.count ?? -1))
                }
                if response.status == .otherDevice { notice = TugNoticeText.otherDevice }
                if response.status == .unsupportedClient { updateRequired = true }
                if let state = response.state { applyState(state) }
            }
        }
    }

    // MARK: 방송

    func openFramesIfNeeded() {
        guard let match, !match.isFinished, !match.otherDevice, let topic = match.frameTopic, frameTopicOpen != topic,
              let host, let session = host.session, let apiKey = host.service.anonKey else { return }
        if frameChannel == nil { frameChannel = makeFrameChannel() }
        guard let channel = frameChannel else { return }
        frameTopicOpen = topic
        channel.onEvent = { [weak self] event in self?.receiveFrameEvent(event) }
        channel.connect(url: host.service.projectURL, apiKey: apiKey, accessToken: session.accessToken, topic: topic)
    }

    func closeFrames() {
        frameChannel?.disconnect()
        frameTopicOpen = nil
        frameRetries = 0
    }

    func sendFrame(hits: [Int?], extras: [Int]) {
        guard frameTopicOpen != nil, let channel = frameChannel, let me = myUserID, let match else { return }
        channel.send(event: TugFrame.event,
                     payload: TugFrame(sender: me, seq: match.mySeq, hits: hits, extras: extras, round: match.roundNo).payload)
    }

    package func receiveFrameEvent(_ event: TugFrameChannelEvent) {
        switch event {
        case .frame(let frame):
            applyFrame(frame)
        case .rejected:
            break
        case .transport(let transport):
            switch transport {
            case .joinRejected(.unauthorized):
                // 정책이 토픽을 거절했다 — 다시 열어도 안 낫는다(보고만으로 판은 끝까지 간다).
                frameChannel?.disconnect()
                frameTopicOpen = nil
                frameRetries = Self.frameRetryLimit
            case .closed, .joinRejected, .heartbeatTimedOut:
                let topic = frameTopicOpen
                frameChannel?.disconnect()
                frameTopicOpen = nil
                guard frameRetries < Self.frameRetryLimit, let topic, match?.frameTopic == topic, match?.isFinished == false else { return }
                frameRetries += 1
                let generation = resetGeneration
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, self.resetGeneration == generation else { return }
                    self.openFramesIfNeeded()
                }
            default:
                break
            }
        }
    }

    /// 상대 방송 한 장 — 상대가 보낸 것 · 지금 가진 것보다 길고 앞부분이 같을 때만 받는다(표시 전용).
    package func applyFrame(_ frame: TugFrame) {
        guard var current = match, !current.isFinished, !current.isPractice, frame.round == current.roundNo,
              frame.sender.lowercased() == current.opponentID, frame.hits.count > current.opponentHits.count,
              Array(frame.hits.prefix(current.opponentHits.count)) == current.opponentHits else { return }
        current.opponentHits = frame.hits
        current.opponentExtras = frame.extras
        match = current
    }

    // MARK: 연습판

    /// 컴퓨터와 연습(서버 없음 · 전적 · 루비 없음). 3초 카운트다운 뒤 시작.
    package func startPractice() {
        // 〔GGL〕 컴퓨터 상대 · 연습판은 서버를 거치지 않는다 — 앱만 막을 수 있다(내 그룹이 막았으면 까닭 한 줄만 · 판을 열지 않는다).
        if let reason = gameBlockHook?.localBlock(GameBlockKey.tug) {
            notice = reason
            return
        }
        clearMatch()
        let level = practiceLevel
        let seed = practiceSeed()
        practiceBaseSeed = seed
        practicePresses = TugBot.presses(level: level, seed: seed)
        var next = TugMatch(id: TugMatch.practicePrefix + String(seed, radix: 16), isPractice: true, practiceLevel: level,
                            opponentID: "ai", opponentName: TugNoticeText.practiceOpponent(level), meReady: true, opponentReady: true)
        // 연습판도 세 판 두 판(#d_kH9fVK4xqz7l '함께 정하는 것' 4).
        next.rounds = TugRules.rounds
        match = next
        startUptime = uptime() + Double(TugRules.countdownMs) / 1000
        ensureLoop()
    }

    func practiceTick(now: TimeInterval) {
        guard let startUptime else { return }
        let elapsed = Int(((now - startUptime) * 1000).rounded(.down))
        guard elapsed >= 0 else { return }
        let mine = pressLog.closed(elapsedMs: elapsed)
        let theirs = TugPressLog(presses: practicePresses).closed(elapsedMs: elapsed)
        let verdict = TugRules.judge(challengerHits: mine.hits, challengerExtras: mine.extras,
                                     opponentHits: theirs.hits, opponentExtras: theirs.extras,
                                     final: elapsed >= TugRules.durationMs)
        guard verdict.result != .none, var current = match, current.isPractice, !current.isFinished else { return }
        let roundOutcome: TugOutcome = verdict.result == .challengerWin ? .win : (verdict.result == .opponentWin ? .loss : .draw)
        practiceRoundResults.append(verdict.result)
        current.roundResults.append(roundOutcome)
        current.roundPos.append(verdict.pos)
        let overall = TugRules.roundsResult(practiceRoundResults, rounds: current.rounds)
        if overall == .none {
            // 다음 판 — 쉼(점수 · 3초 세기) 뒤 시작 · 컴퓨터 누름은 판마다 새 씨앗.
            current.roundNo += 1
            match = current
            pressLog = TugPressLog()
            practicePresses = TugBot.presses(level: current.practiceLevel ?? practiceLevel,
                                             seed: practiceBaseSeed &+ UInt64(current.roundNo))
            self.startUptime = now + Double(TugRules.roundBreakMs) / 1000
            return
        }
        match = current
        let outcome: TugOutcome = overall == .challengerWin ? .win : (overall == .opponentWin ? .loss : .draw)
        let reason: TugEndReason = current.rounds > 1 ? .rounds : (verdict.reason == .pull ? .pull : .time)
        finishPractice(outcome: outcome, reason: reason, pos: verdict.pos, beat: verdict.beat)
    }

    func currentPracticePosition() -> Int { snapshot(at: uptime()).position }

    func finishPractice(outcome: TugOutcome, reason: TugEndReason, pos: Int, beat: Int? = nil) {
        guard var current = match, current.isPractice, !current.isFinished else { return }
        current.isFinished = true
        current.outcome = outcome
        current.endReason = reason
        current.finalPos = pos
        current.decidedBeat = beat
        current.rubyDelta = 0
        match = current
        loopTask?.cancel()
        loopTask = nil
    }
}
