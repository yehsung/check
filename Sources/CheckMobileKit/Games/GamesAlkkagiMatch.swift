#if os(iOS)
import CheckCore
import SwiftUI

// 1:1 알까기 판 · 연습 · 관전 화면(폰 1.0.18). 맥 `AlkkagiGameView` 의 오른쪽 열(상대 카드 · 내 카드 · 상태 카드 · 돌 수 · [기권] ·
// 결과 카드)을 폰 세로로 옮겼다: (결과) → 상대 줄 → 판 → 내 줄 → 상태 줄(+ 숨겨 놓기 줄) → 아래 동작 막대.
// 스크롤이 없다 — 판 위 끌기가 스크롤과 다투지 않게. 판은 남은 높이에 맞춰 정사각형으로 줄어든다.

/// 서버 판(내 판 · 같은 계정 맥이 두는 판 포함).
struct GamesAlkkagiMatchView: View {
    let store: GamesStore
    @State private var model = GamesAlkkagiBoardModel()
    @State private var confirmingResign = false
    /// 결과 덮개 접힘(B14). 새 판이면 다시 펼친다.
    @State private var resultFolded = GamesResultDemo.startsFolded

    var body: some View {
        let alkkagi = store.alkkagi
        if let state = alkkagi.state {
            let me = GamesMeIdentity.current(store.context)
            let myPeer = state.myColor == .black ? state.black : state.white
            let opponent = state.myColor == .black ? state.white : state.black
            // 〔B14〕 결과는 판 위 덮개(아래 판의 overlay) — 판 위 카드(옛 `GamesAlkkagiResultCard`)는 없앴다.
            VStack(spacing: MobileTheme.space2) {
                GamesAlkkagiPlayerRow(name: opponent.displayName, userID: opponent.id,
                                      characterID: opponent.characterID, subject: .opponent, color: state.myColor.opponent,
                                      detail: detail(for: state.myColor.opponent, state: state, missed: state.opponentMissedTurns),
                                      clock: isTurn(state.myColor.opponent, state: state) ? alkkagi : nil)
                GamesAlkkagiBoardView(model: model, placingPlayer: state.phase == .placing ? state.myColor : nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 〔B14〕 결과 덮개 — 제목 · 까닭 · 루비는 옛 결과 카드 그대로(판돈 0 판은 루비 칸 없음 — DU-04).
                    .overlay {
                        if state.phase == .finished {
                            resultOverlay(alkkagi: alkkagi, state: state, me: me)
                        }
                    }
                    .layoutPriority(-1)
                GamesAlkkagiPlayerRow(name: me.name ?? myPeer.displayName, userID: myPeer.id,
                                      characterID: me.characterID ?? myPeer.characterID, subject: .mine, color: state.myColor,
                                      detail: detail(for: state.myColor, state: state, missed: state.myMissedTurns),
                                      clock: isTurn(state.myColor, state: state) ? alkkagi : nil)
                statusLine(alkkagi: alkkagi, state: state)
                if state.phase == .placing {
                    GamesAlkkagiPlacementBar(model: model, ready: state.myReady)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space1)
            .padding(.bottom, MobileTheme.space2)
            .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(alkkagi: alkkagi, state: state) }
            .hidesTabBar(for: .alkkagiMatch)
            // 〔1.0.25 · F11〕 오른쪽 위 ⋯ — 상대 신고 · 차단.
            .duelSafetyToolbar(GamesDuelSafetyRules.matchTarget(peerID: opponent.id, myID: nil, isRobot: false, matchID: state.id),
                               peerName: opponent.displayName)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    GamesNavTitle(title: AlkkagiPhoneText.title) {
                        if let stake = state.stake {
                            GamesStakeLine(stake: stake, suffix: " · 이기면 +\(DuelFee.winnerNet(stake: stake))", gemSize: 13)
                        }
                        GamesWatcherBadge(count: alkkagi.spectatorFeaturesEnabled ? alkkagi.spectatorCount : 0, font: .caption)
                    }
                }
            }
            // 〔새 디자인 4단계 · §8 대국 머리〕 책 → 로비와 같은 규칙 시트.
            .gamesRulesBook(AlkkagiPhoneText.rulesTitle) {
                GamesRulesListSheet(title: AlkkagiPhoneText.rulesTitle, lines: AlkkagiPhoneText.rulesLines)
            }
            .onAppear { model.attachOnline(alkkagi) }
            .onChange(of: state.id) { _, _ in resultFolded = false }
            // 〔1.0.25 출시 전 · 대표 12-12〕 기권 확인 = 판 위 가운데 상자(`AingCenterConfirm` — 불투명 `surface` 라 대비는 시트 때와 같다). 문구 · 결과 그대로.
            .aingCenterConfirm(isPresented: $confirmingResign) {
                AingCenterConfirm(
                    title: AlkkagiPhoneText.resignWarning(stake: state.stake),
                    confirmTitle: AlkkagiPhoneText.confirmResign,
                    cancelTitle: AlkkagiPhoneText.keepPlaying,
                    onConfirm: {
                        confirmingResign = false
                        Task { await alkkagi.resign() }
                    },
                    onCancel: { confirmingResign = false }
                )
            }
            // 〔1.0.27 · 3번〕 판이 끝나기 전 뒤로 → '판을 나갈까요?' 먼저.
            .modifier(GamesDuelLeaveGuard(asks: GamesDuelLeaveRules.asksAlkkagi(isFinished: state.phase == .finished),
                                          router: store.context.router))
        }
    }

    private func resultOverlay(alkkagi: AlkkagiOnlineStore, state: AlkkagiMatch, me: GamesMeIdentity) -> some View {
        let outcome = alkkagi.outcome
        let tone: GamesResultTone = outcome == .win ? .won : (outcome == .loss ? .lost : .draw)
        let reason = AlkkagiNoticeText.endReason(alkkagi.endReason, outcome: outcome, stake: state.stake)
        let ruby: (delta: Int, text: String)? = {
            guard let delta = alkkagi.rubyDelta, (state.stake ?? 1) > 0 else { return nil }
            return (delta, AlkkagiPhoneText.rubyLine(delta))
        }()
        return GamesResultOverlay(title: AlkkagiPhoneText.outcomeTitle(outcome), tone: tone, reason: reason.isEmpty ? nil : reason,
                                  ruby: ruby, isFolded: $resultFolded) {
            CharacterPortrait(id: me.characterID, mood: .plain, size: GamesResultOverlayMetrics.portrait,
                              badge: .stone(isBlack: state.myColor == .black), expression: tone == .lost ? .negative : .neutral)
        }
    }

    private func isTurn(_ player: AlkkagiGame.Player, state: AlkkagiMatch) -> Bool {
        switch state.phase {
        case .placing: return player == state.myColor ? !state.myReady : !state.opponentReady
        case .aiming: return state.currentPlayer == player
        case .rolling, .finished, .unknown: return false
        }
    }

    private func detail(for player: AlkkagiGame.Player, state: AlkkagiMatch, missed: Int?) -> String {
        var parts: [String]
        if state.phase == .placing {
            let ready = player == state.myColor ? state.myReady : state.opponentReady
            parts = [AlkkagiPhoneText.stoneTitle(player), ready ? AlkkagiPhoneText.readyDone : "숨겨 놓는 중"]
        } else {
            parts = [AlkkagiPhoneText.stoneTitle(player), AlkkagiPhoneText.stonesLeft(model.game.remaining(player))]
        }
        if let missed, missed > 0 { parts.append(AlkkagiPhoneText.missedLine(missed, of: state.forfeitAfter ?? 3)) }
        return parts.joined(separator: " · ")
    }

    /// 상태 한 줄: 안내 > 놓친 차례 경고(주황) > 차례 안내(내 차례면 초록) · 조준 중이면 힘.
    private func statusLine(alkkagi: AlkkagiOnlineStore, state: AlkkagiMatch) -> some View {
        let headline: (String, Color) = {
            if let notice = alkkagi.notice { return (notice, MobileTheme.pending) }
            if let warning = alkkagi.missedTurnWarning,
               let text = AlkkagiNoticeText.missedTurn(mine: warning.mine, forfeitAfter: warning.forfeitAfter) {
                return (text, MobileTheme.pending)
            }
            if let notice = model.notice { return (notice, MobileTheme.pending) }
            // 〔새 디자인 4단계 · U-04〕 내 차례 = accent(초록은 '근무 중' 뜻만).
            if alkkagi.isMyTurn, state.phase != .finished { return (model.status, MobileTheme.accent) }
            if state.phase == .placing, !state.myReady { return (model.status, MobileTheme.accent) }
            return (model.status, MobileTheme.label2)
        }()
        return GamesAlkkagiStatusBox(text: headline.0, tint: headline.1, power: model.selectedID != nil ? model.power : nil)
    }

    /// 〔새 디자인 4단계 · SCREENS §8 아래 단추 줄〕 공용 아래 막대 — 대국 중 안내 한 줄 + [기권] 44 · 끝나면 같은 자리 [로비로] 50
    /// (알까기에는 다시 하기가 없다 — 그대로).
    @ViewBuilder
    private func actionBar(alkkagi: AlkkagiOnlineStore, state: AlkkagiMatch) -> some View {
        GamesBottomBar {
            if state.phase == .finished {
                GamesResultActions(againTitle: nil, lobbyTitle: AlkkagiPhoneText.backToLobby, onLobby: { alkkagi.backToLobby() })
            } else {
                HStack(spacing: 10) {
                    Text(AlkkagiPhoneText.leaveKeepsMatch)
                        .font(MobileTheme.type12Regular)
                        .foregroundStyle(MobileTheme.label3Text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    AingButton(AlkkagiPhoneText.resign, systemImage: "flag", kind: .destructive, size: .md) { confirmingResign = true }
                        .disabled(alkkagi.isBusy)
                        .fixedSize()
                }
            }
        }
    }
}

