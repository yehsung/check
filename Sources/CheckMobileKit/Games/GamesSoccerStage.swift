import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI

// MARK: - 아잉 박치기 축구 — 폰 판 화면 몸통(연습 · 1:1 같은 꼴 · RULES §5.3)
//
//   (캐릭터 36) ● 콩이 · 아이폰          맥 · 두부 ● (캐릭터 36)    사람 줄 52
//   ┌──────── 판 캔버스 (폭 − 32) × 302/292 ────────┐           (머리 띠 · 점수 · 시계는 캔버스 안)
//   └───────────────────────────────────────────────┘
//   [ ◀ ] [ ▶ ]                       [ 점프 ] [ 차기 ]          단추 줄 58 — 결과면 [다시 …] [로비로] 로 바꿔 낀다(뜬 뒤 1초 잠금)
//   판돈 5 · 이기면 +5   /   연습 · 기록 없음  [그만하기]          아래 줄 34(1:1 판돈 0 이면 숨김)
//
// ── 플랫폼 ────────────────────────────────────────────────────────────────────────────────
// `#if os(iOS)` 가 **없다** — macOS `swift test` 가 이 몸통을 `ImageRenderer` 로 굽고 픽셀을 잰다(`V1024SoccerRenderTests`).
// `MobileTheme`(iOS 층)을 읽지 않고 `MobileThemePalette` 짝을 지금 모드 색으로 바꿔 쓴다. 어두운 · 밝은 모드는 색 · 질감만 다르고
// 요소 · 위치 · 순서 · 글은 같다(대표 상시 규칙).

package enum GamesSoccerLayout {
    package static let sideMargin: CGFloat = 16
    package static let topGap: CGFloat = 4
    package static let peopleRowHeight: CGFloat = 52
    package static let canvasGap: CGFloat = 8
    package static let buttonGap: CGFloat = 12
    package static let buttonRowHeight: CGFloat = 58
    package static let footerGap: CGFloat = 14
    package static let footerHeight: CGFloat = 34
    package static let faceSize: CGFloat = 36
    package static let moveButtonWidth: CGFloat = 64
    package static let actionButtonWidth: CGFloat = 78
    package static let buttonRadius: CGFloat = 16
    package static let canvasRadius: CGFloat = 18

    /// 판 캔버스(폭 − 32 · 논리 판 비 302/292).
    package static func canvasSize(screenWidth: CGFloat) -> CGSize {
        let w = max(0, screenWidth - sideMargin * 2)
        return CGSize(width: w, height: (w * GamesSoccerPainter.logicalSize.height / GamesSoccerPainter.logicalSize.width).rounded())
    }

    /// 몸통 높이(내비 막대 아래 — 아래 줄 포함). SE(375) = 4 + 52 + 8 + 355 + 12 + 58 + 14 + 34 = 537 → 상태 20 + 내비 44 더해 601.
    package static func columnHeight(screenWidth: CGFloat) -> CGFloat {
        topGap + peopleRowHeight + canvasGap + canvasSize(screenWidth: screenWidth).height + buttonGap + buttonRowHeight
            + footerGap + footerHeight
    }
}

package enum GamesSoccerPalette {
    package static func color(_ pair: MobileThemePalette.Pair, _ scheme: ColorScheme) -> Color {
        let rgb = scheme == .dark ? pair.dark : pair.light
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: rgb.alpha)
    }
}

// MARK: - 한 장의 값

