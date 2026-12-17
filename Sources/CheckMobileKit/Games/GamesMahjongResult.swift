#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 마작 폰 국 결과 · 판 결과(1.0.18 — 맥 `MahjongPanelResult` 와 같은 내용). **판 · 부 · 점수는 늘 서버 값**이다.
// 국 결과는 확인 단추 없이 서버 시각으로 넘어간다(다음 국까지 N초). 더블론이면 화료자마다 넘긴다(맥 D48 — `GamesMahjongResultPaging`).
// 판 결과: 등수 · 최종 점수 · 루비 순수익(payout − stake) · [한 판 더] · [로비로]. 연습판은 루비 줄 없이 [다시 하기].

struct GamesMahjongHandResultCard: View {
    let store: MahjongStore
    let payload: MahjongStatePayload
    let result: MahjongHandResult

    private func name(_ seatNo: Int?) -> String {
        guard let seatNo, let seat = payload.seats?.first(where: { $0.seatNo == seatNo }) else { return "?" }
        if seat.deleted == true { return GamesMahjongText.deletedChip }
        return seatNo == payload.mySeat ? "나" : (seat.user?.displayName ?? "?")
    }

    var body: some View {
        let nextHand = GamesMahjongMyClock.local(payload.match?.nextHandMs, store: store)
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let now = store.clock()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let wins = result.wins, !wins.isEmpty {
                        let index = GamesMahjongResultPaging.index(winners: wins.count, nextHand: nextHand, now: now)
                        winContent(wins[index], index: index, count: wins.count)
                    } else {
                        drawContent
                    }
                    deltas
                    if let nextHand {
                        Text(GamesMahjongText.nextHand(max(0, Int(nextHand.timeIntervalSince(now).rounded(.up)))))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(GamesMahjongPalette.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GamesMahjongPalette.panel))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(MobileTheme.pending.opacity(0.6), lineWidth: 2))
        }
    }

    @ViewBuilder
    private func winContent(_ win: MahjongWinResult, index: Int, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(win.fromSeat == nil ? "\(name(win.seat)) 쯔모" : "\(name(win.seat)) 론 ← \(name(win.fromSeat))")
                .font(.headline.weight(.heavy))
            if count > 1 { GamesMahjongChip(text: "\(index + 1)/\(count)", tint: GamesMahjongPalette.accent) }
            Spacer(minLength: 4)
            Text(scoreLine(win)).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(MobileTheme.pending)
        }
        handRow(win)
        let yaku = win.yaku ?? []
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 3) {
            ForEach(Array(yaku.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    Text(MahjongNoticeText.yakuName(item.id)).font(.footnote.weight(.semibold))
                    Text((win.yakuman ?? 0) > 0 ? "역만" : "\(item.han)판")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(GamesMahjongPalette.secondary)
                }
            }
        }
        HStack(spacing: 8) {
            if (win.dora ?? 0) > 0 { Text("도라 \(win.dora ?? 0)") }
            if (win.aka ?? 0) > 0 { Text("적도라 \(win.aka ?? 0)") }
            if let ura = win.uraIndicators {
                Text("뒷도라 \(win.ura ?? 0)")
                HStack(spacing: 1) {
                    ForEach(Array(ura.enumerated()), id: \.offset) { _, tile in
                        GamesMahjongTileView(face: MahjongTileFace(tile), size: .smallMeld, cornerLabels: false,
                                             display: CGSize(width: 15, height: 20))
                    }
                }
            }
            if let pao = win.pao, let seat = pao.seat { Text("책임 지불 \(name(seat))") }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(GamesMahjongPalette.secondary)
    }

    private func scoreLine(_ win: MahjongWinResult) -> String {
        var parts: [String] = []
        if let yakuman = win.yakuman, yakuman > 0 {
            parts.append(yakuman > 1 ? "\(yakuman)배 역만" : "역만")
        } else {
            parts.append("\(win.han ?? 0)판 \(win.fu ?? 0)부")
            if let limit = GamesMahjongText.limitName(win.limit) { parts.append(limit) }
        }
        parts.append("\((win.total ?? 0).formatted())점")
        return parts.joined(separator: " · ")
    }

    /// 화료자 손 + 화료패(띄움) + 부로.
    private func handRow(_ win: MahjongWinResult) -> some View {
        var hand = (win.hand ?? []).sorted()
        if let winTile = win.winTile, let at = hand.firstIndex(of: winTile) { hand.remove(at: at) }
        let w: CGFloat = 22, h: CGFloat = 30
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(hand.enumerated()), id: \.offset) { _, tile in
                GamesMahjongTileView(face: MahjongTileFace(tile), size: .result, cornerLabels: false, display: CGSize(width: w, height: h))
            }
            if let winTile = win.winTile {
                Spacer().frame(width: 6)
                GamesMahjongTileView(face: MahjongTileFace(winTile), size: .result, state: .highlighted, cornerLabels: false,
                                     display: CGSize(width: w, height: h))
            }
            ForEach(Array((win.melds ?? []).enumerated()), id: \.offset) { _, meld in
                Spacer().frame(width: 6)
                ForEach(Array(meld.tiles.enumerated()), id: \.offset) { _, tile in
                    GamesMahjongTileView(face: MahjongTileFace(tile), size: .meld, cornerLabels: false,
                                         display: CGSize(width: w * 0.8, height: h * 0.8))
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("화료 손 \(win.hand?.count ?? 0)장"))
    }

    @ViewBuilder
    private var drawContent: some View {
        Text(GamesMahjongText.handEnd(result.kind == "abortive" ? result.reason
                                      : (result.nagashi?.isEmpty == false ? "nagashi" : (result.reason ?? "exhaustive"))))
            .font(.headline.weight(.heavy))
        let tenpai = result.tenpai ?? []
        if tenpai.isEmpty {
            Text("모두 노텐").font(.footnote).foregroundStyle(GamesMahjongPalette.secondary)
        } else {
            ForEach(Array(tenpai.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    Text("\(name(row.seat)) 텐파이").font(.caption.weight(.semibold)).frame(width: 90, alignment: .leading)
                    HStack(spacing: 0) {
                        ForEach(Array((row.hand ?? []).sorted().enumerated()), id: \.offset) { _, tile in
                            GamesMahjongTileView(face: MahjongTileFace(tile), size: .smallMeld, cornerLabels: false,
                                                 display: CGSize(width: 15, height: 20))
                        }
                    }
                }
            }
        }
    }

    /// 점수 이동(자리마다 ±).
    private var deltas: some View {
        let deltas = result.deltas ?? []
        let after = result.scoresAfter ?? []
        return HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { seatNo in
                let delta = seatNo < deltas.count ? deltas[seatNo] : 0
                VStack(spacing: 1) {
                    Text(name(seatNo)).font(.caption2.weight(.semibold)).lineLimit(1)
                    Text(GamesMahjongText.delta(delta))
                        .font(.subheadline.weight(.heavy).monospacedDigit())
                        .foregroundStyle(delta > 0 ? MobileTheme.working : (delta < 0 ? MobileTheme.danger : GamesMahjongPalette.secondary))
                    Text(GamesMahjongText.score(seatNo < after.count ? after[seatNo] : nil))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(GamesMahjongPalette.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
            }
        }
    }
}

