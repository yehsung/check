#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 1:1 폰 화면(맥 feat/aing-yut 와 같은 서버 · 같은 규칙 — 대표 #d_Z2rb2dQABrTX "1대1만" · 판돈 없음 · 순위 = 이긴 판).
// 로비(받은 초대 · 연습 · 방 만들기 · 들어갈 수 있는 방 · 전적 · 순위) → 방(멤버 · 부르기 · 시작) → 판(말판 · 윷 · 결과 줄 · 자리) → 결과.
// 상태 · 판정 · 보고는 전부 코어 `YutStore` 다. 이 파일은 그리기와 손짓만 한다. 문구는 코어 `YutNoticeText` + 아래 폰 줄.

struct GamesYutScreen: View {
    let store: GamesStore

    var body: some View {
        let yut = store.yut
        Group {
            switch yut.screen {
            case .lobby:
                GamesYutLobby(store: store)
            case .room:
                GamesYutRoomView(store: store)
            case .playing, .finished:
                if let table = yut.table {
                    GamesYutTableView(store: store, table: table)
                } else {
                    GamesYutLobby(store: store)
                }
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(YutNoticeText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.yutScreenDidAppear() }
        .onDisappear { store.yutScreenDidDisappear() }
    }
}

// MARK: - 로비

struct GamesYutLobby: View {
    let store: GamesStore
    @State private var isPublic = true

    var body: some View {
        let yut = store.yut
        let blockedBy = store.yutEntryBlock
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                Text(YutNoticeText.noStake)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let blockedBy, let line = ChessPhoneText.entryBlockNotice(playing: blockedBy.text, blocked: .yut) {
                    InlineNotice(text: line, kind: .info)
                }
                if yut.updateRequired {
                    InlineNotice(text: YutNoticeText.updateRequired, kind: .error)
                }
                if !yut.visibleInvites.isEmpty {
                    SectionHeader(YutNoticeText.invitesTitle)
                    InsetGroup {
                        ForEach(Array(yut.visibleInvites.enumerated()), id: \.element.id) { offset, room in
                            roomRow(room, last: offset == yut.visibleInvites.count - 1, canDecline: true, blockedBy: blockedBy)
                        }
                    }
                }
                SectionHeader(YutNoticeText.practiceTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(YutNoticeText.practiceDetail)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                        AingButton(GamesYutPhoneText.startPractice, kind: .tinted, size: .md, fillsWidth: true) {
                            yut.startPractice()
                        }
                    }
                    .padding(MobileTheme.cardPadding)
                }
                SectionHeader(YutNoticeText.roomTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(YutNoticeText.roomDetail)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                        Toggle(GamesYutPhoneText.publicToggle, isOn: $isPublic)
                            .font(.subheadline)
                        AingButton(GamesYutPhoneText.makeRoom, kind: .filled, size: .md, fillsWidth: true, isBusy: yut.isWorking) {
                            Task { await yut.createRoom(isPublic: isPublic) }
                        }
                        .disabled(yut.isWorking || yut.updateRequired || blockedBy != nil)
                    }
                    .padding(MobileTheme.cardPadding)
                }
                SectionHeader(YutNoticeText.publicRoomsTitle)
                InsetGroup {
                    let rooms = yut.visiblePublicRooms
                    if rooms.isEmpty {
                        Text(YutNoticeText.noPublicRooms)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(MobileTheme.cardPadding)
                    } else {
                        ForEach(Array(rooms.enumerated()), id: \.element.id) { offset, room in
                            roomRow(room, last: offset == rooms.count - 1, canDecline: false, blockedBy: blockedBy)
                        }
                    }
                }
                // 순위 응답의 내 줄(전적 + 등수, 한 응답이라 서로 맞다)을 먼저, 없으면 로비 전적.
                if let record = yut.ranking?.me ?? yut.lobby?.me?.record {
                    SectionHeader(GamesYutPhoneText.recordTitle)
                    InsetGroup {
                        Text(GamesYutPhoneText.record(record))
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(MobileTheme.label)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(MobileTheme.cardPadding)
                    }
                }
                if let rows = yut.ranking?.rows, !rows.isEmpty {
                    SectionHeader(GamesYutPhoneText.rankingTitle)
                    InsetGroup {
                        let shown = Array(rows.prefix(10))
                        ForEach(Array(shown.enumerated()), id: \.offset) { offset, row in
                            GroupRow(divider: offset == shown.count - 1 ? .none : .inset(MobileTheme.cardPadding + 28 + 36 + MobileTheme.space3), minHeight: 52) {
                                Text("\(row.rank)")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(MobileTheme.label2)
                                    .frame(width: 24, alignment: .trailing)
                                PersonAvatar(name: row.user?.name ?? YutNoticeText.someone, colorSeed: row.user?.userId ?? "\(row.rank)",
                                             url: row.user?.avatarUrl.flatMap(URL.init(string:)), userID: row.user?.userId, size: 36,
                                             characterHint: row.user?.character)
                                PersonName(row.user?.name ?? YutNoticeText.someone)
                                    .fontWeight(row.isMe == true ? .bold : .regular)
                                Spacer(minLength: 8)
                                Text(GamesYutPhoneText.rankRow(wins: row.wins, games: row.games))
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(MobileTheme.label2)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await yut.refreshAll() }
        .task { await yut.loadRanking() }
    }

    @ViewBuilder
    private func roomRow(_ room: YutRoom, last: Bool, canDecline: Bool, blockedBy: GamesBusyGame?) -> some View {
        let yut = store.yut
        let hostName = room.host?.name ?? YutNoticeText.someone
        let enabled = blockedBy == nil && !yut.isWorking && !yut.updateRequired
        GroupRow(divider: last ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 60) {
            PersonAvatar(name: hostName, colorSeed: room.host?.userId ?? room.id, url: room.host?.avatarUrl.flatMap(URL.init(string:)),
                         userID: room.host?.userId, size: 36, characterHint: room.host?.character)
            VStack(alignment: .leading, spacing: 1) {
                PersonName(GamesYutPhoneText.roomOf(hostName))
                Text("\(YutNoticeText.roomCount(room.joinedCount ?? 1, room.seatsMax ?? 2)) · \(YutNoticeText.oneOnOne)")
                    .font(MobileTheme.rowSubtitle)
                    .foregroundStyle(MobileTheme.label2)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if canDecline {
                AingButton(GamesYutPhoneText.decline, kind: .gray, size: .sm) {
                    Task { await yut.decline(roomID: room.id) }
                }
                .fixedSize()
            }
            AingButton(GamesYutPhoneText.join, kind: enabled ? .tinted : .gray, size: .sm) {
                Task { await yut.join(roomID: room.id) }
            }
            .disabled(!enabled)
            .fixedSize()
        }
    }
}

// MARK: - 방

struct GamesYutRoomView: View {
    let store: GamesStore

    var body: some View {
        let yut = store.yut
        let room = yut.shownRoom
        let members = room?.members ?? []
        let joined = members.filter { $0.state == "joined" }.count
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(GamesYutPhoneText.roomOf(room?.host?.name ?? YutNoticeText.someone))
                        .font(.title3.bold())
                        .foregroundStyle(MobileTheme.label)
                    Text("\(YutNoticeText.roomCount(joined, room?.seatsMax ?? 2)) · \(YutNoticeText.oneOnOne)"
                         + ((room?.isPublic ?? false) ? " · 공개 방" : " · 초대한 사람만"))
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                }
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                InsetGroup {
                    ForEach(Array(members.enumerated()), id: \.offset) { offset, member in
                        let name = member.user?.name ?? YutNoticeText.someone
                        GroupRow(divider: offset == members.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 52) {
                            PersonAvatar(name: name, colorSeed: member.user?.userId ?? name, url: member.user?.avatarUrl.flatMap(URL.init(string:)),
                                         userID: member.user?.userId, size: 36, characterHint: member.user?.character)
                            PersonName(name)
                            if member.isHost == true {
                                Text(GamesYutPhoneText.host)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MobileTheme.accent)
                            }
                            Spacer(minLength: 8)
                            Text(GamesYutPhoneText.memberState(member.state))
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                        }
                    }
                }
                if yut.isHostOfRoom {
                    AingButton(GamesYutPhoneText.start, kind: .filled, size: .lg, fillsWidth: true, isBusy: yut.isWorking) {
                        Task { await yut.start() }
                    }
                    .disabled(joined < 2 || yut.isWorking)
                } else {
                    Text(YutNoticeText.waitingForHost)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity)
                }
                AingButton(yut.isHostOfRoom ? GamesYutPhoneText.closeRoom : GamesYutPhoneText.leaveRoom, kind: .gray, size: .md, fillsWidth: true) {
                    Task { await yut.leaveRoom() }
                }
                if yut.isHostOfRoom {
                    SectionHeader(YutNoticeText.inviteTitle)
                    InsetGroup {
                        let users = yut.visibleUsers
                        ForEach(Array(users.enumerated()), id: \.offset) { offset, user in
                            GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 52) {
                                PersonAvatar(name: user.name, colorSeed: user.userId ?? user.name, status: user.isWorking == true ? .working : nil,
                                             url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.userId, size: 36,
                                             characterHint: user.character)
                                PersonName(user.name)
                                Spacer(minLength: 8)
                                if let lock = GamesYutPhoneText.inviteLock(user) {
                                    Text(lock)
                                        .font(.footnote)
                                        .foregroundStyle(MobileTheme.label2)
                                } else if let id = user.userId {
                                    AingButton(GamesYutPhoneText.invite, kind: user.canBeInvited ? .tinted : .gray, size: .sm) {
                                        Task { await yut.invite(userID: id) }
                                    }
                                    .disabled(!user.canBeInvited || yut.isWorking)
                                    .fixedSize()
                                }
                            }
                            .opacity(GamesYutPhoneText.userOpacity(user))   // 〔GGL §6-1〕 이 게임을 못 하는 사람 — 줄째 흐리게(맨 뒤 정렬은 코어 `visibleUsers`)
                        }
                    }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await yut.refreshAll() }
    }
}