/// 판 화면 한 장의 값(연습 · 1:1 같은 꼴). 화면 함수(`practice` · `duel`)가 만들고, 시험도 같은 함수로 만든다.
package struct GamesSoccerMatchModel {
    package struct Person: Equatable {
        package var name: String
        /// 착용 캐릭터 id(얼굴 규칙 — 판 중 사람 카드는 캐릭터 · 무표정). nil 이고 `face` 도 없으면 아잉.
        package var characterID: String?
        /// 그림을 바로 줄 때(컴퓨터 = 살구 아잉).
        package var face: CGImage?
        package var isMe: Bool
        /// 문제가 있을 때만(노랑 '연결 느림' · 빨강 '연결 끊김' — 좋을 때는 기기 글자만).
        package var trouble: String?

        package static func == (a: Person, b: Person) -> Bool {
            a.name == b.name && a.characterID == b.characterID && (a.face == nil) == (b.face == nil) && a.isMe == b.isMe
                && a.trouble == b.trouble
        }
    }

    package enum Controls: Equatable {
        /// 조작 단추 넷. `enabled` 거짓 = 흐리게(준비 · 느린 연결 · 결과 기다림 — 누름은 코어가 버린다).
        case buttons(enabled: Bool)
        /// 결과 뒤 두 단추(뜬 뒤 1초 잠금). `primaryEnabled` 거짓 = 다시 신청할 상대가 없다.
        case result(primary: String, secondary: String, unlocked: Bool, primaryEnabled: Bool)
    }

    package enum Footer: Equatable {
        case stake(String)
        case practice(String, quit: String)
    }

    package enum Cover: Equatable {
        case none
        case waiting(line: String, subline: String?)
        /// `rttLine` = 머리 오른쪽 왕복 글(잰 값이면 '왕복 420ms' · 메아리가 한 번도 없었으면 '응답이 없어요' · 모르면 nil — 12-08).
        case slow(rttLine: String?, opponent: String?, answered: String?, deadlineSeconds: Int?)
        case curtain(mine: Bool, seconds: Int, score: String)
        case hint
        case resultChecking
        case paused
    }

    package var left: Person
    package var right: Person
    package var scene: GamesSoccerScene
    package var controls: Controls
    package var footer: Footer?
    package var cover: Cover
    /// 골 햅틱 방아쇠(넣을 때 · 먹을 때 — 확정 뒤에만).
    package var goalSerial: Int

    package init(left: Person, right: Person, scene: GamesSoccerScene, controls: Controls, footer: Footer?, cover: Cover,
                 goalSerial: Int = 0) {
        self.left = left
        self.right = right
        self.scene = scene
        self.controls = controls
        self.footer = footer
        self.cover = cover
        self.goalSerial = goalSerial
    }

    // MARK: 연습

    /// 연습 한 장. 판이 없으면 nil(로비).
    @MainActor
    package static func practice(_ model: GamesSoccerPracticeModel, players: GamesSoccerPlayers, myName: String,
                                 myCharacter: String?) -> GamesSoccerMatchModel? {
        guard let run = model.run, var scene = model.scene else { return nil }
        if model.phase == .paused { scene.showsMeMarker = false }
        let left = Person(name: GamesSoccerText.nameWithDevice(myName, platform: "ios"), characterID: myCharacter, isMe: true)
        let right = Person(name: GamesSoccerText.cpuLine(run.level), characterID: nil, face: players.opponent, isMe: false)
        let controls: Controls = model.phase == .finished
            ? .result(primary: BumpSoccerPracticeText.again, secondary: BumpSoccerPracticeText.toLobby,
                      unlocked: model.resultUnlocked, primaryEnabled: true)
            : .buttons(enabled: model.phase == .playing)
        return GamesSoccerMatchModel(left: left, right: right, scene: scene, controls: controls,
                                     footer: .practice(BumpSoccerPracticeText.headerChip, quit: BumpSoccerPracticeText.quit),
                                     cover: model.phase == .paused ? .paused : .none, goalSerial: model.goalSerial)
    }

    // MARK: 1:1

    /// 지금 그릴 장면(맥 `BumpSoccerDuelStage.scene` 과 같은 식 + 12-07 K5 '—' 점수판).
    @MainActor
    package static func duelScene(store: BumpSoccerDuelStore, now: TimeInterval) -> GamesSoccerScene {
        guard let match = store.match else { return GamesSoccerScene(backdrop: .dusk, pose: GamesSoccerScene.kickoffPose) }
        var scene: GamesSoccerScene
        if let picture = store.picture(at: now) {
            scene = GamesSoccerScene(duel: picture, opponentName: match.opponentName)
        } else {
            scene = GamesSoccerScene(backdrop: match.backdrop, pose: GamesSoccerScene.kickoffPose)
            scene.chipText = BumpSoccerNoticeText.duelChip
            scene.phase = .live
            // 판이 서기 전 시계 = 그 판 규칙의 판 시간(12-08 · 맥 d1404e8c 와 같다 — 늘 '1:00' 이었다). 로비 머리 글(`rulesLine`)과 같은
            // 판 행 규칙 값에서, 킥오프 엔진이 걸음 0 에 보일 시계 그대로 — 서버가 판 시간을 바꾸면 두 숫자가 같이 바뀐다.
            scene.clockText = GamesSoccerScene.clock(seconds: Self.kickoffSecondsLeft(match.rules?.engineRules ?? .duel), golden: false)
            if store.scoreUnknown {
                // 판은 시작됐는데 이 실행에 판 세션이 없다(내 최종 보고 뒤 다시 켬 · 판 도중 다시 켜 기권 답 기다림 · 다른 기기 판):
                // 0:0 · 1:00 은 틀린 말이다 → '—'. 판정은 코어 한 곳(`scoreUnknown` — 맥 `BumpSoccerDuelStage.scene` 과 같은 값).
                scene.scoreUnknown = true
                scene.clockText = BumpSoccerDuelText.unknownScore
            } else if match.isFinished, match.startAtServerMs != nil, let mine = match.myFinalGoals, let theirs = match.theirFinalGoals {
                // 세션 없이 받은 결과(다시 켠 앱 · 다른 기기 판) — 점수판은 서버 점수, 남은 시간은 모른다(맥과 같다).
                scene.myGoals = mine
                scene.theirGoals = theirs
                scene.clockText = BumpSoccerDuelText.unknownScore
            }
        }
        if match.isFinished {
            scene.goal = nil
            scene.goldenSince = nil
            scene.countdownDigit = nil
            scene.showsMeMarker = false
            let outcome = match.outcome ?? .draw
            // '60초 끝' · '먼저 5골' 의 숫자는 그 판 규칙 값(서버 판 행)에서(12-07 K5 · RULES §2.13 — 맥과 같은 인자).
            let reason = BumpSoccerNoticeText.endReason(match.endReason, outcome: match.outcome, meReady: match.meReady,
                                                         opponentReady: match.opponentReady, stake: match.stake,
                                                         resignReason: match.endNote, rules: match.rules?.engineRules ?? .duel)
            let mine = match.myFinalGoals ?? store.myGoals
            let theirs = match.theirFinalGoals ?? store.theirGoals
            let footnote = BumpSoccerDuelText.resultFootnote(isVoid: match.isVoid, stake: match.stake, delta: match.rubyDelta ?? 0)
            var result = GamesSoccerScene.Result(outcome: outcome, mine: mine, theirs: theirs, reason: reason, footnote: footnote,
                                                 headline: match.isVoid ? BumpSoccerDuelText.voidHeadline : nil,
                                                 theirsCaption: BumpSoccerDuelText.opponentShort)
            // 판이 열리지 않은 끝(준비 안 함 · 느린 연결)은 점수 줄을 숨긴다(RULES §2.13 '준비 안 함이면 점수 줄을 숨긴다' · §5.4
            // '판이 열리지 않음') — 0 : 0 은 둔 적 없는 판의 점수다.
            result.hidesScore = Self.hidesScore(match.endReason)
            // 서버 점수 없는 끝(기권 · 무효 · 자리 비움)을 세션 없이 받았다 — 결과 카드 점수도 '—'(맥과 같은 코어 값).
            result.scoreUnknown = store.scoreUnknown
            scene.result = result
        }
        return scene
    }

    /// 결과 카드 점수 줄을 숨기는 끝 — 판이 열리지 않았다(준비 안 함 `no_show` · 느린 연결 `slow_link`).
    package static func hidesScore(_ reason: BumpSoccerEndReason?) -> Bool {
        reason == .noShow || reason == .slowLink
    }

    /// 그 규칙으로 막 선 판(걸음 0)의 남은 초 — 판 중 시계와 같은 셈(올림 · 맥 `kickoffSecondsLeft` 와 같다).
    package static func kickoffSecondsLeft(_ rules: BumpSoccerRules) -> Int64 { BumpSoccerGame(rules: rules).secondsLeft }

    /// 1:1 한 장. 판이 없으면 nil(로비).
    @MainActor
    package static func duel(store: BumpSoccerDuelStore, now: TimeInterval, myName: String, myCharacter: String?,
                             goalSerial: Int = 0) -> GamesSoccerMatchModel? {
        guard let match = store.match else { return nil }
        let screen = store.screen(at: now)
        let scene = duelScene(store: store, now: now)
        var myTrouble: String?
        var theirTrouble: String?
        if screen == .playing || screen == .countdown, store.waitLevel == .curtain {
            if store.curtainIsMine { myTrouble = GamesSoccerText.disconnected } else { theirTrouble = GamesSoccerText.disconnected }
        } else if screen == .slowLink {
            myTrouble = GamesSoccerText.slow
        }
        let left = Person(name: GamesSoccerText.nameWithDevice(myName, platform: "ios"), characterID: myCharacter, isMe: true,
                          trouble: myTrouble)
        let right = Person(name: GamesSoccerText.nameWithDevice(match.opponentName, platform: match.opponentPlatform),
                           characterID: match.opponentCharacter ?? AingCharacterArt.resolvedID(nil), isMe: false, trouble: theirTrouble)
        let controls: Controls
        if match.isFinished {
            controls = .result(primary: GamesSoccerText.rematch(stake: match.stake), secondary: BumpSoccerDuelText.backToLobby,
                               unlocked: store.resultUnlocked, primaryEnabled: !match.opponentID.isEmpty && !match.otherDevice)
        } else {
            controls = .buttons(enabled: store.takesKeys)
        }
        let cover: Cover
        switch screen {
        case .lobby, .finished:
            cover = .none
        case .waiting:
            cover = .waiting(line: BumpSoccerDuelText.waitingLine(match), subline: BumpSoccerDuelText.waitingSubline(match))
        case .slowLink:
            let slow = match.slowLink
            let answered: String?
            if slow?.me == "no" || store.slowAnswer == false {
                answered = BumpSoccerDuelText.slowQuit
            } else if slow?.me != nil || store.slowAnswer != nil {
                answered = BumpSoccerDuelText.slowMineContinued
            } else {
                answered = nil
            }
            let opponent: String = switch slow?.opponent {
            case "ok": BumpSoccerDuelText.slowOpponentContinued
            case "no": BumpSoccerDuelText.slowOpponentQuit
            default: BumpSoccerDuelText.slowOpponentPicking
            }
            let left = slow?.deadlineMs.map { Int((($0 - store.estimatedServerNowMs) / 1000).rounded(.up)) }
            // 잰 왕복이 있을 때만 'ms' · 메아리가 한 번도 없었으면(8000 — 잰 값이 아니다) '응답이 없어요'(12-08 · 맥과 같은 코어 글).
            cover = .slow(rttLine: BumpSoccerDuelText.slowRTTLine(slow?.rttMs ?? store.readyRTTMs), opponent: opponent, answered: answered,
                          deadlineSeconds: left)
        case .countdown, .playing:
            if store.waitLevel == .curtain {
                cover = .curtain(mine: store.curtainIsMine, seconds: store.curtainSeconds(at: now),
                                 score: "\(store.myGoals) : \(store.theirGoals)")
            } else if store.finalSent || match.meFinalSent {
                cover = .resultChecking
            } else if store.waitLevel == .hint {
                cover = .hint
            } else {
                cover = .none
            }
        }
        let footer = GamesSoccerText.stakeFooter(match.stake).map(Footer.stake)
        return GamesSoccerMatchModel(left: left, right: right, scene: scene, controls: controls, footer: footer, cover: cover,
                                     goalSerial: goalSerial)
    }
}

