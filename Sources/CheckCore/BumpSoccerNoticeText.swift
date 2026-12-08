// MARK: - 아잉 박치기 축구 — 끝 사유 · 결과 문구(코어 한 곳, RULES §2.13 · §3 · §5.4)
//
// 늘 **내 기준**으로 쓴다. 진단 어휘(세션 · 서버 상태 이름 · RPC)는 쓰지 않는다. 기권 · 끊김 · 준비 안 함 · 떠남은
// 길건너(`CrossyDuelNoticeText`) 글자 그대로, 판돈 0 판은 그룹 개편 공용 줄(`DuelGroupText`)을 따른다.
// 게임 이름은 23바이트라 Release 바이트 검사에 써도 된다(15바이트 이하 리터럴 소실 덫 위).

/// 서버 `end_reason` 어휘(NET §3.4 · RULES §2.13 — 하나로 맞춘 판).
package enum BumpSoccerEndReason: String, Sendable, CaseIterable {
    case goals
    case time
    case golden
    case resign
    case disconnect
    case noShow = "no_show"
    case abandoned
    case voidDispute = "void_dispute"
    case voidDesync = "void_desync"
    case voidNoFinal = "void_no_final"
    case voidStalled = "void_stalled"
    case voidCap = "void_cap"
    case voidInfra = "void_infra"
    case slowLink = "slow_link"
    case unknown

    /// 모르는 글자는 `unknown`(새 서버 어휘 → 빈 줄, 앱이 죽지 않게).
    package init(server: String?) {
        self = server.flatMap(BumpSoccerEndReason.init(rawValue:)) ?? .unknown
    }

    /// 엔진이 끝낸 까닭 → 서버 어휘.
    package init(_ finish: BumpSoccerFinish) {
        switch finish {
        case .goals: self = .goals
        case .time: self = .time
        case .golden: self = .golden
        }
    }

    /// 판이 무효가 되는 갈래(판돈 돌려받음 · 전적 없음).
    package var isVoid: Bool {
        switch self {
        case .voidDispute, .voidDesync, .voidNoFinal, .voidStalled, .voidCap, .voidInfra, .slowLink: return true
        default: return false
        }
    }
}

package enum BumpSoccerOutcome: String, Sendable, CaseIterable {
    case win
    case loss
    case draw
}

