import Foundation

// 아잉 언덕 드라이브 1:1 판 구동(계약 §6 '앱이 할 일' · §7 방송) — 엔진 시계 · 페달 · 화면 한 장 · 보고 · 방송 · 유령.
//  · 엔진: 서버 `start_at_ms` 를 단조 시각으로 굳힌 순간(`startUptime`)에 `action()` 으로 출발하고, 그 뒤로는 **벽시계만큼** 단위를 먹인다
//    (`advance` 는 한 번에 1/30초까지만 받으므로 쪼개 먹인다). 그래서 3분(21,600걸음)이 서버 `end_at` 과 같은 순간에 끝난다.
//    화면이 매 프레임 `catchUpEngine` 을 부르고, 창이 닫혀 있어도 판 루프가 부른다(닫기 ≠ 기권 — 손 뗀 차가 서서 시간이 흐른다).
//    판이 끝나면(결과 카드) 엔진 · 유령을 더 먹이지 않는다 — 결과 카드 뒤 판 그림 · 남은 시간이 그 자리에 선다(12-07 결정 G1).
//  · 남은 시간은 엔진이 아니라 **판 시계**(12-07 결정 H3 — `matchClockSeconds`): 서버 출발 시각 + 판 길이. 내 판이 먼저 끝나도 · 다시 켠
//    엔진이 따라잡다 멈춰도 상대가 달리는 동안 흐르고, 판이 끝나면 끝난 서버 시각의 값으로 선다.
//  · 보고: 준비(첫 보고 seq 1 · 0 m, 창이 보일 때만) → 달리는 동안 방송이 붙어 있으면 3초 · 아니면 1초마다(15초 침묵 = 패 —
//    거리가 안 늘어도 보낸다) → 결승 · 연료 끝은 곧바로(연료 끝은 `p_out`) · 3분이 되면 마지막 거리를 곧바로. 결승 · 연료 끝이
//    서버에 굳으면 더 보내지 않고 끝날 때까지 1초마다 state(계약 §6-5). 나가 있는 보고가 3초 넘게 답이 없으면 버리고 새로 낸다.
//    다른 기기가 두는 판은 쓰기 0 — 창이 보이면 2초마다 state 만.
//  · 방송: 200ms마다 한 장(표시 전용). 끊기면 1초 뒤 다시 · 잇달아 세 번까지, 정책 거절이면 곧바로 접는다 — 접은 채널은 같은 토큰으로
//    다시 열지 않는다(보고 응답마다 다시 붙던 길 · 12-07 검토). 붙으면 실패 수를 다시 센다. 승패는 보고만.
//  · 보고 거리 = max(엔진 거리, 서버에 적힌 내 거리)(계약 §4.5 '줄지 않는다') — 판 중 앱을 다시 켜면 엔진이 출발선부터 다시 구른다.

extension HillDuelStore {
    /// 방송이 끊기면 다시 여는 횟수.
    package nonisolated static let frameRetryLimit = 3
    /// 한 번 부를 때 따라잡는 시간의 상한(단위 — 2초). 잠자기에서 깨어난 큰 틈은 여러 걸음에 나눠 메운다.
    package nonisolated static let maxCatchUpUnitsPerCall = 2 * HillGame.stepsPerSecond * HillGame.unitsPerStep
    /// 보고 하한(서버 250ms) — 끝 보고를 이보다 촘촘히 보내지 않는다.
    package nonisolated static let reportFloorSeconds: TimeInterval = 0.25
    /// 나가 있는 보고가 이만큼(단조 초) 답이 없으면 버리고 새로 낸다(길건너 `CrossyDuelSession.reportStallSeconds` · 테트리스와 같은 3초).
    /// 버리지 않으면 멎은 요청 하나(망 바뀜 · 반쯤 열린 연결 — 요청 시간 한도 15초 · 전체 30초)가 그동안 모든 보고를 막아
    /// 서버가 15초 침묵 패(disconnect)를 낸다. 버린 요청은 끊지 않는다 — 늦게 닿으면 서버가 늦은 seq 로 거른다.
    package nonisolated static let reportStallSeconds: TimeInterval = 3
    /// 다른 기기가 두는 판을 보는 창의 state 조회 간격(초) — 보고가 없는 쪽이라 초인종이 끊겨도 판 끝을 보게.
    package nonisolated static let watchPollSeconds: TimeInterval = 2