extension GamesSoccerText {
    package static let disconnected = "연결 끊김"
    package static let slow = "연결 느림"
}

// MARK: - 몸통

/// 판 화면 몸통(사람 줄 · 캔버스 · 단추 줄 · 아래 줄). 손가락 · 단추는 닫힘으로 건넨다(스토어를 읽지 않는다 — 시험이 그대로 굽는다).
package struct GamesSoccerMatchColumn: View {
    package let model: GamesSoccerMatchModel
    package let sprites: GamesSoccerSprites
    package let players: GamesSoccerPlayers
    package let screenWidth: CGFloat
    package var onButton: (GamesSoccerButton, Bool) -> Void = { _, _ in }
    package var onPrimary: () -> Void = {}
    package var onSecondary: () -> Void = {}
    package var onQuit: () -> Void = {}
    package var onResume: () -> Void = {}
    package var onSlowAnswer: (Bool) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme

    package init(model: GamesSoccerMatchModel, sprites: GamesSoccerSprites, players: GamesSoccerPlayers, screenWidth: CGFloat,
                 onButton: @escaping (GamesSoccerButton, Bool) -> Void = { _, _ in }, onPrimary: @escaping () -> Void = {},
                 onSecondary: @escaping () -> Void = {}, onQuit: @escaping () -> Void = {}, onResume: @escaping () -> Void = {},
                 onSlowAnswer: @escaping (Bool) -> Void = { _ in }) {
        self.model = model
        self.sprites = sprites
        self.players = players
        self.screenWidth = screenWidth
        self.onButton = onButton
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
        self.onQuit = onQuit
        self.onResume = onResume
        self.onSlowAnswer = onSlowAnswer
    }

    package var body: some View {
        let L = GamesSoccerLayout.self
        let canvas = L.canvasSize(screenWidth: screenWidth)
        VStack(spacing: 0) {
            GamesSoccerPeopleRow(left: model.left, right: model.right, players: players)
                .frame(height: L.peopleRowHeight)
                .padding(.top, L.topGap)
            GamesSoccerCanvas(scene: model.scene, sprites: sprites, players: players)
                .frame(width: canvas.width, height: canvas.height)
                .overlay { GamesSoccerCoverView(cover: model.cover, onResume: onResume, onSlowAnswer: onSlowAnswer) }
                .clipShape(RoundedRectangle(cornerRadius: L.canvasRadius, style: .continuous))
                .padding(.top, L.canvasGap)
            Group {
                switch model.controls {
                case .buttons(let enabled):
                    GamesSoccerButtonRow(enabled: enabled, onChange: onButton)
                case .result(let primary, let secondary, let unlocked, let primaryEnabled):
                    GamesSoccerResultRow(primary: primary, secondary: secondary, unlocked: unlocked, primaryEnabled: primaryEnabled,
                                         onPrimary: onPrimary, onSecondary: onSecondary)
                }
            }
            .frame(height: L.buttonRowHeight)
            .padding(.top, L.buttonGap)
            footer
                .frame(height: L.footerHeight)
                .padding(.top, L.footerGap)
        }
        .frame(width: canvas.width)
    }

    @ViewBuilder
    private var footer: some View {
        switch model.footer {
        case .stake(let text):
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
                .frame(maxWidth: .infinity, alignment: .leading)
        case .practice(let text, let quit):
            HStack(spacing: 8) {
                Text(text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
                Spacer(minLength: 4)
                Button(action: onQuit) {
                    Text(quit)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(GamesSoccerPalette.color(MobileThemePalette.fill, scheme)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        case nil:
            Color.clear
        }
    }
}

/// 사람 줄(나 왼쪽 · 상대 오른쪽 — 판 안 색 점으로 잇는다).
struct GamesSoccerPeopleRow: View {
    let left: GamesSoccerMatchModel.Person
    let right: GamesSoccerMatchModel.Person
    let players: GamesSoccerPlayers
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            face(left)
            label(left, ink: GamesSoccerInk.me, alignment: .leading)
            Spacer(minLength: 6)
            label(right, ink: GamesSoccerInk.opponent, alignment: .trailing)
            face(right)
        }
    }

    private func label(_ person: GamesSoccerMatchModel.Person, ink: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 6) {
                if alignment == .leading { dot(ink) }
                Text(person.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if alignment == .trailing { dot(ink) }
            }
            if let trouble = person.trouble {
                Text(trouble)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(GamesSoccerPalette.color(trouble == GamesSoccerText.slow ? MobileThemePalette.pending
                                                                                             : MobileThemePalette.danger, scheme))
            }
        }
    }

    private func dot(_ ink: Color) -> some View {
        Circle().fill(ink).frame(width: 9, height: 9)
    }

    @ViewBuilder
    private func face(_ person: GamesSoccerMatchModel.Person) -> some View {
        let size = GamesSoccerLayout.faceSize
        ZStack {
            Circle().fill(GamesSoccerPalette.color(MobileThemePalette.fill, scheme))
            if let image = person.face ?? AingCharacterArt.portraitImage(id: AingCharacterArt.resolvedID(person.characterID),
                                                                          expression: .neutral) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .scaleEffect(x: person.face != nil ? -1 : 1, y: 1)
                    .padding(size * 0.08)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 판 캔버스(그리기만 — 판 루프는 화면이 돌린다).
package struct GamesSoccerCanvas: View {
    package let scene: GamesSoccerScene
    package let sprites: GamesSoccerSprites
    package let players: GamesSoccerPlayers

    package init(scene: GamesSoccerScene, sprites: GamesSoccerSprites, players: GamesSoccerPlayers) {
        self.scene = scene
        self.sprites = sprites
        self.players = players
    }

    package var body: some View {
        Canvas(rendersAsynchronously: false) { ctx, size in
            GamesSoccerPainter.paint(scene, sprites: sprites, players: players, in: ctx, size: size)
        }
        .accessibilityElement()
        .accessibilityLabel(GamesSoccerText.canvasAccessibility(scene))
    }
}

extension GamesSoccerText {
    /// 판 보이스오버 — 점수 · 시계(판 그림은 말하지 않는다).
    package static func canvasAccessibility(_ scene: GamesSoccerScene) -> String {
        if let result = scene.result {
            let headline = result.headline ?? BumpSoccerNoticeText.headline(result.outcome)
            // 점수 줄을 숨긴 카드(판이 안 열림) · 모르는 점수는 숫자를 말하지 않는다 — 그림에 없는 '0 대 0' 은 거짓이다(12-08).
            if result.hidesScore || result.scoreUnknown { return headline }
            return "\(headline) · 나 \(result.mine) 대 \(result.theirs)"
        }
        if scene.scoreUnknown { return BumpSoccerDuelText.resultChecking }
        return "판 · 나 \(scene.myGoals) 대 \(scene.theirGoals) · \(scene.clockText)"
    }
}

// MARK: - 단추 줄

/// 조작 단추 넷 — ◀ ▶ 는 **누르고 있는 동안**, 점프 · 차기는 **닿는 순간 한 번**(v0.1 §4.3). 손가락이 취소되면(전화 · 제어 센터 · 스크롤)
/// `@GestureState` 가 저절로 거짓이 되어 놓음이 간다 — 눌린 채 남지 않는다.
struct GamesSoccerButtonRow: View {
    let enabled: Bool
    let onChange: (GamesSoccerButton, Bool) -> Void

    var body: some View {
        let L = GamesSoccerLayout.self
        HStack(spacing: 10) {
            GamesSoccerPadButton(button: .left, width: L.moveButtonWidth, enabled: enabled, onChange: onChange)
            GamesSoccerPadButton(button: .right, width: L.moveButtonWidth, enabled: enabled, onChange: onChange)
            Spacer(minLength: 8)
            GamesSoccerPadButton(button: .jump, width: L.actionButtonWidth, enabled: enabled, onChange: onChange)
            GamesSoccerPadButton(button: .kick, width: L.actionButtonWidth, enabled: enabled, onChange: onChange)
        }
    }
}

struct GamesSoccerPadButton: View {
    let button: GamesSoccerButton
    let width: CGFloat
    let enabled: Bool
    let onChange: (GamesSoccerButton, Bool) -> Void
    @GestureState private var down = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GamesSoccerLayout.buttonRadius, style: .continuous)
        let label = GamesSoccerPalette.color(MobileThemePalette.label, scheme)
        ZStack {
            shape.fill(GamesSoccerPalette.color(down ? MobileThemePalette.surface2 : MobileThemePalette.surface, scheme))
            shape.strokeBorder(GamesSoccerPalette.color(MobileThemePalette.separator, scheme), lineWidth: 0.8)
            switch button {
            case .left, .right:
                Image(systemName: button == .left ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(label)
            case .jump, .kick:
                Text(button == .jump ? GamesSoccerText.jump : GamesSoccerText.kick)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(label)
            }
        }
        .frame(width: width)
        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.06), radius: 3, y: 1)
        .opacity(enabled ? 1 : 0.45)
        .scaleEffect(down ? 0.96 : 1)
        .contentShape(shape)
        .gesture(DragGesture(minimumDistance: 0).updating($down) { _, state, _ in state = true },
                 including: enabled ? .all : .subviews)
        .onChange(of: down) { _, pressed in onChange(button, pressed) }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onChange(button, true)
            onChange(button, false)
        }
    }

    private var name: String {
        switch button {
        case .left: GamesSoccerText.moveLeft
        case .right: GamesSoccerText.moveRight
        case .jump: GamesSoccerText.jump
        case .kick: GamesSoccerText.kick
        }
    }
}

