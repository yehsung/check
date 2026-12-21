#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 판 화면(폰 · 1.0.26 새 디자인 — 대표 확정 #d_GyLV4nDDYMBE). 위에서부터: 말 자리 카드(편마다 · 기다림 / 판 위 / 남) →
// 원목 말판(던지기 · 말 옮기기 · 업기 · 잡기) → 던진 결과 줄 → [윷 던지기] → (온라인: 반응 · 돌아왔어요) → 나가기.
// 말 옮기기는 두 번 누른다: 빛나는 말을 누르면 갈 길(점선)과 도착 고리가 보이고, 고리나 그 말을 한 번 더 누르면 간다.
// 결과 = 다른 게임과 같은 결과 덮개 + 아래 두 단추(폰 게임 틀). 상태 · 판정 · 보고는 코어 `YutStore`. 두 모드는 색만 다르다(#r_HxsSbcUerv2o).
struct GamesYutTableView: View {
    let store: GamesStore
    let table: YutTable
    @State private var chosen: YutThrow?
    @State private var picked: YutMove?
    @State private var confirmLeave = false
    @State private var isFolded = false
    @State private var event: GamesYutEvent?
    @State private var eventStart = Date.distantPast
    /// 판 위 짧은 알림 줄(업었다 · 잡았다 뒤) — 다음 일까지.
    @State private var note: String?

    private var game: YutGameState { table.game }
    private var mySide: Int? { table.mySide }

    /// 고른 결과(고른 것이 줄에 없으면 쓸 수 있는 첫 결과).
    private var selected: YutThrow? {
        let usable = table.legal.map(\.result)
        if let chosen, usable.contains(chosen) { return chosen }
        return game.pending.first { usable.contains($0) }
    }