/// 연습 판 — 한 폰에서 둘이 번갈아(맥 [연습하기] — 루비 · 전적 · 서버 0). 놓기도 번갈아(흑 → 백), 쏘기는 흑부터.
struct GamesAlkkagiPracticeView: View {
    let onExit: () -> Void
    @State private var model = GamesAlkkagiBoardModel()
    @Environment(\.gamesNewRoundsOff) private var newRoundsOff

    var body: some View {
        let game = model.game
        VStack(spacing: MobileTheme.space2) {
            // 부제('연습 판 · 루비·전적에 남지 않아요')는 머리 제목 아래 한 번만 둔다(11-10 캡처에서 두 번 보였다).
            practiceRow(.white, game: game)
            GamesAlkkagiBoardView(model: model, placingPlayer: game.phase == .placing ? game.currentPlayer : nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(-1)
            practiceRow(.black, game: game)
            GamesAlkkagiStatusBox(text: model.notice ?? model.status, tint: practiceTint(game),
                                  power: model.selectedID != nil ? model.power : nil)
            if game.phase == .placing {
                GamesAlkkagiPlacementBar(model: model, ready: false)
            }
        }
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.top, MobileTheme.space1)
        .padding(.bottom, MobileTheme.space2)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GamesBottomBar {
                HStack(spacing: 10) {
                    AingButton(AlkkagiPhoneText.backToLobby, kind: .gray, size: .md, fillsWidth: true) { onExit() }
                    if !newRoundsOff {
                        AingButton(AlkkagiPhoneText.practiceRestart, systemImage: "arrow.counterclockwise",
                                   kind: game.phase == .finished ? .filled : .tinted, size: .md, fillsWidth: true) {
                            model.restartPractice()
                        }
                    }
                }
            }
        }
        .hidesTabBar(for: .alkkagiMatch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: AlkkagiPhoneText.practiceTitle) {
                    Text(AlkkagiPhoneText.practiceSubtitle).font(.caption)
                }
            }
        }
        .gamesRulesBook(AlkkagiPhoneText.rulesTitle) {
            GamesRulesListSheet(title: AlkkagiPhoneText.rulesTitle, lines: AlkkagiPhoneText.rulesLines)
        }
    }

    /// 연습 판 상태 색: 안내(놓기 실패) 주황 · 놓기 · 쏘기 차례 초록 · 굴림 · 끝 회색.
    private func practiceTint(_ game: AlkkagiGame) -> Color {
        if model.notice != nil { return MobileTheme.pending }
        switch game.phase {
        case .placing, .aiming: return MobileTheme.accent  // U-04 — 초록은 '근무 중' 뜻만
        case .rolling, .finished: return MobileTheme.label2
        }
    }

    private func practiceRow(_ player: AlkkagiGame.Player, game: AlkkagiGame) -> some View {
        let active: Bool = switch game.phase {
        case .placing, .aiming: game.currentPlayer == player
        case .rolling, .finished: false
        }
        return HStack(spacing: 10) {
            GamesAlkkagiStoneMark(player: player).frame(width: 26, height: 26)
            Text(AlkkagiPhoneText.stoneTitle(player))
                .font(.subheadline.weight(.semibold))
            Text(AlkkagiPhoneText.stonesLeft(game.remaining(player)))
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .monospacedDigit()
            Spacer(minLength: 4)
            if active {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    GamesAlkkagiClockText(remaining: model.remainingSeconds, isMine: true)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(active ? MobileTheme.accentTint : MobileTheme.surface))
        .accessibilityElement(children: .combine)
    }
}