/// 결과 뒤 두 단추(단추 줄 자리 — 뜬 뒤 1초는 누름을 받지 않는다 · RULES §2.7).
struct GamesSoccerResultRow: View {
    let primary: String
    let secondary: String
    let unlocked: Bool
    let primaryEnabled: Bool
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    @Environment(\.colorScheme) private var scheme
    /// 〔게임 스위치 12-12〕 서버가 축구를 껐다 — 다시 단추(연습 '다시 하기' · 1:1 '다시 신청')를 숨기고 로비로 단추만 남긴다.
    @Environment(\.gamesNewRoundsOff) private var newRoundsOff

    var body: some View {
        HStack(spacing: 10) {
            if !newRoundsOff {
                button(primary, filled: true, enabled: unlocked && primaryEnabled, action: onPrimary)
            }
            button(secondary, filled: false, enabled: unlocked, action: onSecondary)
        }
    }

    private func button(_ title: String, filled: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: GamesSoccerLayout.buttonRadius, style: .continuous)
        return Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(filled ? GamesSoccerPalette.color(MobileThemePalette.onAccentFill, scheme)
                                        : GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(filled ? GamesSoccerPalette.color(MobileThemePalette.accentFill, scheme)
                                              : GamesSoccerPalette.color(MobileThemePalette.fill, scheme)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

// MARK: - 캔버스 위 겹(준비 · 느린 연결 · 가림막 · 결과 확인 중 · 연습 정지)

struct GamesSoccerCoverView: View {
    let cover: GamesSoccerMatchModel.Cover
    let onResume: () -> Void
    let onSlowAnswer: (Bool) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch cover {
        case .none:
            Color.clear.allowsHitTesting(false)
        case .waiting(let line, let subline):
            centerCard {
                GamesSoccerSpinner()
                Text(line)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white)
                if let subline {
                    Text(subline)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
            }
        case .slow(let rttLine, let opponent, let answered, let deadline):
            slowCard(rttLine: rttLine, opponent: opponent, answered: answered, deadline: deadline)
        case .curtain(let mine, let seconds, let score):
            curtain(mine: mine, seconds: seconds, score: score)
        case .hint:
            VStack {
                pill(BumpSoccerDuelText.curtainHint, size: 11.5)
                    .padding(.top, 56)
                Spacer()
            }
            .allowsHitTesting(false)
        case .resultChecking:
            VStack {
                Spacer()
                pill(BumpSoccerDuelText.resultChecking, size: 13)
                    .padding(.bottom, 28)
            }
            .allowsHitTesting(false)
        case .paused:
            ZStack {
                Rectangle().fill(GamesSoccerPalette.color(MobileThemePalette.background, scheme).opacity(0.96))
                VStack(spacing: 10) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.accent, scheme))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(GamesSoccerPalette.color(MobileThemePalette.accentTint, scheme)))
                    Text(BumpSoccerPracticeText.pausedTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                    Text(GamesSoccerText.pausedHint)
                        .font(.system(size: 13))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
                    Button(action: onResume) {
                        Text(BumpSoccerPracticeText.resume)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.onAccentFill, scheme))
                            .padding(.horizontal, 28)
                            .frame(height: 44)
                            .background(Capsule().fill(GamesSoccerPalette.color(MobileThemePalette.accentFill, scheme)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
        }
    }

    private func pill(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(Capsule().fill(Color.black.opacity(0.6)))
    }

    private func centerCard(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Rectangle().fill(GamesSoccerInk.dim.opacity(0.55))
            VStack(spacing: 8, content: content)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GamesSoccerInk.navy.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(GamesSoccerInk.me.opacity(0.5), lineWidth: 1))
                .padding(.horizontal, 20)
        }
    }