    // MARK: 화면 한 장

    package func snapshot(at now: TimeInterval) -> HillDuelSnapshot {
        var shot = HillDuelSnapshot(screen: .lobby, countdown: nil, remainingSeconds: nil, myDistance: 0, opponentDistance: 0,
                                    goal: 1_000, myStatus: .running, opponentStatus: nil, respawnSeconds: nil, myCrashes: 0,
                                    opponentCrashes: ghost.crashCount, waitingForResult: false, hasGhost: ghost.latest != nil,
                                    ghostStale: ghost.isStale(at: now))
        guard let match else { return shot }
        shot.goal = match.goalM
        shot.opponentDistance = min(match.goalM, max(match.opponentServerDist, ghost.latest?.distance ?? 0))
        // 서버에 굳은 상대 끝(결승 · 커피 끝)이 먼저 — 끝난 뒤 1초 방송을 놓쳐 마지막 장이 '달림'이어도 끝은 끝이다.
        shot.opponentStatus = (match.opponentGoal ? .finished : (match.opponentOut ? .outOfCoffee : nil))
            ?? ghost.latest?.status
        // 상대 판이 끝났으면(결승 · 커피 끝) 방송은 끝난 뒤 1초만 오고 **멎는 것이 정상**이다 — 끊김이 아니다. 흐리게 · '연결 확인 중'을
        // 띄우지 않고 유령은 마지막 자리에 선다(재생 머리는 최신 장을 넘지 않는다). 상태는 화면이 칩으로 말한다(12-07 검토 F1).
        if shot.opponentStatus == .finished || shot.opponentStatus == .outOfCoffee { shot.ghostStale = false }
        // 3분이 다 됐으면(출발 + limit_s — 두 엔진이 같은 서버 출발 시각으로 돈다) 상대 판도 끝났다. 끝난 뒤 1초 방송하고 멎는 것이
        // 정상이라 판정이 닫힐 때까지(끝 + 3초 유예 + 정산) 유령을 흐리지 않는다 — 내가 먼저 끝나 기다리는 판도 같다(판 끝 · 12-07 검토 F1 경계).
        // 칩은 없다(위 시계 0:00 · '판정 중' 알약이 말한다).
        let clockEnded = startUptime.map { now >= $0 + Double(match.limitS) } ?? false
        if clockEnded { shot.ghostStale = false }
        shot.remainingSeconds = matchClockSeconds(at: now)
        if let game {
            shot.myDistance = max(game.score, match.myServerDist)
            shot.myStatus = game.duelStatus
            shot.myCrashes = game.crashCount
            if let resumedAtTick, resumedAtTick >= match.limitTicks {
                // 3분이 지나 판정을 기다리는 사이 다시 켠 앱 — 내 판은 다시 켜기 전에 3분으로 끝났다(12-07 결정 H4 · 끝 알약은 3분 끝 글).
                shot.relaunchedAfterTimeUp = true
            } else if let resumedAtTick, game.endReason == .outOfCoffee, game.tick <= resumedAtTick {
                // 다시 켠 엔진이 따라잡는 사이(다시 켠 순간의 걸음 안)에 커피가 떨어졌다 — 다시 켠 자리에서 멈춘 판(12-07 결정 G2 · 글만 다르다).
                shot.stoppedByRelaunch = true
            }
            if game.respawnTicksLeft > 0 {
                shot.respawnSeconds = Int((Double(game.respawnTicksLeft) / Double(HillGame.stepsPerSecond)).rounded(.up))
            }
        } else {
            shot.myDistance = match.myServerDist
        }
        if match.isFinished {
            shot.screen = .finished
            // 끝난 판의 방송은 이 앱이 닫았다(`closeFrames`) — 멎음은 끊김이 아니다. 결과 카드 뒤 유령이 1초 뒤 흐려지지 않게(G1 — 판 그림이 선다).
            shot.ghostStale = false
            if let finalMe = match.finalMe { shot.myDistance = finalMe }
            if let finalOpponent = match.finalOpponent { shot.opponentDistance = finalOpponent }
            return shot
        }
        guard let startUptime, game != nil else {
            shot.screen = .waiting
            return shot
        }
        if now < startUptime {
            shot.screen = .countdown
            shot.countdown = startUptime - now
            return shot
        }
        shot.screen = .playing
        // 내 엔진이 끝났거나(결승 · 커피 끝 · 3분) 판 시계가 3분을 넘었다(엔진이 아직 따라잡는 중이어도 내 판은 끝났다 — H3 · H4).
        shot.waitingForResult = game?.endReason != nil || clockEnded
        return shot
    }

