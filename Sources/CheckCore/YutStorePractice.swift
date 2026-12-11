import Foundation

// 아잉 윷놀이 혼자 연습판(YUT/SPEC.md §4) — 로컬 YutGameState + 컴퓨터(YutBot). 서버 · 기록 · 시간 제한 없음.
// 컴퓨터 차례는 `practiceDelaySeconds` 간격으로 한 걸음씩 둔다(창이 닫히면 멈추고, 다시 열면 이어 간다).

extension YutStore {
    /// 연습판 시작 — 나와 컴퓨터 하나의 1:1(대표 #d_Z2rb2dQABrTX "1대1만"). 규칙 엔진(YutSetup)은 일반형 그대로다.
    package func startPractice() {
        // 〔GGL〕 컴퓨터 상대 · 연습판은 서버를 거치지 않는다 — 앱만 막을 수 있다(내 그룹이 막았으면 까닭 한 줄만 · 판을 열지 않는다).
        if let reason = gameBlockHook?.localBlock(GameBlockKey.yut) {
            notice = reason
            return
        }
        botTask?.cancel()
        botTask = nil
        let count = 2
        let setup = YutSetup(players: count, teams: false)
        let first = Int(practiceRoll()) % count
        var names = [YutNoticeText.me]
        for i in 1..<count { names.append(YutNoticeText.bot(i)) }
        practice = YutPracticeSession(matchID: YutPracticeSession.idPrefix + UUID().uuidString.lowercased(),
                                      game: YutGameState(setup: setup, firstSeat: first), mySeat: 0, names: names,
                                      lastOutcome: nil)
        notice = nil
        resumePracticeBotIfNeeded()
    }

    /// 연습판을 접고 로비로.
    package func leavePractice() {
        botTask?.cancel()
        botTask = nil
        practice = nil
    }

    /// 내 던지기.
    func practiceThrow() {
        guard var session = practice, session.game.turnSeat == session.mySeat, session.game.phase == .throwing else { return }
        let t = YutThrow.fromRoll(practiceRoll())
        session.game.applyThrow(t)
        notice = practiceNotice(after: t, game: session.game, mine: true)
        practice = session
        resumePracticeBotIfNeeded()
    }

    /// 내 움직임.
    func practiceMove(_ move: YutMove) {
        guard var session = practice, session.game.turnSeat == session.mySeat, session.game.phase == .moving else { return }
        guard let outcome = session.game.applyMove(result: move.result, piece: move.piece) else { return }
        session.lastOutcome = YutMoveOutcomeSummary(side: outcome.side, from: outcome.from, to: outcome.move.to,
                                                    captured: outcome.move.captures.count, bonus: outcome.bonusThrow)
        notice = outcome.bonusThrow ? YutNoticeText.captureAgain : nil
        practice = session
        resumePracticeBotIfNeeded()
    }

    private func practiceNotice(after t: YutThrow, game: YutGameState, mine: Bool) -> String? {
        if t.throwsAgain, game.phase == .throwing { return YutNoticeText.throwAgain }
        if mine, game.turnSeat != practice?.mySeat { return YutNoticeText.wasted }
        return nil
    }

    /// 컴퓨터 차례면 한 걸음씩 둔다(이미 돌고 있으면 그대로).
    func resumePracticeBotIfNeeded() {
        guard botTask == nil, let session = practice, session.game.winnerSide == nil,
              session.game.turnSeat != session.mySeat else { return }
        let generation = resetGeneration
        botTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                try? await Task.sleep(for: .seconds(self.practiceDelaySeconds))
                guard !Task.isCancelled, generation == self.resetGeneration else { break }
                guard self.isWindowVisible || self.practiceDelaySeconds == 0 else { break }
                guard self.practiceBotStep() else { break }
            }
            self?.botTask = nil
        }
    }

    /// 컴퓨터 한 걸음. 더 둘 차례가 남았으면 true.
    @discardableResult
    package func practiceBotStep() -> Bool {
        guard var session = practice, session.game.winnerSide == nil, session.game.turnSeat != session.mySeat else { return false }
        switch session.game.phase {
        case .throwing:
            let t = YutThrow.fromRoll(practiceRoll())
            session.game.applyThrow(t)
        case .moving:
            guard let move = YutBot.choose(session.game),
                  let outcome = session.game.applyMove(result: move.result, piece: move.piece) else {
                session.game.pending = []
                session.game.throwsLeft = 0
                session.game.settleAfterAction()
                break
            }
            session.lastOutcome = YutMoveOutcomeSummary(side: outcome.side, from: outcome.from, to: outcome.move.to,
                                                        captured: outcome.move.captures.count, bonus: outcome.bonusThrow)
        case .finished:
            return false
        }
        practice = session
        return session.game.winnerSide == nil && session.game.turnSeat != session.mySeat
    }
}

#if DEBUG
extension YutStore {
    /// 데모 캡처 전용(1.0.26 새 판 화면 — 시뮬레이터를 손으로 누르지 않고 장면을 찍는다): 연습판을 주어진 상태로 연다. 컴퓨터는 움직이지 않는다.
    package func demoOpenPractice(_ game: YutGameState) {
        practiceDelaySeconds = 3_600
        startPractice()
        botTask?.cancel()
        botTask = nil
        practice?.game = game
    }
}
#endif
