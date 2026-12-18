#if DEBUG
import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI

/// 데모 스크린샷 라우트 `games/tank-duel…`(아잉 탱크 1:1 — 폰 1.0.27 · 대표 #d_9zA8ZJo71ygK)를 **값으로 푼 것**(DEBUG 전용).
/// 왜 `Demo/` 안이고 파일 통째가 `#if DEBUG` 인가는 `MobileDemoTetrisRoute` 머리말과 같다.
///
/// 출시 전 실제 화면 결재(상시 규칙 — 세 기기 · 두 모드)를 시뮬레이터 캡처로 찍으려고 만든 길이다. 화면을 손으로 누르지 않는다(합성 입력 금지).
///
/// | 라우트                   | 화면                                                                                         |
/// | ------------------------ | -------------------------------------------------------------------------------------------- |
/// | `games/tank-duel`        | 로비 — 픽스처 `Fixtures/games/_games-tank-duel/`(문 열림 · 받은 신청 하나 · 사람 셋 · 전적)       |
/// | `games/tank-duel/match`  | 판 진행 — 기기 안에서 두 컴퓨터가 겨루는 판을 **실제 판 화면 몸통**(`GamesTankDuelMatchColumn`)으로 그린다 |
/// | `games/tank-duel/result` | 결과 — 같은 판을 끝까지 돌린 결과 카드(결과 단추 둘)                                             |
///
/// 판 진행 · 결과는 서버 · 상대 기기 없이 선다(되감기 입력 채널을 흉내 내지 않는다 — 판 화면이 읽는 값 한 벌 `GamesTankDuelMatchModel` 을
/// 코어 엔진 · 컴퓨터(`TankDuelTrialBot`)로 바로 채운다). 진짜 판과 다른 점은 '상대'가 컴퓨터라는 것뿐이고, 그리는 함수는 같다.
///
/// 실행:
/// ```
/// xcrun simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute games/tank-duel/match
/// ```
package struct MobileDemoTankDuelRoute: Hashable, Sendable {
    package enum Scene: String, Hashable, Sendable, CaseIterable {
        case lobby = "games/tank-duel"
        case match = "games/tank-duel/match"
        case result = "games/tank-duel/result"
    }

    package let scene: Scene

    /// 라우트 글자 → 값. 탱크 1:1 라우트가 아니면 nil(빈 칸 · 앞뒤 슬래시 · 대문자는 다듬는다 — 다른 데모 라우트와 같은 규약).
    package init?(demoRoute raw: String) {
        let path = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        guard let scene = Scene(rawValue: path) else { return nil }
        self.scene = scene
    }

    /// 로비 대신 기기 안 판을 그리는가.
    package var showsBoard: Bool { scene != .lobby }
}

/// 기기 안 판 — 두 컴퓨터가 겨룬다(나 = 자리 0 · 왼쪽). 판이 끝나면 2초 뒤 새 판(판 진행 장면) · 결과 장면은 처음부터 끝난 판.
@MainActor
final class GamesTankDuelDemoBoard {
    static let seed: UInt64 = 0x7A4E_2026_1218
    private(set) var engine: TankDuelEngine
    private var bots: [TankDuelTrialBot]
    private var round: UInt64 = 0
    private var last: Date?
    private var acc: Double = 0
    private var finishedAt: Date?
    let finishedOnly: Bool

    init(finishedOnly: Bool) {
        self.finishedOnly = finishedOnly
        (engine, bots) = Self.fresh(seed: Self.seed)
        if finishedOnly {
            // 결과 장면: 끝까지 돌린다(상한 = 본 시간 + 연장 + 여유 — 엔진이 늘 그 안에 끝낸다).
            var guardTicks = engine.rules.regulationTicks + engine.rules.overtimeTicks + 60 * 30
            while !engine.isFinished, guardTicks > 0 { stepOnce(); guardTicks -= 1 }
        } else {
            // 판 진행 장면: 시작 연출(3-2-1)을 건너 판 한가운데서 찍히게 몇 초 앞서 돌린다.
            for _ in 0..<(engine.rules.startIntroTicks + 60 * 6) where !engine.isFinished { stepOnce() }
        }
    }

    private static func fresh(seed: UInt64) -> (TankDuelEngine, [TankDuelTrialBot]) {
        let engine = TankDuelEngine(seed: seed, rules: .standard)
        return (engine, [TankDuelTrialBot(slot: 0, seed: seed &+ 1, level: .normal), TankDuelTrialBot(slot: 1, seed: seed &+ 2, level: .normal)])
    }

    private func stepOnce() {
        var a = bots[0]
        var b = bots[1]
        let ia = a.input(engine)
        let ib = b.input(engine)
        bots = [a, b]
        engine.step(ia, ib)
    }