    /// 판 시계의 남은 초(12-07 결정 H3) — 엔진 걸음이 아니라 **서버 출발 시각 + 판 길이**를 따른다.
    /// · 진행 중: 서버 `start_at_ms` 를 서버 시계 보정으로 굳힌 단조 시각(`startUptime`)에서 지금까지. 엔진과 같은 셈(단위 내림 → 걸음 내림 →
    ///   남은 걸음을 초로 올림)이라 엔진이 벽시계대로 도는 동안은 엔진 남은 시간과 같고, 내 판이 먼저 끝나거나(결승 · 커피 끝) 다시 켠 엔진이
    ///   따라잡다 멈춰도 상대가 달리는 동안 흐른다. 출발 전은 판 길이 그대로 · 끝 뒤는 0.
    /// · 끝난 판: 판이 끝난 서버 시각(`finished_at_ms`)의 판 시계로 선다(G1 — 3분 끝이면 0, 결승에 먼저 닿으면 그때 남았던 시간).
    ///   출발 전에 끝난 판(no_show · 3-2-1 중 기권)은 판 길이 그대로.
    /// 출발 시각을 모르면 nil(화면은 3:00).
    package func matchClockSeconds(at now: TimeInterval) -> Int? {
        guard let match else { return nil }
        if match.isFinished {
            guard let start = match.startAtServerMs else { return match.limitS }
            guard let finished = match.finishedAtServerMs else { return nil }
            let elapsed = Int(((finished - start) * Double(HillGame.stepsPerSecond) / 1_000).rounded(.down))
            return Self.clockSeconds(elapsedTicks: elapsed, limitS: match.limitS)
        }
        guard let startUptime else { return nil }
        let units = Int(((now - startUptime) * Double(HillGame.stepsPerSecond * HillGame.unitsPerStep)).rounded(.down))
        // 음수(출발 전)도 걸음 쪽으로 내리지 않는다 — 판 길이 그대로가 되게 0 아래는 0 으로.
        return Self.clockSeconds(elapsedTicks: max(0, units) / HillGame.unitsPerStep, limitS: match.limitS)
    }

    /// 출발 뒤 `elapsedTicks` 걸음이 지난 판의 남은 초(올림 — 엔진 `duelTicksLeft` 를 초로 바꾸던 셈과 같다). 0 … 판 길이.
    package nonisolated static func clockSeconds(elapsedTicks: Int, limitS: Int) -> Int {
        let limitTicks = limitS * HillGame.stepsPerSecond
        let left = min(limitTicks, max(0, limitTicks - elapsedTicks))
        return Int((Double(left) / Double(HillGame.stepsPerSecond)).rounded(.up))
    }

    // MARK: 엔진 시계