package enum BumpSoccerNoticeText {
    package static let gameName = "아잉 박치기 축구"
    /// 캔버스 머리 띠 왼쪽 알약(1:1).
    package static let duelChip = "1:1"
    /// 연습 결과 칩.
    package static let noRecord = "기록 없음"

    package static func levelName(_ level: BumpSoccerPracticeLevel) -> String {
        switch level {
        case .easy: return "쉬움"
        case .normal: return "보통"
        case .hard: return "어려움"
        }
    }

    /// 연습 머리 띠 알약 — '연습 · 보통'.
    package static func practiceChip(_ level: BumpSoccerPracticeLevel) -> String { "연습 · " + levelName(level) }

    /// 점수 줄 — 늘 나 먼저('나 3 : 2 상대').
    package static func scoreLine(mine: Int64, theirs: Int64) -> String { "나 \(mine) : \(theirs) 상대" }

    package static func headline(_ outcome: BumpSoccerOutcome) -> String {
        switch outcome {
        case .win: return "이겼어요"
        case .loss: return "졌어요"
        case .draw: return "비겼어요"
        }
    }

    /// 연습 결과 한 줄 — '이겼어요 · 3 : 1'(늘 내 골 먼저).
    package static func practiceResult(mine: Int64, theirs: Int64) -> String {
        let outcome: BumpSoccerOutcome = mine > theirs ? .win : mine < theirs ? .loss : .draw
        return headline(outcome) + " · \(mine) : \(theirs)"
    }

    /// 판돈 0 판의 무효 꼬리(RULES §2.13: '판이 무효가 됐어요 · 전적에 남지 않아요').
    package static let voidFreeTail = "전적에 남지 않아요"

    /// 판 시계 길이 글('60초') — 규칙 값(`liveTicks` ÷ 걸음 Hz)에서 만든다(12-07 K5). 나누어떨어지지 않으면 올림.
    package static func clockLength(_ rules: BumpSoccerRules) -> String {
        let hz = Int64(BumpSoccerConst.tickHz)
        return "\((rules.liveTicks + hz - 1) / hz)초"
    }

    /// 연장 길이 글('30초') — 규칙 값(`goldenTicks` ÷ 걸음 Hz). 나누어떨어지지 않으면 올림.
    package static func goldenLength(_ rules: BumpSoccerRules) -> String {
        let hz = Int64(BumpSoccerConst.tickHz)
        return "\((rules.goldenTicks + hz - 1) / hz)초"
    }

    /// 머리 소개 한 줄('60초 · 먼저 5골 · 같으면 연장 30초') — 고정 글자가 아니라 그 판 규칙 값에서 만든다(12-08 — 1:1 은 서버 판 행
    /// 값, 연습은 엔진 값). 서버가 판 행 규칙을 바꾼 날 머리 글과 끝 사유('60초 끝' · '먼저 5골')가 서로 다른 숫자를 말하지 않게.
    package static func rulesLine(_ rules: BumpSoccerRules) -> String {
        clockLength(rules) + " · 먼저 \(rules.winGoals)골 · 같으면 연장 " + goldenLength(rules)
    }

    /// 결과 카드 둘째 줄(**내 기준**). 사유를 모르면 빈 문자열.
    /// - Parameters:
    ///   - meReady / opponentReady: 끝난 state 의 준비 여부 — `no_show` 를 가른다(길건너와 같다).
    ///   - stake: 그 판 판돈. 0 이면 '돌려받았어요' 대신 판돈 0 문구.
    ///   - resignReason: 기권 사유(`lost_state` = 앱이 판 도중 다시 켜짐).
    ///   - rules: 그 판 규칙 — '60초 끝' · '먼저 5골' 의 숫자를 여기서 읽는다(12-07 K5 · 1:1 은 서버 판 행 값, 연습은 엔진 값).
    ///     모르면 1:1 본판 값.
    package static func endReason(
        _ reason: BumpSoccerEndReason?, outcome: BumpSoccerOutcome?, meReady: Bool? = nil, opponentReady: Bool? = nil,
        stake: Int? = nil, resignReason: String? = nil, rules: BumpSoccerRules = .duel
    ) -> String {
        guard let reason else { return "" }
        let free = (stake ?? 1) <= 0
        switch reason {
        case .goals:
            switch outcome {
            case .win: return "먼저 \(rules.winGoals)골을 넣었어요"
            case .loss: return "상대가 먼저 \(rules.winGoals)골을 넣었어요"
            case .draw, nil: return ""
            }
        case .time:
            switch outcome {
            case .win: return clockLength(rules) + " 끝 — 골이 더 많아요"
            case .loss: return clockLength(rules) + " 끝 — 상대 골이 더 많아요"
            case .draw, nil: return ""
            }
        case .golden:
            switch outcome {
            case .win: return "연장에서 먼저 넣었어요"
            case .loss: return "연장에서 상대가 먼저 넣었어요"
            case .draw, nil: return "연장에서도 골이 안 나 비겼어요"
            }
        case .resign:
            if outcome == .win { return "상대가 기권했어요" }
            return resignReason == "lost_state" ? "앱이 다시 켜져 이번 판은 졌어요" : "기권했어요"
        case .disconnect:
            switch outcome {
            case .win: return "상대 연결이 끊겼어요"
            case .loss: return "연결이 끊겨 이번 판은 졌어요"
            case .draw, nil: return "둘 다 연결이 끊겨 비겼어요"
            }
        case .noShow:
            switch (meReady ?? false, opponentReady ?? false) {
            case (true, false): return "상대가 준비하지 않아 " + DuelGroupText.refundLine(stake: stake)
            case (false, true):
                return "준비하지 않아 판이 열리지 않았어요 · "
                    + DuelGroupText.refundLine(stake: stake, paid: "판돈은 돌려받았어요")
            default: return "둘 다 준비하지 않아 " + DuelGroupText.refundLine(stake: stake)
            }
        case .abandoned:
            return outcome == .win ? "상대가 떠났어요" : "대결을 떠났어요"
        case .voidDispute, .voidDesync, .voidNoFinal, .voidStalled, .voidCap:
            return free ? "판이 무효가 됐어요 · " + voidFreeTail : "판이 무효가 되어 판돈을 돌려받았어요"
        case .voidInfra:
            return "서버 문제로 판이 무효가 됐어요 · " + (free ? voidFreeTail : "판돈을 돌려받았어요")
        case .slowLink:
            return free ? "연결이 느려 판을 시작하지 않았어요" : "연결이 느려 판을 시작하지 않았어요 · 판돈을 돌려받았어요"
        case .unknown:
            return ""
        }
    }
}
