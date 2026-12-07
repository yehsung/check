// MARK: - 아잉 탱크 — 상태 칸(HUD) 한 장 · 시작 카드 고르기 · 결과 글자(화면 공용 — 맥 · 다음 폰 판)
//
// 설계서 v0.2 §0(맥 배치: 놀 때 순위 칸을 접는 큰 판 — art-v6 `renders/mac-boxy.png` 꼴) · v0.1 §6(시작 · 판 깸 · 결과 화면).
// 엔진 상태(`TankEngine`)에서 **화면에 보이는 값만** 뽑은 값 타입이다. 같으면 같은 그림이라 화면은 이 값이 바뀔 때만
// 상태 칸을 다시 그린다(판 시간은 0.1초 단위 — 60틱마다가 아니라 6틱마다 바뀐다).

/// 상태 칸 한 장(N번째 판 · 할 일 한 줄 · 남은 동료 · 목숨 · 포탄 · 지뢰 · 이 판 시간).
package struct TankHUD: Equatable, Sendable {
    /// 지뢰 칸의 모습.
    package enum Mine: Equatable, Sendable {
        /// 놓을 수 있다.
        case ready
        /// 째깍 중 — 남은 틱(마지막 1초면 빨리 깜빡).
        case ticking(left: Int)
    }

    package var phase: TankPhase
    package var stage: Int
    /// 판 시작 화면의 할 일 한 줄(지도 정의 그대로).
    package var line: String
    /// 지도에 처음부터 있던 동료(부하 빼고) — 살아 있으면 참. 순서 = 적 번호.
    package var mates: [Bool]
    package var lives: Int
    /// 지금 더 쏠 수 있는 포탄 수(동시 4 − 살아 있는 내 포탄).
    package var shellsLeft: Int
    package var mine: Mine
    /// 이 판 시간(0.1초). 판 소개 동안은 0.
    package var stageDeciseconds: Int
    /// 시간 끝 30초 전(150초)부터 참.
    package var timeWarning: Bool
    /// 지금까지 깬 판(점수의 앞자리).
    package var cleared: Int
    package var score: Int

    /// 판이 도는 중인가(시작 카드 · 결과 카드가 아니다 — 판 소개 · 판 깸 · 맞음 · 끝 연출 포함).
    package var isRunning: Bool { phase != .ready && phase != .result }

    package init(engine e: TankEngine) {
        phase = e.phase
        cleared = e.cleared
        score = e.score
        lives = e.lives
        if e.phase == .ready || e.tanks.isEmpty {
            // 시작 카드: 판을 아직 안 깔았다 — 고른 시작 판의 지도에서 동료 수를 센다.
            let def = e.stageDef(e.stage)
            stage = e.stage
            line = def.line
            mates = Array(repeating: true, count: def.parse()?.enemies.count ?? 0)
            shellsLeft = TankConst.meMaxShells
            mine = .ready
            stageDeciseconds = 0
            timeWarning = false
            return
        }
        stage = e.stage
        line = e.stageDef(e.stage).line
        mates = e.tanks.dropFirst().filter { !$0.minion }.map(\.alive)
        let live = e.shells.filter { !$0.dead && $0.owner == 0 }.count
        shellsLeft = max(0, TankConst.meMaxShells - live)
        if let m = e.mines.first(where: { !$0.dead && $0.owner == 0 }) {
            mine = .ticking(left: max(0, m.fuse))
        } else {
            mine = .ready
        }
        stageDeciseconds = e.phase == .intro ? 0 : e.stageTick / 6
        timeWarning = e.phase == .playing && e.stageTick >= TankConst.timeWarnFrom
    }

    /// 아직 시작 안 한 놀이 한 장(시작 판 `stage`).
    package static func ready(stage: Int) -> TankHUD { TankHUD(engine: TankEngine(seed: 0, startStage: stage)) }

    /// 남은 동료 수.
    package var matesLeft: Int { mates.filter { $0 }.count }
}

/// 시작 · 다시 카드의 고르기(설계서 §6 — [처음부터] [N번째 판부터], 열린 자리가 있을 때만 둘째, 기본은 이어하기).
package enum TankStartChoice {
    /// 열린 이어하기 자리(1 · 6 · 11 · 16)를 저장값에서 읽는다 — 모르는 값은 1(처음부터).
    package static func checkpoint(stored: Int) -> Int {
        TankStages.checkpoints.contains(stored) ? stored : 1
    }

    /// 다음 판을 어디서 시작하나. 클릭이 카드의 단추 칸에 들었으면 그 단추, 아니면(스페이스 · 카드 밖 클릭) **기본 = 이어하기**.
    /// - Parameters:
    ///   - hit: 클릭이 든 단추(nil = 단추 밖 · 스페이스).
    ///   - checkpoint: 열린 자리(1 이면 이어하기 단추가 없다).
    package static func startStage(hit: Button?, checkpoint: Int) -> Int {
        let open = self.checkpoint(stored: checkpoint)
        switch hit {
        case .fromStart: return 1
        case .fromCheckpoint: return open
        case nil: return open
        }
    }

    /// 카드 단추.
    package enum Button: Equatable, Sendable {
        case fromStart
        case fromCheckpoint
    }

    /// 단추 글자.
    package static let fromStartTitle = "처음부터"
    package static func checkpointTitle(_ stage: Int) -> String { "\(stage)번째 판부터" }
}

/// 결과 카드 글자(설계서 §6 — '13번째 판까지' · '11~13번째 1:23.4 · 신기록!' · '20번째 판까지 · 다 깼어요!').
package enum TankResultText {
    /// 제목. 0 판이면 '깬 판 없음'.
    package static func title(score: Int) -> String {
        let d = TankConst.decode(score: score)
        guard d.stage > 0 else { return "깬 판 없음" }
        return "\(d.stage)번째 판까지"
    }

    /// 묶음 글자 — '11~13번째 1:23.4'(묶음 첫 판만 깼으면 '11번째 0:41.2').
    package static func groupLine(score: Int) -> String? {
        let d = TankConst.decode(score: score)
        guard d.stage > 0 else { return nil }
        let first = ((d.stage - 1) / 5) * 5 + 1
        let range = first == d.stage ? "\(d.stage)번째" : "\(first)~\(d.stage)번째"
        return range + " " + TankScoreText.clock(deciseconds: d.deciseconds)
    }

    /// 부제 — 묶음 글자 + (다 깸 · 신기록 · 최고). `bestAtStart` = 이 놀이를 시작할 때의 최고(끝난 판이 올라가면 최고가
    /// 그 점수로 바뀌므로 지금 최고와 재면 언제나 '최고 …' 가 된다).
    package static func subtitle(score: Int, bestAtStart: Int) -> String {
        guard let group = groupLine(score: score) else {
            return bestAtStart > 0 ? "최고 " + TankScoreText.score(bestAtStart) : "포탄은 벽에 한 번 튕겨요"
        }
        if TankConst.decode(score: score).stage >= TankConst.lastStage { return group + " · 다 깼어요!" }
        if score > bestAtStart { return group + " · 신기록!" }
        return group + " · 최고 " + TankScoreText.stageName(TankConst.decode(score: bestAtStart).stage)
    }

    /// 신기록인가(부제 강조색).
    package static func isRecord(score: Int, bestAtStart: Int) -> Bool { score > 0 && score > bestAtStart }
}