    /// 엔진을 지금(단조 시각)까지 먹인다 — 출발 전이면 아무것도 안 하고, 출발 순간 `action()`. 화면 프레임 · 판 루프가 둘 다 부른다
    /// (먹인 양을 들고 있어 몇 번을 불러도 벽시계만큼만 간다). 관찰 대상(`match`)은 건드리지 않는다 — 그리기 중에 불러도 된다.
    /// **판이 끝나면(결과 카드) 더 먹이지 않는다**(12-07 결정 G1) — 결과 카드 뒤의 판 그림 · 남은 시간이 그 자리에 선다. 먹이면 손 뗀 차가
    /// 결과 카드 뒤에서 굴러가고 시계가 0:00 까지 흘렀다(결승에 먼저 닿아 이긴 판도 커피 끝까지).
    package func catchUpEngine(at now: TimeInterval) {
        guard let startUptime, now >= startUptime, match?.isFinished == false, var current = game else { return }
        game = nil  // 소유를 넘겨 받아 제자리에서 고친다(배열 복사 없이).
        defer { game = current }
        if current.phase == .ready { current.action() }
        let unitsPerSecond = Double(HillGame.stepsPerSecond * HillGame.unitsPerStep)
        let target = Int(((now - startUptime) * unitsPerSecond).rounded(.down))
        var budget = Self.maxCatchUpUnitsPerCall
        while fedUnits < target, budget > 0, current.isPlaying {
            let chunk = min(HillGame.maxStepUnits, target - fedUnits, budget)
            current.advance(units: chunk)
            fedUnits += chunk
            budget -= chunk
        }
        if !current.isPlaying { fedUnits = max(fedUnits, target) }
    }

    /// 유령 머리를 민다(화면 프레임마다). 판이 끝나면 엔진처럼 멈춘다(G1 — 결과 카드 뒤 판 그림 한 장이 그대로 선다).
    package func advanceGhost(at now: TimeInterval) {
        guard match?.isFinished == false else { return }
        ghost.advance(to: now)
    }

    // MARK: 페달

    /// 페달이 지금 듣는가 — 내 판이 카운트다운 · 달리는 중이고 이 기기 판일 때.
    package var acceptsPedals: Bool {
        guard let match, !match.isFinished, !match.otherDevice, game != nil, startUptime != nil else { return false }
        let screen = self.screen
        return screen == .countdown || screen == .playing
    }

    /// 페달 누름 · 뗌(창 키 모니터). 뗌은 언제나 받는다. 누름은 `acceptsPedals` 일 때만.
    package func pedal(gas: Bool, down: Bool) {
        if down, !acceptsPedals { return }
        catchUpEngine(at: uptime())
        if gas { gasHeld = down } else { brakeHeld = down }
        game?.setControls(gas: gasHeld, brake: brakeHeld)
    }

    /// 모든 출구(창 숨김 · 닫힘 · 키 창 잃음 · 수식키 · 판 끝)에서 — 누르고 있던 둘을 놓는다(멱등).
    package func releasePedals() {
        gasHeld = false
        brakeHeld = false
        game?.releaseControls()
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
        if match.otherDevice {
            // 구경만(쓰기 0 — 페달 · 준비 · 보고 없음). 창이 보이면 2초마다 state — 이 기기는 보고 응답이 없어서, 초인종이 끊기면
            // 판이 끝나도 '다른 기기에서 하고 있어요' 에 멈춰 있었다.
            if isWindowVisible, !isWindowOccluded, now - lastFinalPollUptime >= Self.watchPollSeconds { pollStateFromLoop(at: now) }
            return
        }
        abandonStalledReportIfNeeded(at: now)
        if !match.meReady {
            // 준비 = 창이 보일 때 첫 보고(seq 1 · 0 m) — 받은 사람이 창을 열지 않고 수락만 한 판이 저 혼자 시작되지 않게.
            if !readySent, isWindowVisible, !reportInFlight {
                readySent = true
                sendReport(dist: 0, out: false)
            } else if now - lastFinalPollUptime >= 2 {
                pollStateFromLoop(at: now)
            }
            return
        }
        guard let startUptime, game != nil else {
            // 상대 준비 · 시작 시각을 기다린다 — 초인종이 끊긴 기기도 시작을 놓치지 않게 1초마다 조회.
            if now - lastFinalPollUptime >= 1 {
                pollStateFromLoop(at: now)
            }
            return
        }
        catchUpEngine(at: now)
        ghost.advance(to: now)
        guard now >= startUptime, let game else { return }
        if game.endReason != nil, endedUptime == nil {
            endedUptime = now
            releasePedals()
        }
        // 방송 — 달리는 동안 + 끝난 뒤 1초(상대가 결승 · 커피 끝 상태를 보게).
        let frameInterval = Double(max(match.frameMs, 50)) / 1000
        if framesJoined, now - lastFrameUptime >= frameInterval, endedUptime.map({ now - $0 < 1 }) ?? true {
            lastFrameUptime = now
            sendFrame(game)
        }
        reportStep(game: game, match: match, now: now, startUptime: startUptime)
    }

