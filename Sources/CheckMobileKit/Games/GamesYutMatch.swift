#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 판 화면(폰 · 1.0.26 새 디자인 — 대표 확정 #d_GyLV4nDDYMBE). 위에서부터: 말 자리 카드(편마다 · 기다림 / 판 위 / 남) →
// 원목 말판(던지기 · 말 옮기기 · 업기 · 잡기) → 던진 결과 줄 → [윷 던지기] → (온라인: 반응 · 돌아왔어요) → 나가기.
// 말 옮기기(대표 #d_w4LHqlxyiRT0): 말을 누르면 쌓인 결과 전부로 갈 수 있는 곳이 잔상으로 보이고, 잔상을 누르면 간다(`GamesYutPickRule`).
// 결과 = 다른 게임과 같은 결과 덮개 + 아래 두 단추(폰 게임 틀). 상태 · 판정 · 보고는 코어 `YutStore`. 두 모드는 색만 다르다(#r_HxsSbcUerv2o).
struct GamesYutTableView: View {
    let store: GamesStore
    let table: YutTable
    /// 고른 말 자리(`YutBoard.home` = 새 말).
    @State private var picked: Int?
    @State private var confirmLeave = false
    @State private var isFolded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 판 위 짧은 알림 줄(업었다 · 잡았다 뒤) — 다음 일까지.
    @State private var note: String?

    private var game: YutGameState { table.game }
    private var mySide: Int? { table.mySide }