// MARK: - 판

struct GamesYutTableView: View {
    let store: GamesStore
    let table: YutTable
    @State private var chosen: YutThrow?
    @State private var confirmLeave = false

    /// 고른 결과(고른 것이 줄에 없으면 쓸 수 있는 첫 결과).
    private var selected: YutThrow? {
        let usable = table.legal.map(\.result)
        if let chosen, usable.contains(chosen) { return chosen }
        return table.game.pending.first { usable.contains($0) }
    }

    var body: some View {
        let yut = store.yut
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    seats
                    let side = min(geo.size.width - MobileTheme.sideMargin * 2, 520)
                    GamesYutBoardView(table: table, selected: selected, side: side) { move in
                        Task { await yut.choose(move) }
                    }
                    .frame(maxWidth: .infinity)
                    Text(YutNoticeText.turnLine(table: table))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(MobileTheme.label)
                    HStack(alignment: .center, spacing: 14) {
                        GamesYutSticksView(result: table.game.lastThrow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(table.game.lastThrow?.name ?? " ")
                                .font(.system(size: 26, weight: .heavy, design: .rounded))
                                .foregroundStyle(MobileTheme.label)
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                if let s = yut.secondsLeft(now: context.date) {
                                    Text(YutNoticeText.secondsLeft(s))
                                        .font(.callout.monospacedDigit())
                                        .foregroundStyle(MobileTheme.label2)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    pending
                    actions
                    bottom
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.rowSpacing)
            }
        }
        .overlay { if table.isFinished { result } }
        .confirmationDialog(GamesYutPhoneText.leaveConfirm, isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(YutNoticeText.leaveGame, role: .destructive) {
                Task {
                    await yut.leaveMatch()
                    yut.backToLobby()
                }
            }
            Button(GamesYutPhoneText.keepPlaying, role: .cancel) {}
        } message: {
            Text(GamesYutPhoneText.leaveWarning)
        }
    }