    private func reportStep(game: HillGame, match: HillDuelMatch, now: TimeInterval, startUptime: TimeInterval) {
        guard !reportInFlight else { return }
        let since = now - lastReportUptime
        let dist = Self.reportDistance(game: game, match: match)
        let pollDue = now - lastFinalPollUptime >= 1
        switch game.endReason {
        case .goal?, .outOfCoffee?:
            // 결승 · 연료 끝 — 서버에 굳을 때까지 곧바로(첫 번은 하한 250ms, 다시 보내기는 1초) · 굳으면 끝날 때까지 1초마다 state
            // (계약 §6-5: 보고가 상대 보고와 같은 순간이면 서버가 판을 못 닫고 `active` 로 돌려준다 — 다음 호출이 닫는다. 초인종만 기다리지 않는다).
            let frozen = match.myServerGoal || match.myServerOut
            if !frozen, since >= (endReportSent ? Double(match.reportMs) / 1000 : Self.reportFloorSeconds) {
                endReportSent = true
                sendReport(dist: dist, out: game.endReason == .outOfCoffee)
            } else if frozen, pollDue {
                pollStateFromLoop(at: now)
            }
        case .timeUp?, .crashed?, .courseEnd?, .quit?, .pit?:
            // 3분 — 마지막 거리를 곧바로 한 번(끝 + 3초 안), 서버가 덜 적었으면 1초마다 다시. 그 뒤로는 1초마다 state
            // (계약 §6-5: `grace_end_ms` 가 지나면 finished 가 될 때까지 부른다).
            let graceEnd = startUptime + Double(match.limitS) + 3
            if !endReportSent, since >= Self.reportFloorSeconds {
                endReportSent = true
                sendReport(dist: dist, out: false)
            } else if endReportSent, dist > match.myServerDist, now < graceEnd, since >= Double(match.reportMs) / 1000 {
                sendReport(dist: dist, out: false)
            } else if pollDue {
                pollStateFromLoop(at: now)
            }
        case nil:
            // 달리는 중 — 거리가 안 늘어도 보낸다(15초 침묵 = 패). 방송이 **살아 있으면** 3초, 아니면 1초(계약 §7 끝 줄 "방송이 1초 넘게
            // 끊기면 보고 간격을 1초로"). 살아 있다 = 내 채널이 붙었고 상대 프레임이 1초 안에 왔다 — 내 프레임이 상대에게 닿는지는
            // 직접 모르니 같은 토픽의 받는 쪽으로 잰다(끊기면 상대 진행 막대가 DB 로만 움직이니 1초로 촘촘히).
            let interval = Double(broadcastHealthy(at: now) ? match.checkpointMs : match.reportMs) / 1000
            if since >= interval {
                sendReport(dist: dist, out: false)
            } else if now > startUptime + Double(match.limitS) + 1, pollDue {
                // 엔진은 아직인데 서버 끝이 지났다(시계 어긋남) — 결과를 묻는다.
                pollStateFromLoop(at: now)
            }
        }
    }

    /// 보고할 거리 — 엔진 거리와 서버에 이미 적힌 내 거리 중 큰 쪽(계약 §4.5 '`p_dist_m` … 줄지 않는다').
    /// 앱이 죽었다 다시 켜지면 엔진은 출발선부터 손 뗀 채 다시 굴러 서버 거리보다 짧다. 그 값을 그대로 보내면 서버 ⑧ 단조 가드(seq 는
    /// 앞섰는데 거리가 줄었다 · 같은 기기)가 `stale` 로 돌려 **적지도 않고 last_seen 도 안 늘린다** — 보고를 1초마다 내도 15초 뒤 침묵 패가
    /// 된다(12-07 안드로이드 1:1 검토 · 맥 · 아이폰도 같은 자리). 평소엔 서버 거리 ≤ 엔진 거리라(시간 하한이 깎을 뿐) 엔진 거리 그대로다.
    package nonisolated static func reportDistance(game: HillGame, match: HillDuelMatch) -> Int {
        max(game.score, match.myServerDist)
    }