    var body: some View {
        let yut = store.yut
        let art = GamesYutTugArt.shared.sprites()
        let frozen = demoFreeze
        let playing = yut.playing
        TimelineView(.animation(minimumInterval: nil, paused: playing == nil)) { _ in
            let event = frozen.map { $0.event } ?? playing?.event
            let elapsed = frozen?.elapsed ?? playing?.elapsed(now: yut.playNow) ?? 0
            let ready = frozen != nil || yut.acceptsInput
            let throwing = isThrowing(event, elapsed)
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 14) {
                        seatCards(throwing: throwing || !ready, art: art)
                        let side = min(geo.size.width - MobileTheme.sideMargin * 2, 520)
                        GamesYutBoardView(game: game, mySide: mySide, side: side, art: art,
                                          legal: !ready || throwing || table.isFinished ? [] : moves, picked: picked,
                                          event: event, elapsed: elapsed, onAct: act)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        resultCard(throwing: throwing, hasPick: ready && effectivePick(event, elapsed) != nil)
                        if !table.isFinished {
                            AingButton(YutNoticeText.throwButton, kind: .filled, size: .lg, fillsWidth: true) {
                                picked = nil
                                note = nil
                                Task { await yut.throwSticks() }
                            }
                            .disabled(!(table.isMyTurn && game.phase == .throwing) || yut.isWorking || throwing || !ready)
                            if !table.isPractice { onlineRow }
                            Button(YutNoticeText.leaveGame) {
                                if table.isPractice { yut.leavePractice() } else { confirmLeave = true }
                            }
                            .font(MobileTheme.type15)
                            .foregroundStyle(MobileTheme.label2)
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .overlay { if yut.showsResult { result } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if yut.showsResult {
                GamesBottomBar {
                    GamesResultActions(againTitle: table.isPractice ? YutNoticeText.playAgain : nil,
                                       lobbyTitle: YutNoticeText.backToLobby,
                                       onLobby: { yut.backToLobby() }, onAgain: { yut.startPractice() })
                }
            }
        }
        .hidesTabBar(for: .yutMatch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: YutNoticeText.title) { Text(YutNoticeText.noStake) }
            }
        }
        .onAppear {
            GamesYutTugArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo)
            if demoFreeze?.picksFirst == true { picked = moves.first.map { GamesYutPickRule.source($0, in: game) } }
        }
        .onChange(of: table.game) { old, new in
            if new != old { picked = nil }
        }
        // 움직임이 하나 시작될 때마다(재생기가 앞 움직임을 다 보여 준 뒤에만 넘긴다).
        .onChange(of: yut.playing?.serial) { _, _ in
            guard let found = yut.playing?.event else { return }
            if case .moved(let move) = found, move.side == (mySide ?? -1) {
                if !move.captured.isEmpty { note = YutNoticeText.captureAgain } else if move.stackedCount != nil { note = YutNoticeText.stacked } else { note = nil }
            } else if case .thrown = found {
                note = nil
            }
        }
        .onChange(of: reduceMotion, initial: true) { _, on in yut.setReducesMotion(on) }
        .onChange(of: table.matchID) { _, _ in
            picked = nil; note = nil; isFolded = false
        }
        .sheet(isPresented: $confirmLeave) {
            AingConfirmSheet(title: GamesYutPhoneText.leaveConfirm, message: GamesYutPhoneText.leaveWarning,
                             confirmTitle: YutNoticeText.leaveGame, cancelTitle: GamesYutPhoneText.keepPlaying,
                             onConfirm: {
                                 confirmLeave = false
                                 Task {
                                     await yut.leaveMatch()
                                     yut.backToLobby()
                                 }
                             },
                             onCancel: { confirmLeave = false })
        }
    }

    private func isThrowing(_ event: GamesYutEvent?, _ elapsed: Double) -> Bool {
        if case .thrown = event, elapsed < GamesYutThrowMotion.landed { return true }
        return false
    }

    private var demoFreeze: GamesYutDemoFreeze? {
        #if DEBUG
        store.demoYutFreeze
        #else
        nil
        #endif
    }

    // MARK: 고르기 · 옮기기

    /// 지금 둘 수 있는 수 — 쌓인 결과 전부(내 차례 · 고르기 단계).
    private var moves: [YutMove] { table.isMyTurn && game.phase == .moving ? table.legal : [] }

    /// 화면이 고른 것으로 치는 말(하나뿐이면 저절로).
    private func effectivePick(_ event: GamesYutEvent?, _ elapsed: Double) -> Int? {
        let opacity = GamesYutPickRule.newPieceOpacity(event: event, elapsed: elapsed)
        return GamesYutPickRule.effectivePick(picked, legal: moves, in: game,
                                              sources: GamesYutPickRule.sources(legal: moves, in: game, newPieceOpacity: opacity))
    }

    /// 말을 고른다 — 깔린 윷가락은 바로 비킨다.
    private func pick(_ source: Int) {
        picked = source
        store.yut.didPickPiece()
    }

    /// 말판 누름의 뜻(`GamesYutPickRule.tap`)대로 한다.
    private func act(_ tap: GamesYutPickRule.Tap) {
        switch tap {
        case .move(let move):
            picked = nil
            Task { await store.yut.choose(move) }
        case .pick(let source): pick(source)
        case .cancel: picked = nil
        }
    }

    // MARK: 말 자리 카드

    private func seatCards(throwing: Bool, art: GamesYutTugSprites) -> some View {
        let sides = Array(0..<game.setup.sides)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(sides, id: \.self) { side in
                seatCard(side: side, throwing: throwing, art: art)
            }
        }
    }

    private func seatCard(side: Int, throwing: Bool, art: GamesYutTugSprites) -> some View {
        let pieces = game.pieces[side]
        let isTurn = side == game.turnSide && !table.isFinished
        let mine = side == (mySide ?? 0)
        let canEnter = mine && !throwing && moves.contains { GamesYutPickRule.source($0, in: game) == YutBoard.home }
        let home = pieces.indices.filter { pieces[$0].isHome }
        let out = pieces.indices.filter { pieces[$0].isOut }
        let onBoard = Dictionary(grouping: pieces.indices.filter { pieces[$0].isOnBoard }) { pieces[$0].pos }.sorted { $0.key < $1.key }
        let seatName = side == mySide && !game.setup.teams ? YutNoticeText.me : table.sideName(side)
        let away = game.setup.seats(ofSide: side).contains { table.isAway($0) }
        let size: CGFloat = 26
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(seatName)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                if away {
                    Text(GamesYutPhoneText.away).font(MobileTheme.type12Regular).foregroundStyle(MobileTheme.pending)
                }
                Spacer(minLength: 0)
                if isTurn {
                    Text(table.isMyTurn ? YutNoticeText.myTurnTag : YutNoticeText.turnTag)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(MobileTheme.onAccentFill)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(MobileTheme.accentFill))
                }
            }
            HStack(spacing: 4) {
                ForEach(home, id: \.self) { _ in
                    GamesYutPiece(mine: mine, art: art, width: size)
                        .onTapGesture { if canEnter { pick(YutBoard.home) } }
                }
                ForEach(onBoard, id: \.key) { _, js in
                    HStack(spacing: 2) {
                        ForEach(js, id: \.self) { _ in GamesYutPiece(mine: mine, art: art, width: size).opacity(0.35) }
                    }
                    .padding(.horizontal, js.count > 1 ? 3 : 0)
                    .overlay {
                        if js.count > 1 {
                            Capsule().strokeBorder(GamesYutPalette.side(side, mine: mySide), lineWidth: 1.5)
                                .overlay(alignment: .top) {
                                    Text(YutNoticeText.stackTag)
                                        .font(.system(size: 8, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .background(Capsule().fill(GamesYutPalette.side(side, mine: mySide)))
                                        .offset(y: -6)
                                }
                        }
                    }
                }
                ForEach(out, id: \.self) { _ in
                    GamesYutPiece(mine: mine, art: art, width: size).opacity(0.35)
                        .overlay(Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(MobileTheme.working),
                                 alignment: .bottomTrailing)
                }
            }
            .frame(height: size * 1.05)
            Text(YutNoticeText.seatCounts(home: home.count, board: pieces.filter(\.isOnBoard).count, out: out.count))
                .font(MobileTheme.type12Regular)
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MobileTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(isTurn ? GamesYutPalette.side(side, mine: mySide) : MobileTheme.label.opacity(0.06), lineWidth: isTurn ? 2 : 1))
        .accessibilityElement(children: .combine)
    }

    // MARK: 던진 결과 줄

    private func resultCard(throwing: Bool, hasPick: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(YutNoticeText.lastThrowLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MobileTheme.label3)
                HStack(spacing: 8) {
                    if !throwing {
                        ForEach(Array(game.pending.enumerated()), id: \.offset) { _, t in
                            let usable = table.legal.contains { $0.result == t }
                            Text(t.name)
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(MobileTheme.onAccentFill)
                                .padding(.horizontal, 11).padding(.vertical, 4)
                                .background(Capsule().fill(MobileTheme.accentFill))
                                .opacity(usable || moves.isEmpty ? 1 : 0.4)
                        }
                    }
                    Text(line(throwing: throwing, hasPick: hasPick))
                        .font(MobileTheme.type15Strong)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
                .frame(minHeight: 26)   // 칩이 있든 없든 줄 높이는 같다(아래 단추가 오르내리지 않게).
            }
            Spacer(minLength: 0)
            if !table.isPractice {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let s = store.yut.secondsLeft(now: context.date) {
                        Text(YutNoticeText.secondsLeft(s))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(MobileTheme.label2)
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MobileTheme.surface))
    }

    private func line(throwing: Bool, hasPick: Bool) -> String {
        if throwing { return YutNoticeText.throwing }
        if table.isFinished { return YutNoticeText.turnLine(table: table) }
        if table.isMyTurn {
            if game.phase == .moving { return hasPick ? YutNoticeText.pickTarget : YutNoticeText.pickPiece }
            if let note { return note }
        }
        return YutNoticeText.turnLine(table: table)
    }

    // MARK: 온라인 줄(반응 · 돌아왔어요)

    private var onlineRow: some View {
        let yut = store.yut
        return HStack(spacing: 12) {
            if let mine = table.mySeat, table.isAway(mine) {
                AingButton(YutNoticeText.comeBack, kind: .filled, size: .sm) { Task { await yut.comeBack() } }
                    .fixedSize()
            }
            Spacer(minLength: 0)
            ForEach(Array(zip(YutWire.reactionKeys.prefix(4), ["😄", "❤️", "😢", "😠"])), id: \.0) { key, face in
                Button(face) { Task { await yut.react(key) } }
                    .buttonStyle(.plain)
                    .font(.system(size: 22))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 결과

    private var result: some View {
        let won = table.mySide != nil && game.winnerSide == table.mySide
        let tone: GamesResultTone = table.isVoid ? .draw : (won ? .won : .lost)
        let title = table.isVoid ? YutNoticeText.voided : (won ? YutNoticeText.youWon : (table.mySide == nil
            ? YutNoticeText.won(game.winnerSide.map(table.sideName) ?? YutNoticeText.someone) : YutNoticeText.youLost))
        let me = GamesMeIdentity.current(store.context)
        let reason = table.isVoid || table.mySide == nil ? nil : YutNoticeText.finishReason(won: won)
        return GamesResultOverlay(title: title, tone: tone, reason: reason, ruby: nil, highlight: nil, isFolded: $isFolded) {
            CharacterPortrait(id: me.characterID, mood: .plain, size: GamesResultOverlayMetrics.portrait,
                              expression: tone == .lost ? .negative : .neutral)
        }
    }
}
#endif