    /// 지금 시각까지 판을 민다(1/60초 걸음 · 한 번에 최대 0.05초 — 시험판 `TankDuelTrial.step` 과 같은 상한).
    func advance(to date: Date) {
        guard !finishedOnly else { return }
        defer { last = date }
        guard let last else { return }
        if engine.isFinished {
            if finishedAt == nil { finishedAt = date }
            if let finishedAt, date.timeIntervalSince(finishedAt) > 2 {
                round &+= 1
                (engine, bots) = Self.fresh(seed: Self.seed &+ round &* 7)
                self.finishedAt = nil
                acc = 0
            }
            return
        }
        acc += min(max(date.timeIntervalSince(last), 0), 0.05) * Double(TankConst.ticksPerSecond)
        while acc >= 1, !engine.isFinished {
            stepOnce()
            acc -= 1
        }
    }

    /// 판 화면이 읽는 값 한 벌(`GamesTankDuelMatchModel.duel` 과 같은 칸 · 같은 글).
    func model(myCharacter: String?) -> GamesTankDuelMatchModel {
        let seat = TankDuelSeat(side: 0)
        let picture = TankDuelPicture(preview: engine, seat: seat)
        var scene = TankDuelScene(picture: picture, clockText: picture.hud.clockText)
        let mine = Int64(engine.scores[0])
        let theirs = Int64(engine.scores[1])
        let controls: GamesTankDuelMatchModel.Controls
        if finishedOnly, let result = engine.result {
            let outcome: TankDuelOutcome = result.winner == nil ? .draw : (result.winner == 0 ? .win : .loss)
            scene.clockText = nil
            scene.result = TankDuelScene.Result(
                outcome: outcome, mine: mine, theirs: theirs,
                reason: TankDuelNoticeText.endReason(TankDuelEndReason(result.end), outcome: outcome, meReady: true, opponentReady: true,
                                                     stake: 0, rules: engine.rules),
                footnote: TankDuelText.resultFootnote(isVoid: false, stake: 0, delta: 0), headline: nil,
                theirsCaption: TankDuelText.opponentShort, scoreUnknown: false, hidesScore: false)
            controls = .result(primary: GamesSoccerText.rematch(stake: 0), secondary: TankDuelText.backToLobby, unlocked: true,
                               primaryEnabled: true)
        } else {
            controls = .sticks(enabled: true)
        }
        let left = GamesTankDuelMatchModel.Person(name: GamesSoccerText.nameWithDevice(TankDuelText.me, platform: "ios"),
                                                  characterID: myCharacter, isMe: true, trouble: nil)
        let right = GamesTankDuelMatchModel.Person(name: GamesSoccerText.nameWithDevice("별사탕", platform: "android"),
                                                   characterID: AingCharacterArt.resolvedID(nil), isMe: false, trouble: nil)
        return GamesTankDuelMatchModel(left: left, right: right, myScore: mine, theirScore: theirs, scene: scene, controls: controls,
                                       footer: GamesSoccerText.stakeFooter(0), cover: .none)
    }
}

#if os(iOS)
/// 데모 판 화면 — 겉(스크롤 · 탭 막대 숨김 · 뒤로 가기 숨김 · 기권 단추)은 `GamesTankDuelMatchScreen` 과 같다.
struct GamesTankDuelDemoMatchScreen: View {
    let store: GamesStore
    let scene: MobileDemoTankDuelRoute.Scene
    @State private var board: GamesTankDuelDemoBoard

    init(store: GamesStore, scene: MobileDemoTankDuelRoute.Scene) {
        self.store = store
        self.scene = scene
        _board = State(initialValue: GamesTankDuelDemoBoard(finishedOnly: scene != .match))
    }

    var body: some View {
        let live = scene == .match
        GeometryReader { geo in
            ScrollView {
                TimelineView(.animation(minimumInterval: live ? nil : 0.5, paused: !live)) { context in
                    let _ = board.advance(to: context.date)
                    GamesTankDuelMatchColumn(model: board.model(myCharacter: myCharacter), sprites: GamesTankArt.shared.sprites(),
                                             screenWidth: geo.size.width)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDisabled(live)
        }
        .hidesTabBar(for: .miniGamePlay)
        .navigationBarBackButtonHidden(live)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if live {
                    Button(TankDuelText.resign) {}
                        .foregroundStyle(MobileTheme.danger)
                }
            }
        }
    }

    private var myCharacter: String? {
        guard let me = store.context.links.me, me.equippedLoaded else { return nil }
        return me.equippedCharacterID
    }
}
#endif
#endif