    /// 판 루프의 state 조회 — 박자(`lastFinalPollUptime`)를 찍고, 앞 조회가 아직 나가 있으면(멎은 지 3초 전) 새로 내지 않는다
    /// (망이 멎으면 1초마다 조회가 쌓여 수십 개가 한꺼번에 돌아오던 길). 판정은 응답의 state 만 따른다.
    func pollStateFromLoop(at now: TimeInterval) {
        lastFinalPollUptime = now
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

    /// 나가 있는 보고가 `reportStallSeconds` 넘게 답이 없으면 놓는다(요청은 끊지 않는다 — 그 늦은 답은 표가 바뀌어 버려진다).
    /// 실패 한 번으로 센다. 준비였으면 준비를 다시, 끝 보고였으면 다음 걸음이 같은 끝 보고를 다시 낸다(`lastReportUptime` 이 3초 전이다).
    func abandonStalledReportIfNeeded(at now: TimeInterval) {
        guard reportInFlight, let sent = reportSentUptime, now - sent >= Self.reportStallSeconds else { return }
        reportTicket &+= 1
        reportInFlight = false
        reportSentUptime = nil
        if reportInFlightIsReady { readySent = false }
        reportInFlightIsReady = false
        reportFailures += 1
        if reportFailures >= 2 { connectionTrouble = true }
        Self.logger.notice("report stalled \(now - sent, format: .fixed(precision: 1))s — abandoned streak=\(self.reportFailures)")
    }

    /// 방송이 살아 있는가 — 채널이 붙었고(`framesJoined`) 상대 프레임을 받았고 마지막 장이 1초 안에 왔다(`HillDuelGhost.isStale` 의 반대).
    package func broadcastHealthy(at now: TimeInterval) -> Bool {
        framesJoined && ghost.latest != nil && !ghost.isStale(at: now)
    }

    func sendReport(dist: Int, out: Bool) {
        guard !reportInFlight, let match, !match.otherDevice else { return }
        reportInFlight = true
        let sentAt = uptime()
        lastReportUptime = sentAt
        reportSentUptime = sentAt
        reportTicket &+= 1
        let ticket = reportTicket
        let id = match.id
        let seq = max(match.mySeq, lastSentSeq) + 1
        lastSentSeq = seq
        let isReady = !match.meReady
        reportInFlightIsReady = isReady
        let distance = max(0, dist)
        Task {
            let result = await perform { service, token in
                try await service.hillDuelReport(accessToken: token, matchID: id, seq: seq, distM: distance, out: out)
            }
            // 멎어 버린 보고 · 접은 판 보고의 늦은 답 — 자리는 그 뒤에 낸 보고가 쥐고 있다(상태는 다음 보고 · 조회가 다시 싣는다).
            guard ticket == reportTicket else { return }
            reportInFlight = false
            reportSentUptime = nil
            reportInFlightIsReady = false
            guard let result else { return }
            switch result {
            case .failure:
                reportFailures += 1
                if reportFailures >= 2 { connectionTrouble = true }
                if isReady { readySent = false }
            case .success(let response):
                reportFailures = 0
                connectionTrouble = false
                noteServerNow(response.state?.serverNowMs ?? response.serverNowMs)
                switch response.status {
                case .otherDevice: notice = HillDuelNoticeText.otherDevice
                case .unsupportedClient: updateRequired = true
                case .notFound: if self.match?.id == id { clearMatch() }
                default: break
                }
                if let state = response.state { applyState(state) }
                if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            }
        }
    }

    // MARK: 방송

    func openFramesIfNeeded() {
        guard let match, !match.isFinished, !match.otherDevice, let topic = match.frameTopic, frameTopicOpen != topic,
              let host, let session = host.session, let apiKey = host.service.anonKey else { return }
        if let gaveUp = framesGaveUpToken {
            // 접은 채널은 같은 토큰으로 다시 열지 않는다(다시 열어도 또 거절 — 보고 응답마다 붙었다 끊기던 길). 토큰이 바뀌었으면 한 번 더 열어 본다.
            if gaveUp == session.accessToken { return }
            clearFramesGiveUp()
        }
        if frameChannel == nil { frameChannel = makeFrameChannel() }
        guard let channel = frameChannel else { return }
        frameTopicOpen = topic
        framesJoined = false
        frameAccessToken = session.accessToken
        channel.onEvent = { [weak self] event in self?.receiveFrameEvent(event) }
        channel.connect(url: host.service.projectURL, apiKey: apiKey, accessToken: session.accessToken, topic: topic)
    }

    func closeFrames() {
        frameChannel?.disconnect()
        frameTopicOpen = nil
        framesJoined = false
        frameAccessToken = nil
        clearFramesGiveUp()
    }

    /// 방송 포기를 푼다 — 잇단 실패 수도 0 으로(서버가 방송을 껐다 켬 · 새 판 · 새 토큰).
    func clearFramesGiveUp() {
        framesGaveUpToken = nil
        frameRetries = 0
    }

    /// 이 판에서 방송을 접는다(같은 토큰으로는 다시 열지 않는다) — 보고는 1초 박자로 끝까지 간다.
    private func giveUpFrames(token: String?) {
        framesGaveUpToken = token ?? host?.session?.accessToken ?? ""
        Self.logger.notice("frames given up retries=\(self.frameRetries)")
    }

    /// 판 중 세션 토큰이 바뀌었으면 열린 채널에 밀어 넣는다(안 보내면 옛 토큰이 만료될 때 채널이 닫혀 유령이 끊긴다 — 길건너 꼴).
    /// 붙은 뒤에만 · 바뀐 때만 보낸다.
    func pushFrameTokenIfChanged() {
        guard framesJoined, frameTopicOpen != nil, let token = host?.session?.accessToken, let used = frameAccessToken,
              token != used else { return }
        frameAccessToken = token
        frameChannel?.pushAccessToken(token)
    }

    func sendFrame(_ game: HillGame) {
        guard frameTopicOpen != nil, let channel = frameChannel else { return }
        pushFrameTokenIfChanged()
        frameSeq += 1
        channel.send(event: HillDuelFrame.event, payload: HillDuelFrame(game: game, seq: frameSeq).payload)
    }

    package func receiveFrameEvent(_ event: HillDuelFrameChannelEvent) {
        switch event {
        case .frame(let frame):
            applyFrame(frame)
        case .rejected:
            break
        case .transport(let transport):
            switch transport {
            case .joined:
                framesJoined = true
                // '세 번까지'는 잇단 실패 — 붙으면 다시 센다(한 판 3분에 세 번 끊겼다고 남은 판 내내 유령을 잃지 않게).
                frameRetries = 0
            case .joinRejected(.unauthorized):
                // 정책이 토픽을 거절했다(서버 스위치 꺼짐 · 판 밖) — 같은 토큰으로 다시 열어도 안 낫는다(보고 1초 간격으로 끝까지 간다).
                let token = frameAccessToken
                frameChannel?.disconnect()
                frameTopicOpen = nil
                framesJoined = false
                frameRetries = Self.frameRetryLimit
                giveUpFrames(token: token)
            case .closed, .joinRejected, .heartbeatTimedOut:
                let topic = frameTopicOpen
                frameChannel?.disconnect()
                frameTopicOpen = nil
                framesJoined = false
                guard let topic, match?.frameTopic == topic, match?.isFinished == false else { return }
                guard frameRetries < Self.frameRetryLimit else {
                    giveUpFrames(token: frameAccessToken)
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
            default:
                break
            }
        }
    }

    /// 상대 방송 한 장(표시 전용) — 진행 중 판에서만 유령에 넣는다.
    package func applyFrame(_ frame: HillDuelFrame) {
        guard let match, !match.isFinished, !match.otherDevice else { return }
        ghost.receive(frame, at: uptime())
    }
}