    var body: some View {
        let yut = store.yut
        let art = GamesYutTugArt.shared.sprites()
        let frozen = demoFreeze
        TimelineView(.animation(minimumInterval: nil, paused: event == nil)) { context in
            let event = frozen.map { $0.event } ?? self.event
            let elapsed = frozen?.elapsed ?? context.date.timeIntervalSince(eventStart)
            let throwing = isThrowing(event, elapsed)
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 14) {
                        seatCards(throwing: throwing, art: art)
                        let side = min(geo.size.width - MobileTheme.sideMargin * 2, 520)
                        GamesYutBoardView(game: game, mySide: mySide, side: side, art: art,
                                          glowing: throwing || table.isFinished ? [] : glowingPositions,
                                          picked: picked, pickedFrom: picked.map(fromPosition),
                                          event: event, elapsed: elapsed,
                                          onTapStack: tap(stack:inRing:), onConfirm: confirm)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        resultCard(throwing: throwing)
                        if !table.isFinished {
                            AingButton(YutNoticeText.throwButton, kind: .filled, size: .lg, fillsWidth: true) {
                                picked = nil
                                note = nil
                                Task { await yut.throwSticks() }
                            }
                            .disabled(!(table.isMyTurn && game.phase == .throwing) || yut.isWorking || throwing)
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
        .overlay { if table.isFinished { result } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if table.isFinished {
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
            if demoFreeze?.picksFirst == true { picked = moves.first }
        }
        .onChange(of: table.game) { old, new in
            if new.turnSeat != old.turnSeat || new.phase != old.phase { picked = nil }
            guard let found = GamesYutEvent.diff(before: old, after: new) else { return }
            let start = Date()
            event = found
            eventStart = start
            if case .moved(let move) = found, move.side == (mySide ?? -1) {
                if !move.captured.isEmpty { note = YutNoticeText.captureAgain } else if move.stackedCount != nil { note = YutNoticeText.stacked } else { note = nil }
            } else if case .thrown = found {
                note = nil
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(found.duration))
                if eventStart == start { event = nil }
            }
        }
        .onChange(of: table.matchID) { _, _ in
            picked = nil; chosen = nil; note = nil; event = nil; isFolded = false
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

    /// 고른 결과로 할 수 있는 움직임.
    private var moves: [YutMove] {
        guard let selected, table.isMyTurn, game.phase == .moving else { return [] }
        return table.legal.filter { $0.result == selected }
    }

    private func fromPosition(_ move: YutMove) -> Int {
        let side = game.turnSide
        guard game.pieces.indices.contains(side), game.pieces[side].indices.contains(move.piece) else { return YutBoard.home }
        return game.pieces[side][move.piece].pos
    }

    /// 빛나는 묶음 자리(판 위 말만 — 대기 말은 말 자리 카드에서 빛난다).
    private var glowingPositions: Set<Int> {
        Set(moves.map(fromPosition).filter(YutBoard.isOnBoard))
    }

    private var enterMove: YutMove? { moves.first { fromPosition($0) == YutBoard.home } }

    /// 판 위 말 묶음 누름. 뜻은 `GamesYutTapRule.stackTap` 한 곳이 정한다(값 시험 `V1029YutStackTapRuleTests`) —
    /// 도착 고리가 말 그림 밑에 깔린 자리(잡기 · 업기 · '나는' 수의 참먹이)에서 고리 안을 누르면 옮기고, 고를 수 있는 내 말 머리는 그 말을 고른다.
    private func tap(stack: GamesYutStack, inRing: Bool?) {
        let stackMove = stack.side == game.turnSide ? moves.first(where: { fromPosition($0) == stack.pos }) : nil
        switch GamesYutTapRule.stackTap(stackPos: stack.pos, stackSide: stack.side, turnSide: game.turnSide, picked: picked,
                                        stackMove: stackMove, inRing: inRing) {
        case .confirm: confirm()
        case .pick(let outcome): handle(outcome)
        case .none: break
        }
    }

    private func tapWaiting() {
        guard let move = enterMove else { return }
        handle(GamesYutTapRule.tap(move, picked: picked))
    }

    /// 누르기 규칙(`GamesYutTapRule` — 한 번 / 두 번 누르기는 그 한 곳에서 정한다).
    private func handle(_ outcome: GamesYutTapRule.Outcome) {
        switch outcome {
        case .show(let move):
            picked = move
        case .move(let move):
            picked = move
            confirm()
        }
    }

    private func confirm() {
        guard let move = picked else { return }
        picked = nil
        Task { await store.yut.choose(move) }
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
        let canEnter = mine && enterMove != nil && !throwing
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
                    GamesYutPiece(mine: mine, art: art, width: size, glowing: canEnter)
                        .onTapGesture { if canEnter { tapWaiting() } }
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

    private func resultCard(throwing: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(YutNoticeText.lastThrowLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MobileTheme.label3)
                HStack(spacing: 8) {
                    if !throwing {
                        ForEach(Array(game.pending.enumerated()), id: \.offset) { _, t in
                            let usable = table.legal.contains { $0.result == t }
                            Button {
                                chosen = t
                                picked = nil
                            } label: {
                                Text(t.name)
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(selected == t ? MobileTheme.onAccentFill : MobileTheme.label)
                                    .padding(.horizontal, 11).padding(.vertical, 4)
                                    .background(Capsule().fill(selected == t ? MobileTheme.accentFill : MobileTheme.fill))
                            }
                            .buttonStyle(.plain)
                            .disabled(!usable)
                            .opacity(usable ? 1 : 0.4)
                        }
                    }
                    Text(line(throwing: throwing))
                        .font(MobileTheme.type15Strong)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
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

    private func line(throwing: Bool) -> String {
        if throwing { return YutNoticeText.throwing }
        if table.isFinished { return YutNoticeText.turnLine(table: table) }
        if table.isMyTurn {
            if game.phase == .moving, let selected {
                return picked != nil ? YutNoticeText.confirmMove : YutNoticeText.pickPiece(selected)
            }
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