    private var seats: some View {
        InsetGroup {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<table.game.setup.players, id: \.self) { seat in
                    let side = table.game.setup.side(ofSeat: seat)
                    HStack(spacing: 8) {
                        GamesYutToken(side: side, size: 20)
                        Text(table.seatName(seat))
                            .font(.subheadline)
                            .fontWeight(seat == table.mySeat ? .bold : .regular)
                            .foregroundStyle(MobileTheme.label)
                        if table.isAway(seat) {
                            Text(GamesYutPhoneText.away).font(.caption).foregroundStyle(MobileTheme.pending)
                        }
                        Spacer()
                        Text(YutNoticeText.piecesOut(table.game.outCount(side: side), of: table.game.setup.piecesPerSide))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(MobileTheme.label2)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(seat == table.game.turnSeat && !table.isFinished ? GamesYutPalette.side(side).opacity(0.22) : Color.clear))
                }
            }
            .padding(10)
        }
    }

    private var pending: some View {
        HStack(spacing: 8) {
            ForEach(Array(table.game.pending.enumerated()), id: \.offset) { _, t in
                let usable = table.legal.contains { $0.result == t }
                Button { chosen = t } label: {
                    Text(t.name)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(selected == t ? GamesYutPalette.highlight.opacity(0.85) : MobileTheme.fill))
                        .foregroundStyle(selected == t ? Color.black : MobileTheme.label)
                }
                .buttonStyle(.plain)
                .disabled(!usable)
                .opacity(usable ? 1 : 0.4)
            }
        }
        .frame(minHeight: 30)
    }

    @ViewBuilder
    private var actions: some View {
        let yut = store.yut
        let g = table.game
        VStack(spacing: 8) {
            AingButton(YutNoticeText.throwButton, kind: .filled, size: .lg, fillsWidth: true) {
                Task { await yut.throwSticks() }
            }
            .disabled(!(table.isMyTurn && g.phase == .throwing) || yut.isWorking)
            if let selected, let enter = table.legal.first(where: { $0.result == selected && g.pieces[g.turnSide][$0.piece].isHome }) {
                AingButton(GamesYutPhoneText.enterNewPiece(g.homeCount(side: g.turnSide)), kind: .tinted, size: .md, fillsWidth: true) {
                    Task { await yut.choose(enter) }
                }
            }
        }
    }

    private var bottom: some View {
        let yut = store.yut
        return HStack(spacing: 10) {
            if !table.isPractice, let mine = table.mySeat, table.isAway(mine) {
                AingButton(YutNoticeText.comeBack, kind: .filled, size: .sm) {
                    Task { await yut.comeBack() }
                }
                .fixedSize()
            }
            if !table.isPractice {
                ForEach(Array(zip(YutWire.reactionKeys.prefix(4), ["😄", "❤️", "😢", "😠"])), id: \.0) { key, face in
                    Button(face) { Task { await yut.react(key) } }
                        .buttonStyle(.plain)
                        .font(.system(size: 22))
                }
            }
            Spacer()
            AingButton(YutNoticeText.leaveGame, kind: .gray, size: .sm) {
                if table.isPractice { yut.leavePractice() } else { confirmLeave = true }
            }
            .fixedSize()
        }
    }

    private var result: some View {
        let yut = store.yut
        let g = table.game
        return VStack(spacing: 14) {
            Text(YutNoticeText.turnLine(table: table))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 6) {
                ForEach((0..<g.setup.players).sorted { (table.ranks[$0] ?? 9) < (table.ranks[$1] ?? 9) }, id: \.self) { seat in
                    HStack(spacing: 10) {
                        Text(table.ranks[seat].map { "\($0)등" } ?? "–").frame(width: 40, alignment: .leading)
                        GamesYutToken(side: g.setup.side(ofSeat: seat), size: 20)
                        Text(table.seatName(seat))
                    }
                    .foregroundStyle(.white)
                }
            }
            HStack(spacing: 12) {
                if table.isPractice {
                    AingButton(YutNoticeText.playAgain, kind: .filled, size: .md) { yut.startPractice() }
                        .fixedSize()
                }
                AingButton(YutNoticeText.backToLobby, kind: .gray, size: .md) { yut.backToLobby() }
                    .fixedSize()
            }
        }
        .padding(24)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.84)))
        .padding(24)
    }
}
#endif