/// 〔B14 · 새 디자인 4단계〕 끝난 판 = 판 위 결과 덮개(가로 — 머리 왼쪽 · 순위 줄 넷 오른쪽). 옛 판 전체를 덮던 '판 결과' 패널을 바꿨다.
/// 글(제목 '판 결과' · 끝난 까닭 · 등수 · 점수 · 루비 순수익 · '나' · 탈퇴 딱지) · 연습/무효 판 루비 숨김은 그대로.
struct GamesMahjongResultCover: View {
    let store: GamesStore
    let payload: MahjongStatePayload
    @Binding var isFolded: Bool

    var body: some View {
        let mahjong = store.mahjong
        let seats = (payload.seats ?? []).sorted { ($0.finalRank ?? 9, $0.seatNo) < ($1.finalRank ?? 9, $1.seatNo) }
        let stake = payload.match?.stake ?? 0
        let showsRuby = !mahjong.isPractice && payload.match?.isVoid != true
        let mine = seats.first { $0.seatNo == payload.mySeat }
        let myNet = mine.map { ($0.payout ?? 0) - stake }
        let tone: GamesResultTone = mine?.finalRank == 1 ? .won : .draw
        let me = GamesMeIdentity.current(store.context)
        GamesResultOverlay(title: "판 결과", tone: tone, reason: GamesMahjongText.matchEnd(payload.match?.endReason),
                           ruby: showsRuby ? myNet.map { ($0, GamesMahjongText.net($0)) } : nil,
                           isFolded: $isFolded, wide: true) {
            CharacterPortrait(id: me.characterID, mood: .plain, size: GamesResultOverlayMetrics.portrait, expression: .neutral)
        } extra: {
            VStack(spacing: 4) {
                ForEach(seats, id: \.seatNo) { seat in
                    let net = (seat.payout ?? 0) - stake
                    let id = seat.user?.userId ?? "seat-\(seat.seatNo)"
                    GamesResultRankLine(rank: GamesMahjongText.rank(seat.finalRank), isTop: seat.finalRank == 1,
                                        name: seat.seatNo == payload.mySeat ? "나" : (seat.user?.displayName ?? "?"),
                                        detail: "\((seat.finalScore ?? seat.score ?? 0).formatted())점",
                                        isMine: seat.seatNo == payload.mySeat,
                                        ruby: showsRuby ? (net, GamesMahjongText.net(net)) : nil,
                                        chip: seat.deleted == true ? GamesMahjongText.deletedChip : nil) {
                        PersonAvatar(name: seat.user?.displayName ?? "?", colorSeed: id,
                                     url: seat.user?.avatarUrl.flatMap(URL.init(string:)), userID: id,
                                     size: 28, characterHint: seat.user?.character)
                    }
                }
            }
        }
    }
}