/// 관전 — 판 그림(입력 없음) · 두 사람 줄(차례면 시계) · 상태 줄 · 끝나면 결과(3인칭 · 루비 없음) · [나가기].
struct GamesAlkkagiWatchView: View {
    let store: GamesStore
    let watch: AlkkagiWatchState

    var body: some View {
        let alkkagi = store.alkkagi
        VStack(spacing: MobileTheme.space2) {
            if watch.isFinished {
                VStack(spacing: 4) {
                    Text(AlkkagiPhoneText.watchOutcome(watch.result))
                        .font(.title3.weight(.bold))
                    let reason = AlkkagiPhoneText.watchEndReason(watch.endReason, result: watch.result)
                    if !reason.isEmpty {
                        Text(reason).font(.footnote).foregroundStyle(MobileTheme.label2).multilineTextAlignment(.center)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MobileTheme.surface))
                .accessibilityElement(children: .combine)
            }
            watchRow(.white, alkkagi: alkkagi)
            GamesAlkkagiWatchBoard(store: alkkagi, watch: watch)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(-1)
            watchRow(.black, alkkagi: alkkagi)
            HStack(spacing: 8) {
                Text(AlkkagiPhoneText.watchHeadline(watch))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MobileTheme.accent)
                Spacer(minLength: 4)
                if let stake = watch.stake {
                    GamesStakeLine(stake: stake, prefix: AlkkagiPhoneText.stakeTitle, gemSize: 13)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                }
                GamesWatcherBadge(count: watch.watchers ?? 0, font: .footnote)
            }
            .frame(minHeight: 22)
        }
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.top, MobileTheme.space1)
        .padding(.bottom, MobileTheme.space2)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GamesBottomBar {
                AingButton(AlkkagiPhoneText.leaveWatch, systemImage: "xmark", kind: .gray, size: .md, fillsWidth: true) {
                    alkkagi.stopWatching()
                }
            }
        }
    }

    private func watchRow(_ player: AlkkagiGame.Player, alkkagi: AlkkagiOnlineStore) -> some View {
        let peer = player == .black ? watch.black : watch.white
        let ready = player == .black ? watch.blackReady : watch.whiteReady
        let missed = player == .black ? watch.blackMissedTurns : watch.whiteMissedTurns
        let active = watch.phase == .placing ? !ready : (watch.phase == .aiming && watch.currentPlayer == player)
        var parts = [AlkkagiPhoneText.stoneTitle(player)]
        parts.append(watch.phase == .placing ? (ready ? AlkkagiPhoneText.readyDone : "숨겨 놓는 중")
                     : AlkkagiPhoneText.stonesLeft(AlkkagiPhoneText.remaining(watch.stones, player)))
        if missed > 0 { parts.append(AlkkagiPhoneText.missedLine(missed, of: watch.forfeitAfter)) }
        return GamesAlkkagiPlayerRow(name: peer.displayName, userID: peer.id, characterID: peer.characterID, subject: .player,
                                     color: player, detail: parts.joined(separator: " · "),
                                     clock: nil, deadlineMs: active ? watch.deadlineMs : nil, watchStore: alkkagi)
    }
}