    /// 두 화면 같이 멈춤 가림막(RULES §2.5 — 불투명에 가깝게: 멈춘 판을 보며 단추를 누르지 않게).
    private func curtain(mine: Bool, seconds: Int, score: String) -> some View {
        let pending = GamesSoccerPalette.color(MobileThemePalette.pending, scheme)
        return ZStack {
            Rectangle().fill(GamesSoccerPalette.color(MobileThemePalette.background, scheme).opacity(0.94))
            VStack(spacing: 8) {
                Image(systemName: mine ? "wifi.exclamationmark" : "hourglass")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(pending)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(GamesSoccerPalette.color(MobileThemePalette.pendingTint, scheme)))
                if seconds > 0 {
                    Text(BumpSoccerDuelText.curtainTitle(mine: mine))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                    Text("\(seconds)")
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(pending)
                    Text(BumpSoccerDuelText.curtainBudget)
                        .font(.system(size: 12))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
                } else {
                    Text(BumpSoccerDuelText.judging)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label, scheme))
                }
                Text(score)
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(GamesSoccerPalette.color(MobileThemePalette.label2, scheme))
            }
        }
    }

    /// 느린 연결 카드(계약 §6-3 — 둘 다 [계속]이어야 시작). 마감까지 세고, 상대 칸은 '고르는 중' · '계속을 눌렀어요'.
    private func slowCard(rttLine: String?, opponent: String?, answered: String?, deadline: Int?) -> some View {
        let pending = GamesSoccerPalette.color(MobileThemePalette.pending, scheme)
        return ZStack {
            Rectangle().fill(GamesSoccerInk.dim.opacity(0.6))
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "tortoise.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(pending)
                    Text(BumpSoccerDuelText.slowTitle).font(.system(size: 17, weight: .heavy)).foregroundStyle(Color.white)
                    Spacer(minLength: 0)
                    if let rttLine {
                        Text(rttLine).font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.65))
                    }
                }
                Text(BumpSoccerDuelText.slowBody)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(BumpSoccerDuelText.opponentHeading).font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text(opponent ?? BumpSoccerDuelText.slowOpponentPicking)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(opponent == BumpSoccerDuelText.slowOpponentContinued ? GamesSoccerInk.win : Color.white.opacity(0.85))
                }
                if let answered {
                    Text(answered)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(GamesSoccerInk.me)
                        .frame(maxWidth: .infinity).frame(height: 40)
                } else {
                    HStack(spacing: 8) {
                        slowButton(BumpSoccerDuelText.slowQuit, prominent: false) { onSlowAnswer(false) }
                        slowButton(BumpSoccerDuelText.slowContinue, prominent: true) { onSlowAnswer(true) }
                    }
                }
                if let deadline {
                    Text(BumpSoccerDuelText.slowDeadline(deadline))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.6))
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GamesSoccerInk.navy.opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(pending.opacity(0.6), lineWidth: 1))
            .padding(.horizontal, 16)
        }
    }

    private func slowButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(prominent ? GamesSoccerInk.me.opacity(0.9) : Color.white.opacity(0.12)))
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// 작은 돌아가는 고리 — `ProgressView` 는 오프스크린 그림(ImageRenderer)에 금지 표시로 그려진다(맥과 같은 까닭).
struct GamesSoccerSpinner: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            Circle()
                .trim(from: 0.08, to: 0.78)
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .frame(width: 18, height: 18)
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 22, height: 22)
    }
}