/// 〔B14〕 끝난 판의 아래 단추 줄 — 손패 자리에 선다(판이 끝나면 손패는 쓸 데가 없다). 단추 · 흐름은 옛 패널 그대로:
/// 연습 [연습 끝][다시 연습] · 판 [로비로][다시](방 만들기 — 접은 판 표시 뒤).
struct GamesMahjongResultActions: View {
    let store: GamesStore
    let payload: MahjongStatePayload

    var body: some View {
        let mahjong = store.mahjong
        Group {
            if mahjong.isPractice {
                // 〔게임 스위치 12-12〕 꺼진 마작이면 [다시 연습] · [다시](방 만들기)를 숨긴다 — 앱 안 연습도 그 게임 키를 따른다.
                GamesResultActions(againTitle: mahjong.isSwitchedOff ? nil : GamesMahjongText.practiceAgain, againSymbol: "arrow.clockwise",
                                   lobbyTitle: GamesMahjongText.practiceEnd,
                                   onLobby: { mahjong.endPractice() }, onAgain: { mahjong.restartPractice() })
            } else {
                GamesResultActions(againTitle: mahjong.isSwitchedOff ? nil : GamesMahjongText.rematch,
                                   againDisabled: mahjong.isWorking || store.mahjongEntryBlock != nil,
                                   lobbyTitle: GamesMahjongText.toLobby,
                                   onLobby: { store.mahjongDismissedMatchID = payload.match?.id },
                                   onAgain: {
                                       store.mahjongDismissedMatchID = payload.match?.id
                                       Task { await mahjong.createRoom() }
                                   })
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GamesMahjongPalette.background)
    }
}
#endif