// MARK: - 조각

/// 한 사람 줄(착용 캐릭터 초상 + 돌 배지 · 이름 · 남은 돌 · 넘긴 차례 · 차례면 남은 초) — 판 위 선수는 무대라 캐릭터
/// (12-06 #d_ZyQZSTg31DEm · 오목 · 뒤집기 · 체스 판 선수 카드와 같다). 표정은 무표정 · 근무 링 없음(J4).
struct GamesAlkkagiPlayerRow: View {
    let name: String
    let userID: String
    let characterID: String?
    /// 초상이 읽는 말(내 줄 '내 캐릭터' · 상대 '상대 캐릭터' · 관전 '선수 캐릭터').
    let subject: CharacterPortrait.Subject
    let color: AlkkagiGame.Player
    let detail: String
    /// 내 판에서 이 사람 차례면 스토어(남은 초를 읽는다).
    var clock: AlkkagiOnlineStore?
    /// 관전 판에서 이 사람 차례면 마감(서버 ms).
    var deadlineMs: Double? = nil
    var watchStore: AlkkagiOnlineStore? = nil

    var body: some View {
        let active = clock != nil || deadlineMs != nil
        // 〔새 디자인 4단계〕 선수 띠(`GamesPlayerBand`) — 차례면 accentLine 테(옛 accentTint 칠).
        GamesPlayerBand(isTurn: active, status: (detail, MobileTheme.label2)) {
            CharacterPortrait(id: characterID, mood: .plain, size: GamesPlayerBandMetrics.face, badge: .stone(isBlack: color == .black), subject: subject)
        } name: {
            Text(AlkkagiPhoneText.displayName(name))
                .font(MobileTheme.type15Strong)
                .foregroundStyle(MobileTheme.label)
                .lineLimit(1)
        } trailing: {
            if let clock {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    GamesAlkkagiClockText(remaining: clock.remainingSeconds, isMine: subject == .mine)
                }
            } else if let deadlineMs, let watchStore {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    GamesAlkkagiClockText(remaining: max(0, (deadlineMs - watchStore.estimatedServerNowMs) / 1_000))
                }
            }
        }
    }
}

