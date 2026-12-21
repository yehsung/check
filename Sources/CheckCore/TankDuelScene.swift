import Foundation

// 아잉 탱크 1:1 — 판 위에 얹을 글 한 벌(맥 · 아이폰 같은 식). 판 그림 자체는 `TankDuelPicture`.
// 시계 · 맞힘 띠 · 3-2-1 · 결과 카드 값. 판이 서기 전 · 세션 없이 끝난 판은 그 판 씨앗의 맵을 깔아 배경으로 쓴다(두 기기 같은 맵).
package nonisolated struct TankDuelScene: Equatable, Sendable {
    package struct Result: Equatable, Sendable {
        package var outcome: TankDuelOutcome
        package var mine: Int64
        package var theirs: Int64
        package var reason: String
        package var footnote: String
        package var headline: String?
        package var theirsCaption: String
        package var scoreUnknown: Bool
        package var hidesScore: Bool

        package init(outcome: TankDuelOutcome, mine: Int64, theirs: Int64, reason: String, footnote: String, headline: String? = nil,
                     theirsCaption: String, scoreUnknown: Bool, hidesScore: Bool) {
            self.outcome = outcome
            self.mine = mine
            self.theirs = theirs
            self.reason = reason
            self.footnote = footnote
            self.headline = headline
            self.theirsCaption = theirsCaption
            self.scoreUnknown = scoreUnknown
            self.hidesScore = hidesScore
        }
    }

    package var picture: TankDuelPicture?
    package var clockText: String?
    package var pointText: String?
    package var countdownDigit: Int?
    package var result: Result?

    package init(picture: TankDuelPicture? = nil, clockText: String? = nil, pointText: String? = nil, countdownDigit: Int? = nil,
                 result: Result? = nil) {
        self.picture = picture
        self.clockText = clockText
        self.pointText = pointText
        self.countdownDigit = countdownDigit
        self.result = result
    }

    /// 판 중 시계와 같은 꼴('1:30').
    package static func clock(seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):\(s % 60 < 10 ? "0" : "")\(s % 60)"
    }
}

extension TankDuelStore {
    /// 지금 얹을 글 한 벌.
    package func scene(at now: TimeInterval) -> TankDuelScene {
        guard let match else { return TankDuelScene() }
        var scene = TankDuelScene()
        if let picture = picture(at: now) {
            scene.picture = picture
            scene.clockText = picture.hud.clockText
            scene.pointText = picture.point?.text
            scene.countdownDigit = picture.countdownDigit
        } else {
            scene.picture = previewPicture()
            scene.clockText = scoreUnknown || match.isFinished ? TankDuelText.unknownScore
                : TankDuelScene.clock(seconds: (match.rules?.engineRules ?? .standard).regulationTicks / TankConst.ticksPerSecond)
        }
        if match.isFinished {
            scene.pointText = nil
            scene.countdownDigit = nil
            let outcome = match.outcome ?? .draw
            let reason = TankDuelNoticeText.endReason(match.endReason, outcome: match.outcome, meReady: match.meReady,
                                                       opponentReady: match.opponentReady, stake: match.stake,
                                                       resignReason: match.endNote, rules: match.rules?.engineRules ?? .standard)
            let delta = match.rubyDelta ?? 0
            scene.result = TankDuelScene.Result(
                outcome: outcome, mine: match.myFinalGoals ?? myScore, theirs: match.theirFinalGoals ?? theirScore,
                reason: reason, footnote: TankDuelText.resultFootnote(isVoid: match.isVoid, stake: match.stake, delta: delta),
                headline: match.isVoid ? TankDuelText.voidHeadline : nil, theirsCaption: TankDuelText.opponentShort,
                scoreUnknown: scoreUnknown, hidesScore: match.endReason == .noShow || match.endReason == .slowLink)
        }
        return scene
    }

    /// 판이 서기 전 · 세션 없이 끝난 판의 배경 — 그 판 맵에 두 탱크를 처음 자리에 둔 그림.
    package func previewPicture() -> TankDuelPicture? {
        guard let match, let seat = match.seat else { return nil }
        let engine = TankDuelEngine(seed: UInt64(bitPattern: match.seed ?? 0), rules: match.rules?.engineRules ?? .standard)
        return TankDuelPicture(preview: engine, seat: seat)
    }
}
