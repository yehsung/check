// MARK: - 아잉 탱크 1:1 — 판 화면 위 띠 한 장(정보 덜기 규칙 #r_eoxzJ: '나 2 : 3 상대' · 남은 시간 · 연장 표시뿐)
//
// 엔진(`TankDuelEngine`)에서 화면에 보이는 값만 뽑은 값 타입. 같으면 같은 그림이라 화면은 이 값이 바뀔 때만 띠를 다시 그린다
// (남은 시간은 초 단위 — 60틱마다 바뀐다). 포탄 남은 수 · 지뢰는 내 탱크 옆 작은 점 둘로만 그린다(`shellsLeft` · `mineReady`).
// 글자는 짧고 쉬운 한국어. 할 일 문장 · 판 이름 · 지도 이름은 두지 않는다.

package struct TankDuelHUD: Equatable, Sendable {
    package enum Outcome: Equatable, Sendable { case win, lose, draw }

    package var phase: TankDuelPhase
    package var mySlot: Int
    package var myScore: Int
    package var theirScore: Int
    /// 지금 시간 칸에서 남은 초(올림). 멈춤 동안은 멈춘 값.
    package var secondsLeft: Int
    package var overtime: Bool
    /// 지금 더 쏠 수 있는 포탄 수(동시 상한 − 살아 있는 내 포탄).
    package var shellsLeft: Int
    /// 쏜 뒤 다음 발을 채우는 중(1초). 점을 흐리게 그린다.
    package var reloading: Bool
    /// 지뢰를 놓을 수 있나(내 지뢰가 판에 없음).
    package var mineReady: Bool
    /// 판 가운데 큰 글자(세기 · 1점 · 맞음 · 연장 · 결과). nil = 없음.
    package var banner: String?
    package var outcome: Outcome?
    /// 결과 아래 한 줄(끝난 까닭).
    package var resultLine: String?

    package init(engine e: TankDuelEngine, mySlot: Int) {
        let me = mySlot == 1 ? 1 : 0
        phase = e.phase
        self.mySlot = me
        myScore = e.scores[me]
        theirScore = e.scores[1 - me]
        secondsLeft = (e.ticksLeft + TankConst.ticksPerSecond - 1) / TankConst.ticksPerSecond
        overtime = e.overtime
        shellsLeft = max(0, e.rules.maxShells - e.ownShells(me))
        reloading = e.tanks[me].cool > 0
        mineReady = !e.mines.contains { !$0.dead && $0.owner == me }
        outcome = nil
        resultLine = nil
        banner = nil
        switch e.phase {
        case .intro:
            switch e.intro {
            case .start: banner = "\((e.phaseLeft + TankConst.ticksPerSecond - 1) / TankConst.ticksPerSecond)"
            case .respawn: banner = nil
            case .overtime: banner = "연장 \(e.rules.overtimeTicks / TankConst.ticksPerSecond)초 · 먼저 맞히면 이겨요"
            }
        case .playing:
            banner = nil
        case .point:
            banner = Self.pointText(e.lastPoint, me: me)
        case .finished:
            if let r = e.result {
                outcome = r.winner == nil ? .draw : (r.winner == me ? .win : .lose)
                banner = outcome == .win ? "이겼어요" : outcome == .lose ? "졌어요" : "비겼어요"
                resultLine = Self.endText(r, me: me, rules: e.rules)
            }
        }
    }

    /// '나 2 : 3 상대'.
    package var scoreText: String { "나 \(myScore) : \(theirScore) 상대" }

    /// '1:05' · 연장이면 '연장 0:12'.
    package var clockText: String {
        let s = max(0, secondsLeft)
        let t = "\(s / 60):\(s % 60 < 10 ? "0" : "")\(s % 60)"
        return overtime ? "연장 \(t)" : t
    }

    package static func pointText(_ p: TankDuelPoint?, me: Int) -> String? {
        guard let p else { return nil }
        guard let scorer = p.scorer else { return "같이 맞았어요 · 점수 없음" }
        let them = 1 - me
        if scorer == me {
            guard p.selfInflicted[them] else { return "맞혔어요 · 1점" }
            return p.selfMine[them] ? "상대가 자기 지뢰에 맞았어요 · 1점" : "상대가 자기 탄에 맞았어요 · 1점"
        }
        guard p.selfInflicted[me] else { return "맞았어요" }
        return p.selfMine[me] ? "내 지뢰에 맞았어요" : "내 탄에 맞았어요"
    }

    static func endText(_ r: TankDuelResult, me: Int, rules: TankDuelRules) -> String {
        let score = "\(r.scores[me]) : \(r.scores[1 - me])"
        switch r.end {
        case .target: return "\(rules.targetScore)점 먼저 · \(score)"
        case .time: return "시간 끝 · \(score)"
        case .golden: return r.winner == me ? "연장에서 먼저 맞혔어요" : "연장에서 먼저 맞았어요"
        case .draw: return "연장도 0점이라 비겼어요"
        case .resign: return r.winner == me ? "상대가 그만뒀어요" : "그만뒀어요"
        }
    }
}