/// 남은 초 — 〔새 디자인 4단계〕 공용 시계 글자(`GamesTurnClockText` · type17 고정폭 · 내 차례 accent · 10초 이하 danger).
struct GamesAlkkagiClockText: View {
    let remaining: Double
    var isMine: Bool = false

    var body: some View {
        let seconds = Int(max(0, remaining).rounded(.up))
        GamesTurnClockText(seconds: remaining, text: "\(seconds)초", accessibility: "남은 시간 \(seconds)초", isMine: isMine)
    }
}

/// 숨겨 놓기 줄: 내 돌 다섯(누르면 그 돌을 놓을 차례로) · [배치 완료 (n/5)] / [준비 완료] · 안내 한 줄.
struct GamesAlkkagiPlacementBar: View {
    let model: GamesAlkkagiBoardModel
    let ready: Bool

    var body: some View {
        let game = model.game
        let mine = game.stones.filter { $0.owner == game.currentPlayer }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(mine) { stone in
                    Button { model.placementID = stone.id } label: {
                        GamesAlkkagiStoneMark(player: stone.owner)
                            .frame(width: 26, height: 26)
                            .opacity(stone.isPlaced ? 0.4 : 1)
                            .padding(3)
                            .overlay(Circle().stroke(model.placementID == stone.id ? MobileTheme.accent : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canInteract)
                    .accessibilityLabel(Text("\(AlkkagiPhoneText.stoneTitle(stone.owner)) \(stone.id % 5 + 1)번 돌 선택"))
                }
                Spacer(minLength: 4)
                AingButton(ready ? AlkkagiPhoneText.readyDone : AlkkagiPhoneText.placementDone(game.placedCount(game.currentPlayer)),
                           kind: .filled, size: .sm) {
                    model.confirmPlacement()
                }
                .disabled(ready || game.placedCount(game.currentPlayer) < 5 || !model.canInteract)
                .fixedSize()
            }
            Text(model.isOnline ? AlkkagiPhoneText.placingHelpOnline : AlkkagiPhoneText.placingHelpPractice)
                .font(.caption2)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 흑 · 백 돌 표식(오목 돌과 같은 그림).
struct GamesAlkkagiStoneMark: View {
    let player: AlkkagiGame.Player

    var body: some View {
        Canvas { context, size in
            var layer = context
            let r = min(size.width, size.height) / 2 * 0.92
            GamesGomokuBoardCanvas.drawStone(&layer, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: r,
                                             color: player == .black ? .black : .white, opacity: 1)
        }
        .accessibilityHidden(true)
    }
}

/// 상태 상자(폰 1.0.19 — 맥 0.3.86 C안의 '오목처럼 큰 글 + 상태 색 상자'). 내 차례 초록 · 기다림 회색 · 경고 주황.
struct GamesAlkkagiStatusBox: View {
    let text: String
    let tint: Color
    /// 조준 중이면 힘(0…1).
    let power: Double?

    var body: some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let power {
                Text(AlkkagiPhoneText.power(power))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.accent)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MobileTheme.surface)
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.12))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.45), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }
}
#endif
